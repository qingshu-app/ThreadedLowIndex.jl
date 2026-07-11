module GapOracle

using ThreadedLowIndex

export GapOracleResult,
       GapOracleBatchResult,
       gap_oracle,
       gap_oracle_batch,
       gap_exact_keys,
       key_set_mismatch_diagnostics

const _PROTOCOL_MARKER = "TLI_GAP_ORACLE_V1"

"""
Completed GAP-oracle output after conversion to Julia tables and canonical
keys. All fields contain ordinary Julia data; no GAP object crosses the
subprocess boundary.
"""
struct GapOracleResult
    gap_version::String
    max_index::Int
    tables_by_index::Dict{Int,Vector{Matrix{Int32}}}
    keys_by_index::Dict{Int,Set{CanonicalKey}}
end

struct GapOracleBatchResult
    gap_version::String
    results::Vector{GapOracleResult}
    search_seconds::Vector{Float64}
    case_seconds::Vector{Float64}
    subprocess_seconds::Float64
end

function _gap_word(
    word::AbstractVector{<:Integer},
    generator_variable::AbstractString="fgens",
)::String
    isempty(word) && return "One(F)"
    factors = String[]
    sizehint!(factors, length(word))
    for letter in word
        generator = abs(Int(letter))
        factor = "$generator_variable[$generator]"
        push!(factors, letter > 0 ? factor : factor * "^-1")
    end
    return join(factors, "*")
end

function _gap_script(problem::SearchProblem)::String
    presentation = problem.presentation
    max_index = problem.max_index
    relators = join((_gap_word(word) for word in presentation.relators), ", ")
    required = join(
        (_gap_word(word, "ggens") for word in problem.required_words),
        ", ",
    )
    excluded = join((_gap_word(word) for word in problem.excluded_words), ", ")
    required_subgroup = isempty(problem.required_words) ?
        "H := TrivialSubgroup(G);;" :
        "H := Subgroup(G, [$required]);;"
    low_index_call = isempty(problem.excluded_words) ?
        "subgroups := LowIndexSubgroupsFpGroup(G, H, $max_index);;" :
        "subgroups := LowIndexSubgroupsFpGroup(G, H, $max_index, [$excluded]);;"
    return """
F := FreeGroup($(presentation.ngens));;
fgens := GeneratorsOfGroup(F);;
rels := [$relators];;
G := F / rels;;
ggens := GeneratorsOfGroup(G);;
$required_subgroup
SetInfoLevel(InfoFpGroup, 0);;
$low_index_call
Print(\"$(_PROTOCOL_MARKER)\\n\");
Print(\"VERSION|\", GAPInfo.Version, \"\\n\");
for H in subgroups do
    subgroup_index := IndexInWholeGroup(H);
    table := CosetTable(G, H);
    Print(\"TABLE|\", subgroup_index, \"|\", Length(table), \"\\n\");
    for column in table do
        Print(\"COLUMN\\n\");
        for entry in column do
            Print(\"ENTRY|\", entry, \"\\n\");
        od;
        Print(\"ENDCOLUMN\\n\");
    od;
    Print(\"ENDTABLE\\n\");
od;
Print(\"DONE\\n\");
QUIT_GAP(0);
"""
end

function _gap_batch_problem_block(problem::SearchProblem, case_index::Int)::String
    presentation = problem.presentation
    max_index = problem.max_index
    relators = join((_gap_word(word) for word in presentation.relators), ", ")
    required = join(
        (_gap_word(word, "ggens") for word in problem.required_words),
        ", ",
    )
    excluded = join((_gap_word(word) for word in problem.excluded_words), ", ")
    required_subgroup = isempty(problem.required_words) ?
        "H := TrivialSubgroup(G);;" :
        "H := Subgroup(G, [$required]);;"
    low_index_call = isempty(problem.excluded_words) ?
        "subgroups := LowIndexSubgroupsFpGroup(G, H, $max_index);;" :
        "subgroups := LowIndexSubgroupsFpGroup(G, H, $max_index, [$excluded]);;"
    return """
Print("CASE|$case_index\\n");
case_start := Runtime();;
F := FreeGroup($(presentation.ngens));;
fgens := GeneratorsOfGroup(F);;
rels := [$relators];;
G := F / rels;;
ggens := GeneratorsOfGroup(G);;
$required_subgroup
search_start := Runtime();;
$low_index_call
search_ms := Runtime() - search_start;;
for H in subgroups do
    subgroup_index := IndexInWholeGroup(H);
    table := CosetTable(G, H);
    Print("TABLE|", subgroup_index, "|", Length(table), "\\n");
    for column in table do
        Print("COLUMN\\n");
        for entry in column do
            Print("ENTRY|", entry, "\\n");
        od;
        Print("ENDCOLUMN\\n");
    od;
    Print("ENDTABLE\\n");
od;
Print("SEARCHMS|", search_ms, "\\n");
Print("CASEMS|", Runtime() - case_start, "\\n");
Print("ENDCASE\\n");
"""
end

