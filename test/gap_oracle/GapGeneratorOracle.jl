module GapGeneratorOracle

using ThreadedLowIndex

export GapGeneratorRecord, GapGeneratorOracleResult, gap_generator_oracle

struct GapGeneratorRecord
    index::Int
    generators::Vector{Word}
end

struct GapGeneratorOracleResult
    gap_version::String
    records::Vector{GapGeneratorRecord}
end

function _gap_word(
    word::AbstractVector{<:Integer},
    generator_variable::AbstractString="fgens",
)::String
    isempty(word) && return "One(F)"
    factors = String[]
    for letter in word
        generator = abs(Int(letter))
        factor = "$generator_variable[$generator]"
        push!(factors, letter > 0 ? factor : factor * "^-1")
    end
    return join(factors, "*")
end

function _script(problem::SearchProblem)::String
    presentation = problem.presentation
    relators = join((_gap_word(word) for word in presentation.relators), ", ")
    required = join(
        (_gap_word(word, "ggens") for word in problem.required_words),
        ", ",
    )
    excluded = join((_gap_word(word) for word in problem.excluded_words), ", ")
    required_subgroup = isempty(problem.required_words) ?
        "H0 := TrivialSubgroup(G);;" :
        "H0 := Subgroup(G, [$required]);;"
    low_index_call = isempty(problem.excluded_words) ?
        "subgroups := LowIndexSubgroupsFpGroup(G, H0, $(problem.max_index));;" :
        "subgroups := LowIndexSubgroupsFpGroup(G, H0, $(problem.max_index), [$excluded]);;"

    return """
F := FreeGroup($(presentation.ngens));;
fgens := GeneratorsOfGroup(F);;
G := F / [$relators];;
ggens := GeneratorsOfGroup(G);;
$required_subgroup
SetInfoLevel(InfoFpGroup, 0);;
$low_index_call
Print("TLI_GAP_GENERATORS_V1\\n");
Print("VERSION|", GAPInfo.Version, "\\n");
for H in subgroups do
    hgens := GeneratorsOfGroup(H);
    Print("SUBGROUP|", IndexInWholeGroup(H), "|", Length(hgens), "\\n");
    for x in hgens do
        ext := ExtRepOfObj(x);
        Print("GENERATOR\\n");
        position := 1;
        while position <= Length(ext) do
            Print("SYLLABLE|", ext[position], "|", ext[position + 1], "\\n");
            position := position + 2;
        od;
        Print("ENDGENERATOR\\n");
    od;
    Print("ENDSUBGROUP\\n");
od;
Print("DONE\\n");
QUIT_GAP(0);
"""
end

function _run_gap(script::String, gap_executable::AbstractString)::String
    executable = Sys.which(gap_executable)
    executable === nothing &&
        throw(ArgumentError("GAP executable '$gap_executable' was not found"))
    return mktemp() do path, io
        write(io, script)
        flush(io)
        close(io)
        return read(Cmd([executable, "-q", path]), String)
    end
end

function _integer(text, description)
    value = tryparse(Int, text)
    value === nothing && error("invalid $description: $text")
    return value
end

function _parse(output::String, problem::SearchProblem)
    lines = split(replace(output, "\r\n" => "\n"), '\n')
    marker = findfirst(line -> strip(line) == "TLI_GAP_GENERATORS_V1", lines)
    marker === nothing && error("GAP generator protocol marker was not found")
    version_fields = split(strip(lines[marker + 1]), '|')
    length(version_fields) == 2 && version_fields[1] == "VERSION" ||
        error("invalid GAP generator version record")
    version = String(version_fields[2])
    records = GapGeneratorRecord[]
    position = marker + 2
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
        length(fields) == 3 && fields[1] == "SUBGROUP" ||
            error("invalid GAP generator subgroup record: $line")
        index = _integer(fields[2], "subgroup index")
        expected_count = _integer(fields[3], "generator count")
        1 <= index <= problem.max_index ||
            error("GAP generator subgroup index is outside the search bound")
        generators = Word[]

        while position <= length(lines)
            line = strip(lines[position])
            position += 1
            if line == "ENDSUBGROUP"
                break
            end
            line == "GENERATOR" ||
                error("invalid GAP generator start record: $line")
            word = Word()
            while position <= length(lines)
                line = strip(lines[position])
                position += 1
                line == "ENDGENERATOR" && break
                syllable = split(line, '|')
                length(syllable) == 3 && syllable[1] == "SYLLABLE" ||
                    error("invalid GAP syllable record: $line")
                generator = _integer(syllable[2], "syllable generator")
                exponent = _integer(syllable[3], "syllable exponent")
                1 <= generator <= problem.presentation.ngens ||
                    error("GAP syllable generator is out of range")
                append!(
                    word,
                    fill(exponent > 0 ? generator : -generator, abs(exponent)),
                )
            end
            validate_word(word, problem.presentation.ngens)
            push!(generators, word)
        end
        length(generators) == expected_count ||
            error("GAP generator count did not match its header")
        push!(records, GapGeneratorRecord(index, generators))
    end
    saw_done || error("GAP generator protocol omitted DONE")
    return GapGeneratorOracleResult(version, records)
end

function gap_generator_oracle(
    problem::SearchProblem;
    gap_executable::AbstractString="gap",
)::GapGeneratorOracleResult
    problem.impossible &&
        throw(ArgumentError("GAP generator oracle does not accept impossible problems"))
    return _parse(_run_gap(_script(problem), gap_executable), problem)
end

function gap_generator_oracle(
    presentation::PresentationData,
    max_index::Integer;
    required_words=Word[],
    excluded_words=Word[],
    gap_executable::AbstractString="gap",
)::GapGeneratorOracleResult
    problem = SearchProblem(
        presentation,
        max_index;
        required_words=required_words,
        excluded_words=excluded_words,
    )
    return gap_generator_oracle(problem; gap_executable=gap_executable)
end

end
