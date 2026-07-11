using ThreadedLowIndex
using Oscar

include(joinpath(@__DIR__, "FinitePresentationCorpus.jl"))

const SHORTGENS_COSET_LIMIT = 262_144_000
Oscar.GAP.Globals.CosetTableDefaultMaxLimit = SHORTGENS_COSET_LIMIT

function _oscar_group(presentation::PresentationData)
    free = free_group(Symbol.(presentation.gen_names)...)
    relators = [
        word_to_oscar_element(free, relator)
        for relator in presentation.relators
    ]
    group, _ = quo(free, relators)
    return group
end

function _subgroup_from_ambient_words(group, words::Vector{Word})
    elements = word_to_oscar_element.(Ref(group), words)
    isempty(elements) && return first(trivial_subgroup(group))
    return first(sub(group, elements; check=false))
end

function _subgroup_from_ambient_elements(group, elements)
    isempty(elements) && return first(trivial_subgroup(group))
    ordered = collect(elements)
    sort!(
        ordered;
        by=element -> begin
            word = Int.(Oscar.letters(element))
            (length(word), Tuple(word))
        end,
    )
    return first(sub(group, ordered; check=false))
end

_clean_field(value) = replace(string(value), '\t' => ' ', '\n' => ' ')

mutable struct ShortgensCaseStats
    classes::Int
    pure_checked::Int
    oscar_checked::Int
    pure_failures::Int
    oscar_failures::Int
    conversion_failures::Int
    pure_seconds::Float64
    oscar_seconds::Float64
    validation_seconds::Float64
    raw_generators::Int
    pure_generators::Int
    oscar_generators::Int
    raw_word_length::Int
    pure_word_length::Int
    oscar_word_length::Int
end

ShortgensCaseStats(classes) = ShortgensCaseStats(
    classes,
    0,
    0,
    0,
    0,
    0,
    0.0,
    0.0,
    0.0,
    0,
    0,
    0,
    0,
    0,
    0,
)

function _write_result_header(io)
    println(
        io,
        join(
            (
                "id",
                "name",
                "family",
                "max_index",
                "classes",
                "pure_checked",
                "oscar_checked",
                "pure_failures",
                "oscar_failures",
                "conversion_failures",
                "search_seconds",
                "pure_seconds",
                "oscar_seconds",
                "validation_seconds",
                "raw_generators",
                "pure_generators",
                "oscar_generators",
                "raw_word_length",
                "pure_word_length",
                "oscar_word_length",
            ),
            '\t',
        ),
    )
    flush(io)
end

function _write_failure_header(io)
    println(io, "case_id\tcase_name\tclass_index\tstage\terror")
    flush(io)
end

function _record_failure(io, case, class_index, stage, exception)
    println(
        io,
        join(
            (
                case.id,
                case.name,
                class_index,
                stage,
                _clean_field(sprint(showerror, exception)),
            ),
            '\t',
        ),
    )
    flush(io)
end

function _validate_class!(stats, failure_io, case, group, class, class_index)
    verbose = stats.classes <= 100
    function stage(name)
        verbose || return
        println("CLASS_STAGE case=$(case.id) class=$class_index stage=$name")
        flush(stdout)
    end

    raw_words = schreier_generators(class)
    stats.raw_generators += length(raw_words)
    stats.raw_word_length += sum(length, raw_words)

    stage(:conversion_start)
    expected, expected_embedding = try
        started = time_ns()
        subgroup_and_embedding = to_oscar_subgroup(group, class)
        stats.validation_seconds += (time_ns() - started) / 1.0e9
        subgroup_and_embedding
    catch exception
        stats.conversion_failures += 1
        _record_failure(failure_io, case, class_index, :conversion, exception)
        return nothing
    end
    stage(:conversion_done)

    try
        stage(:pure_start)
        started = time_ns()
        pure_words = purejulia_shortgens(case.presentation, class)
        stats.pure_seconds += (time_ns() - started) / 1.0e9
        stats.pure_generators += length(pure_words)
        stats.pure_word_length += sum(length, pure_words)

        all(
            trace_complete_word(class.table, 1, word) == 1
            for word in pure_words
        ) || error("a pure Julia word does not fix the subgroup base coset")

        started = time_ns()
        pure_elements = word_to_oscar_element.(Ref(group), pure_words)
        pure_subgroup = _subgroup_from_ambient_elements(group, pure_elements)
        all(element -> element in expected, pure_elements) || error(
            "purejulia_shortgens subgroup is not contained in the original subgroup",
        )
        all(
            generator -> expected_embedding(generator) in pure_subgroup,
            gens(expected),
        ) || error(
            "the original subgroup is not contained in the purejulia_shortgens subgroup",
        )
        stats.validation_seconds += (time_ns() - started) / 1.0e9
        stats.pure_checked += 1
        stage(:pure_done)
    catch exception
        stats.pure_failures += 1
        _record_failure(failure_io, case, class_index, :purejulia_shortgens, exception)
    end

    try
        stage(:oscar_start)
        started = time_ns()
        oscar_elements = shortgens(expected)
        stage(:oscar_shortening_done)
        stats.oscar_seconds += (time_ns() - started) / 1.0e9
        stats.oscar_generators += length(oscar_elements)
        oscar_lengths = length.(Oscar.letters.(oscar_elements))
        stats.oscar_word_length += sum(oscar_lengths)

        # shortgens returns clean ambient FPGroupElem values, but OSCAR may
        # expose an equal, non-identical ambient parent through full_group(K).
        # Read the public letter representation directly for the independent
        # coset-table containment check; subgroup membership below performs
        # the actual OSCAR-side bidirectional test.
        oscar_words = [Int.(Oscar.letters(element)) for element in oscar_elements]
        foreach(word -> validate_word(word, case.presentation.ngens), oscar_words)
        all(
            trace_complete_word(class.table, 1, word) == 1
            for word in oscar_words
        ) || error("an Oscar shortgens word does not fix the subgroup base coset")

        started = time_ns()
        oscar_subgroup = _subgroup_from_ambient_elements(group, oscar_elements)
        stage(:oscar_forward_containment_start)
        all(element -> element in expected, oscar_elements) || error(
            "Oscar shortgens subgroup is not contained in the original subgroup",
        )
        stage(:oscar_forward_containment_done)
        stage(:oscar_reverse_containment_start)
        all(
            generator -> expected_embedding(generator) in oscar_subgroup,
            gens(expected),
        ) || error(
            "the original subgroup is not contained in the Oscar shortgens subgroup",
        )
        stage(:oscar_reverse_containment_done)
        stats.validation_seconds += (time_ns() - started) / 1.0e9
        stats.oscar_checked += 1
        stage(:oscar_done)
    catch exception
        stats.oscar_failures += 1
        _record_failure(failure_io, case, class_index, :oscar_shortgens, exception)
    end
    return nothing