function _batch_case_to_single_protocol(case_lines::Vector{String})
    normalized = String[]
    position = 1
    while position <= length(case_lines)
        table_line = strip(case_lines[position])
        position += 1
        table_fields = split(table_line, '|')
        length(table_fields) == 3 && table_fields[1] == "TABLE" ||
            error("invalid GAP batch table record: $table_line")
        index = _protocol_integer(table_fields[2], "batch subgroup index")
        column_count = _protocol_integer(table_fields[3], "batch column count")
        push!(normalized, table_line)

        for column in 1:column_count
            position <= length(case_lines) || error("truncated GAP batch column")
            strip(case_lines[position]) == "COLUMN" ||
                error("invalid GAP batch column header for column $column")
            position += 1
            entries = String[]
            for _ in 1:index
                position <= length(case_lines) || error("truncated GAP batch entry")
                entry_fields = split(strip(case_lines[position]), '|')
                position += 1
                length(entry_fields) == 2 && entry_fields[1] == "ENTRY" ||
                    error("invalid GAP batch entry record")
                push!(entries, String(entry_fields[2]))
            end
            position <= length(case_lines) || error("truncated GAP batch column terminator")
            strip(case_lines[position]) == "ENDCOLUMN" ||
                error("GAP batch column omitted ENDCOLUMN")
            position += 1
            push!(normalized, "COLUMN|" * join(entries, '|'))
        end

        position <= length(case_lines) || error("truncated GAP batch table terminator")
        strip(case_lines[position]) == "ENDTABLE" ||
            error("GAP batch table omitted ENDTABLE")
        position += 1
        push!(normalized, "ENDTABLE")
    end
    return normalized
end

function _gap_batch_script(problems::Vector{SearchProblem})::String
    blocks = join(
        (_gap_batch_problem_block(problem, index) for (index, problem) in enumerate(problems)),
        "\n",
    )
    return """
SetInfoLevel(InfoFpGroup, 0);;
Print("TLI_GAP_BATCH_V1\\n");
Print("VERSION|", GAPInfo.Version, "\\n");
$blocks
Print("BATCHDONE\\n");
QUIT_GAP(0);
"""
end

function _parse_gap_batch_output(
    output::String,
    problems::Vector{SearchProblem},
)
    lines = split(replace(output, "\r\n" => "\n"), '\n')
    marker = findfirst(line -> strip(line) == "TLI_GAP_BATCH_V1", lines)
    marker === nothing && error("GAP batch protocol marker was not found")
    version_fields = split(strip(lines[marker + 1]), '|')
    length(version_fields) == 2 && version_fields[1] == "VERSION" ||
        error("invalid GAP batch version record")
    gap_version = String(version_fields[2])
    position = marker + 2
    results = GapOracleResult[]
    search_seconds = Float64[]
    case_seconds = Float64[]

    for expected_case in eachindex(problems)
        position <= length(lines) || error("GAP batch omitted case $expected_case")
        fields = split(strip(lines[position]), '|')
        length(fields) == 2 && fields[1] == "CASE" ||
            error("invalid GAP batch case record")
        _protocol_integer(fields[2], "batch case index") == expected_case ||
            error("GAP batch case order mismatch")
        position += 1
        case_lines = String[]
        search_milliseconds = nothing
        milliseconds = nothing
        while position <= length(lines)
            line = strip(lines[position])
            position += 1
            if startswith(line, "SEARCHMS|")
                timing_fields = split(line, '|')
                length(timing_fields) == 2 || error("invalid GAP search timing")
                search_milliseconds = _protocol_integer(
                    timing_fields[2],
                    "GAP search milliseconds",
                )
            elseif startswith(line, "CASEMS|")
                timing_fields = split(line, '|')
                length(timing_fields) == 2 || error("invalid GAP case timing")
                milliseconds = _protocol_integer(
                    timing_fields[2],
                    "GAP case milliseconds",
                )
            elseif line == "ENDCASE"
                break
            else
                push!(case_lines, line)
            end
        end
        search_milliseconds === nothing &&
            error("GAP batch case omitted search timing")
        milliseconds === nothing && error("GAP batch case omitted timing")
        problem = problems[expected_case]
        normalized_lines = _batch_case_to_single_protocol(case_lines)
        synthetic = _PROTOCOL_MARKER * "\nVERSION|" * gap_version * "\n" *
                    join(normalized_lines, "\n") * "\nDONE\n"
        _, tables = _parse_gap_output(
            synthetic,
            problem.presentation,
            problem.max_index,
        )
        keys = _validate_and_key_tables(problem, tables)
        push!(
            results,
            GapOracleResult(gap_version, problem.max_index, tables, keys),
        )
        push!(search_seconds, search_milliseconds / 1000.0)
        push!(case_seconds, milliseconds / 1000.0)
    end
    position <= length(lines) && strip(lines[position]) == "BATCHDONE" ||
        error("GAP batch output omitted BATCHDONE")
    return gap_version, results, search_seconds, case_seconds
end

function gap_oracle_batch(
    problems::Vector{SearchProblem};
    gap_executable::AbstractString="gap",
)::GapOracleBatchResult
    any(problem.impossible for problem in problems) && throw(
        ArgumentError("batch GAP oracle does not accept impossible problems"),
    )
    output = ""
    subprocess_seconds = @elapsed output = _run_gap(
        _gap_batch_script(problems),
        gap_executable,
    )
    version, results, search_seconds, case_seconds =
        _parse_gap_batch_output(output, problems)
    return GapOracleBatchResult(
        version,
        results,
        search_seconds,
        case_seconds,
        subprocess_seconds,
    )
end

function _run_gap(script::String, gap_executable::AbstractString)::String
    executable = Sys.which(gap_executable)
    executable === nothing &&
        throw(ArgumentError("GAP executable '$gap_executable' was not found"))

    return mktemp() do path, io
        write(io, script)
        flush(io)
        close(io)
        command = Cmd([executable, "-q", path])
        return read(command, String)
    end
end

function _protocol_integer(text::AbstractString, description::String)::Int
    value = tryparse(Int, text)
    value === nothing && error("invalid $description in GAP oracle output: $text")
    return value
end