end

function _write_case_result(io, case, stats, search_seconds)
    println(
        io,
        join(
            (
                case.id,
                case.name,
                case.family,
                case.max_index,
                stats.classes,
                stats.pure_checked,
                stats.oscar_checked,
                stats.pure_failures,
                stats.oscar_failures,
                stats.conversion_failures,
                search_seconds,
                stats.pure_seconds,
                stats.oscar_seconds,
                stats.validation_seconds,
                stats.raw_generators,
                stats.pure_generators,
                stats.oscar_generators,
                stats.raw_word_length,
                stats.pure_word_length,
                stats.oscar_word_length,
            ),
            '\t',
        ),
    )
    flush(io)
end

function run_shortgens_200()
    Threads.nthreads() >= 1 || error("Julia must provide at least one thread")
    cases = finite_presentation_corpus()
    case_start = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 1
    case_stop = length(ARGS) >= 2 ? parse(Int, ARGS[2]) : length(cases)
    class_limit = length(ARGS) >= 3 ? parse(Int, ARGS[3]) : typemax(Int)
    worker_id = length(ARGS) >= 4 ? parse(Int, ARGS[4]) : 1
    worker_count = length(ARGS) >= 5 ? parse(Int, ARGS[5]) : 1
    requested_class_start = length(ARGS) >= 6 ? parse(Int, ARGS[6]) : 1
    requested_class_stop = length(ARGS) >= 7 ? parse(Int, ARGS[7]) : typemax(Int)
    1 <= case_start <= case_stop <= length(cases) || error("invalid case range")
    1 <= worker_id <= worker_count || error("invalid worker id/count")
    1 <= requested_class_start <= requested_class_stop || error("invalid class range")
    assigned_case_ids = if haskey(ENV, "SHORTGENS_CASE_IDS")
        Set(parse.(Int, split(ENV["SHORTGENS_CASE_IDS"], ',')))
    else
        nothing
    end

    full_run = case_start == 1 && case_stop == length(cases) &&
               class_limit == typemax(Int) && worker_count == 1 &&
               requested_class_start == 1 && requested_class_stop == typemax(Int)
    suffix = if full_run
        ""
    elseif worker_count > 1
        "_worker_$(worker_id)_of_$(worker_count)"
    else
        "_$(case_start)_$(case_stop)_$(class_limit)_" *
        "$(requested_class_start)_$(requested_class_stop)"
    end
    results_path = joinpath(@__DIR__, "shortgens_200_results$suffix.tsv")
    failures_path = joinpath(@__DIR__, "shortgens_200_failures$suffix.tsv")
    summary_path = joinpath(@__DIR__, "shortgens_200_summary$suffix.md")

    total_classes = 0
    total_pure_checked = 0
    total_oscar_checked = 0
    total_pure_failures = 0
    total_oscar_failures = 0
    total_conversion_failures = 0
    total_search_seconds = 0.0
    total_pure_seconds = 0.0
    total_oscar_seconds = 0.0
    total_validation_seconds = 0.0
    total_started = time_ns()

    open(results_path, "w") do result_io
        open(failures_path, "w") do failure_io
            _write_result_header(result_io)
            _write_failure_header(failure_io)

            for case_index in case_start:case_stop
                assigned_case_ids === nothing ||
                    case_index in assigned_case_ids || continue
                case = cases[case_index]
                group = _oscar_group(case.presentation)
                result = nothing
                search_seconds = @elapsed result = low_index_table_classes(
                    case.presentation,
                    case.max_index;
                    ntasks=min(4, Threads.nthreads()),
                    backend=:trail,
                    verify_results=true,
                )
                result.status.complete || error("incomplete search for $(case.name)")
                selected_count = min(length(result.classes), class_limit)
                class_start = min(requested_class_start, selected_count + 1)
                class_stop = min(requested_class_stop, selected_count)
                selected_indices = Int[]
                if class_start <= class_stop
                    for class_index in class_start:class_stop
                        if assigned_case_ids === nothing
                            mod(class_index - worker_id, worker_count) == 0 || continue
                        end
                        push!(selected_indices, class_index)
                    end
                end
                stats = ShortgensCaseStats(length(selected_indices))

                for class_index in selected_indices
                    _validate_class!(
                        stats,
                        failure_io,
                        case,
                        group,
                        result.classes[class_index],
                        class_index,
                    )
                    if class_index % 1_000 == worker_id % 1_000 ||
                       selected_count <= 100
                        println(
                            "PROGRESS case=$(case.id)/$(case_stop) " *
                            "name=$(case.name) class=$class_index/$selected_count " *
                            "worker=$worker_id/$worker_count " *
                            "pure_failures=$(stats.pure_failures) " *
                            "oscar_failures=$(stats.oscar_failures)",
                        )
                        flush(stdout)
                    end
                end

                _write_case_result(result_io, case, stats, search_seconds)
                total_classes += stats.classes
                total_pure_checked += stats.pure_checked
                total_oscar_checked += stats.oscar_checked
                total_pure_failures += stats.pure_failures
                total_oscar_failures += stats.oscar_failures
                total_conversion_failures += stats.conversion_failures
                total_search_seconds += search_seconds
                total_pure_seconds += stats.pure_seconds
                total_oscar_seconds += stats.oscar_seconds
                total_validation_seconds += stats.validation_seconds
                println(
                    "CASE_DONE id=$(case.id) name=$(case.name) " *
                    "classes=$(stats.classes) pure=$(stats.pure_checked) " *
                    "oscar=$(stats.oscar_checked) " *
                    "failures=$(stats.pure_failures + stats.oscar_failures + stats.conversion_failures)",
                )
                flush(stdout)
                GC.gc()
            end
        end
    end

    wall_seconds = (time_ns() - total_started) / 1.0e9
    open(summary_path, "w") do io
        println(io, "# 200-presentation short-generator validation")
        println(io)
        println(io, "- Julia version: $(VERSION)")
        println(io, "- Julia threads: $(Threads.nthreads())")
        println(io, "- Worker: $worker_id/$worker_count")
        println(io, "- GAP coset limit: $SHORTGENS_COSET_LIMIT")
        println(io, "- Case range: $case_start:$case_stop")
        println(io, "- Class limit per case: $class_limit")
        println(io, "- Requested class range: $requested_class_start:$requested_class_stop")
        println(
            io,
            "- Assigned case ids: " *
            (assigned_case_ids === nothing ? "all in range" : join(sort!(collect(assigned_case_ids)), ',')),
        )
        println(io, "- Subgroup classes tested: $total_classes")
        println(io, "- Pure Julia equal subgroups: $total_pure_checked")
        println(io, "- Oscar equal subgroups: $total_oscar_checked")
        println(io, "- Pure Julia failures: $total_pure_failures")
        println(io, "- Oscar failures: $total_oscar_failures")
        println(io, "- Subgroup conversion failures: $total_conversion_failures")
        println(io, "- Search seconds: $total_search_seconds")
        println(io, "- Pure Julia shortening seconds: $total_pure_seconds")
        println(io, "- Oscar shortening seconds: $total_oscar_seconds")
        println(io, "- Equality validation seconds: $total_validation_seconds")
        println(io, "- End-to-end wall seconds: $wall_seconds")
        println(io)
        println(io, "Equality is checked by explicit subgroup containment in both directions.")
    end

    println("RESULTS=$results_path")
    println("FAILURES=$failures_path")
    println("SUMMARY=$summary_path")
    total_pure_failures == 0 || error("pure Julia short-generator failures occurred")
    total_oscar_failures == 0 || error("Oscar short-generator failures occurred")
    total_conversion_failures == 0 || error("subgroup conversion failures occurred")
    total_pure_checked == total_classes || error("not every pure Julia class was checked")
    total_oscar_checked == total_classes || error("not every Oscar class was checked")
    return nothing
end

run_shortgens_200()