function _parse_gap_output(
    output::String,
    presentation::PresentationData,
    max_index::Int,
)
    lines = split(replace(output, "\r\n" => "\n"), '\n')
    marker_position = findfirst(line -> strip(line) == _PROTOCOL_MARKER, lines)
    marker_position === nothing && error(
        "GAP oracle protocol marker was not found; output was:\n$output",
    )

    position = marker_position + 1
    position <= length(lines) || error("GAP oracle output omitted its version")
    version_fields = split(strip(lines[position]), '|')
    length(version_fields) == 2 && version_fields[1] == "VERSION" ||
        error("invalid GAP oracle version record")
    gap_version = String(version_fields[2])
    position += 1

    expected_columns = 2 * presentation.ngens
    tables_by_index = Dict{Int,Vector{Matrix{Int32}}}()
    saw_done = false

    while position <= length(lines)
        line = strip(lines[position])
        position += 1
        isempty(line) && continue
        if line == "DONE"
            saw_done = true
            break
        end

        fields = split(line, '|')
        length(fields) == 3 && fields[1] == "TABLE" ||
            error("invalid GAP oracle table record: $line")
        index = _protocol_integer(fields[2], "subgroup index")
        column_count = _protocol_integer(fields[3], "column count")
        1 <= index <= max_index ||
            error("GAP returned subgroup index $index outside 1:$max_index")
        column_count == expected_columns || error(
            "GAP table at index $index has $column_count columns; " *
            "expected $expected_columns",
        )

        table = Matrix{Int32}(undef, index, column_count)
        for column in 1:column_count
            position <= length(lines) || error("truncated GAP oracle column data")
            column_line = strip(lines[position])
            position += 1
            if column_line == "COLUMN"
                for row in 1:index
                    position <= length(lines) || error("truncated GAP oracle entry")
                    entry_fields = split(strip(lines[position]), '|')
                    position += 1
                    length(entry_fields) == 2 && entry_fields[1] == "ENTRY" ||
                        error("invalid GAP oracle entry at index $index, column $column")
                    entry = _protocol_integer(entry_fields[2], "coset-table entry")
                    typemin(Int32) <= entry <= typemax(Int32) ||
                        error("GAP coset-table entry does not fit in Int32")
                    table[row, column] = Int32(entry)
                end
                position <= length(lines) ||
                    error("truncated GAP oracle column terminator")
                strip(lines[position]) == "ENDCOLUMN" ||
                    error("GAP oracle column omitted ENDCOLUMN")
                position += 1
            else
                column_fields = split(column_line, '|')
                length(column_fields) == index + 1 &&
                    column_fields[1] == "COLUMN" ||
                    error("invalid GAP oracle column at index $index, column $column")
                for row in 1:index
                    entry = _protocol_integer(
                        column_fields[row + 1],
                        "coset-table entry",
                    )
                    typemin(Int32) <= entry <= typemax(Int32) ||
                        error("GAP coset-table entry does not fit in Int32")
                    table[row, column] = Int32(entry)
                end
            end
        end

        position <= length(lines) || error("truncated GAP oracle table terminator")
        strip(lines[position]) == "ENDTABLE" ||
            error("GAP oracle table omitted ENDTABLE")
        position += 1
        push!(get!(tables_by_index, index, Matrix{Int32}[]), table)
    end

    saw_done || error("GAP oracle output omitted DONE")
    return gap_version, tables_by_index
end

function _validate_and_key_tables(
    problem::SearchProblem,
    tables_by_index::Dict{Int,Vector{Matrix{Int32}}},
)
    presentation = problem.presentation
    keys_by_index = Dict{Int,Set{CanonicalKey}}()
    for (index, tables) in tables_by_index
        exact_problem = SearchProblem(
            presentation,
            index;
            exact_index=index,
            required_words=problem.required_words,
            excluded_words=problem.excluded_words,
        )
        keys = Set{CanonicalKey}()
        for (representative, table) in enumerate(tables)
            report = validate_complete_table(table, exact_problem)
            report.valid || error(
                "GAP representative $representative at index $index failed " *
                "independent validation: reason=$(report.reason), " *
                "row=$(report.row), column=$(report.column), " *
                "word_index=$(report.word_index)",
            )
            key = canonical_conjugacy_key(table)
            key in keys && error(
                "distinct GAP representatives at index $index were merged by " *
                "canonical_conjugacy_key",
            )
            push!(keys, key)
        end
        keys_by_index[index] = keys
    end
    return keys_by_index
end

"""
    gap_oracle(presentation, max_index; required_words=Word[],
               excluded_words=Word[], gap_executable="gap")

Call GAP's documented low-index subgroup and complete coset-table interfaces
in a subprocess, convert every completed column table to a Julia row matrix,
validate it independently, and group canonical keys by exact index.
"""
function gap_oracle(
    presentation::PresentationData,
    max_index::Integer;
    required_words=Word[],
    excluded_words=Word[],
    gap_executable::AbstractString="gap",
)::GapOracleResult
    problem = SearchProblem(
        presentation,
        max_index;
        required_words=required_words,
        excluded_words=excluded_words,
    )
    return gap_oracle(problem; gap_executable=gap_executable)
end

"""
    gap_oracle(problem::SearchProblem; gap_executable="gap")

Run the GAP oracle for an already normalized problem. An excluded identity is
short-circuited at the adapter boundary because the GAP public low-index API
does not apply that normalization itself.
"""
function gap_oracle(
    problem::SearchProblem;
    gap_executable::AbstractString="gap",
)::GapOracleResult
    if problem.impossible
        return GapOracleResult(
            "not invoked (excluded identity normalization)",
            problem.max_index,
            Dict{Int,Vector{Matrix{Int32}}}(),
            Dict{Int,Set{CanonicalKey}}(),
        )
    end

    output = _run_gap(_gap_script(problem), gap_executable)
    gap_version, tables_by_index = _parse_gap_output(
        output,
        problem.presentation,
        problem.max_index,
    )
    keys_by_index = _validate_and_key_tables(problem, tables_by_index)
    return GapOracleResult(
        gap_version,
        problem.max_index,
        tables_by_index,
        keys_by_index,
    )
end

"""Return a copied canonical-key set for one exact index."""
function gap_exact_keys(result::GapOracleResult, exact_index::Integer)
    index = Int(exact_index)
    1 <= index <= result.max_index ||
        throw(ArgumentError("exact index is outside the oracle bound"))
    return Set(get(result.keys_by_index, index, Set{CanonicalKey}()))
end

function _key_string(key::CanonicalKey)::String
    return "$(key.nrows)x$(key.ncols):[" * join(key.data, ",") * "]"
end

function _word_list_string(words)::String
    formatted_words = ("[" * join(word, ", ") * "]" for word in words)
    return "[" * join(formatted_words, ", ") * "]"
end

"""
    key_set_mismatch_diagnostics(...)

Format reproducible missing/extra canonical-key diagnostics for an exact-index
comparison, including normalized constraint data when a `SearchProblem` is
provided. The fixed oracle suites use no randomness.
"""
function _key_set_mismatch_diagnostics(
    presentation::PresentationData,
    exact_index::Integer,
    reference::AbstractSet{CanonicalKey},
    candidate::AbstractSet{CanonicalKey};
    required_words=Word[],
    excluded_words=Word[],
    impossible::Bool=false,
    reference_label::AbstractString="reference",
    candidate_label::AbstractString="candidate",
    gap_version::AbstractString="unknown",
)::String
    missing = sort!(collect(setdiff(reference, candidate)))
    extra = sort!(collect(setdiff(candidate, reference)))
    lines = [
        "oracle key-set mismatch",
        "presentation: ngens=$(presentation.ngens), relators=$(presentation.relators)",
        "exact_index: $(Int(exact_index))",
        "constraints: required=$(_word_list_string(required_words)), " *
        "excluded=$(_word_list_string(excluded_words)), " *
        "impossible=$impossible",
        "GAP version: $gap_version",
        "missing from $candidate_label (present in $reference_label): " *
        join((_key_string(key) for key in missing), "; "),
        "extra in $candidate_label (absent from $reference_label): " *
        join((_key_string(key) for key in extra), "; "),
    ]
    return join(lines, "\n")
end

function key_set_mismatch_diagnostics(
    presentation::PresentationData,
    exact_index::Integer,
    reference::AbstractSet{CanonicalKey},
    candidate::AbstractSet{CanonicalKey};
    reference_label::AbstractString="reference",
    candidate_label::AbstractString="candidate",
    gap_version::AbstractString="unknown",
)::String
    return _key_set_mismatch_diagnostics(
        presentation,
        exact_index,
        reference,
        candidate;
        reference_label=reference_label,
        candidate_label=candidate_label,
        gap_version=gap_version,
    )
end

function key_set_mismatch_diagnostics(
    problem::SearchProblem,
    exact_index::Integer,
    reference::AbstractSet{CanonicalKey},
    candidate::AbstractSet{CanonicalKey};
    reference_label::AbstractString="reference",
    candidate_label::AbstractString="candidate",
    gap_version::AbstractString="unknown",
)::String
    return _key_set_mismatch_diagnostics(
        problem.presentation,
        exact_index,
        reference,
        candidate;
        required_words=problem.required_words,
        excluded_words=problem.excluded_words,
        impossible=problem.impossible,
        reference_label=reference_label,
        candidate_label=candidate_label,
        gap_version=gap_version,
    )
end

end
