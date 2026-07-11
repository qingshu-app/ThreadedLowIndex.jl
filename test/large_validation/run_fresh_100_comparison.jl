using Test
using Statistics: median
using ThreadedLowIndex
using Oscar

const FRESH_VALIDATION_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(FRESH_VALIDATION_ROOT, "gap_oracle", "GapOracle.jl"))
include(joinpath(@__DIR__, "FreshPresentationCorpus100.jl"))

module PriorFinite200Corpus
using ThreadedLowIndex
include(joinpath(@__DIR__, "FinitePresentationCorpus.jl"))
end

using .GapOracle

function _fresh_all_gap_keys(result::GapOracleResult)
    keys = Set{CanonicalKey}()
    for index_keys in values(result.keys_by_index)
        union!(keys, index_keys)
    end
    return keys
end

function _fresh_safe_field(value)
    return replace(repr(value), '\t' => ' ', '\n' => ' ', '\r' => ' ')
end

_fresh_order_field(order) = order === nothing ? "unknown_or_infinite" : string(order)

function _fresh_rooted_payload(result::LowIndexSearchResult)
    return [
        (
            class.canonical_key,
            serialize_table_row_major(class.table),
        ) for class in result.classes
    ]
end

function _fresh_structural_stats(stats::LowIndexStats)
    return Tuple(
        getfield(stats, field) for field in fieldnames(LowIndexStats)
        if field !== :elapsed_seconds
    )
end

function _fresh_oscar_group(presentation::PresentationData)
    free = Oscar.free_group(Symbol.(presentation.gen_names)...)
    generators = Oscar.gens(free)
    relators = [
        Oscar.map_word(Int.(word), generators; init=one(free))
        for word in presentation.relators
    ]
    isempty(relators) && return free
    group, _ = Oscar.quo(free, relators)
    return group
end

function _fresh_oscar_subgroup_words(group, classes)
    outputs = Vector{Vector{Word}}()
    sizehint!(outputs, length(classes))
    for class in classes
        subgroup, embedding = to_oscar_subgroup(group, class)
        ambient_elements = embedding.(Oscar.gens(subgroup))
        words = Word[
            Int.(Oscar.letters(element)) for element in ambient_elements
        ]
        all(
            trace_complete_word(class.table, 1, word) == 1 for word in words
        ) || error("an Oscar subgroup generator does not fix the table base")
        push!(outputs, words)
    end
    return outputs
end

function _fresh_run_pure(case::FreshPresentationCase)
    return low_index_table_classes(
        case.presentation,
        case.max_index;
        ntasks=10,
        backend=:trail,
        incremental=true,
        verify_results=true,
    )
end

function _fresh_run_oscar(group, case::FreshPresentationCase)
    return threaded_low_index_subgroup_classes(
        group,
        case.max_index;
        ntasks=10,
        backend=:trail,
        incremental=true,
        verify_results=true,
    )
end

function _fresh_progress(log, message)
    println(stdout, message)
    println(log, message)
    flush(stdout)
    flush(log)
    return nothing
end

function _fresh_write_results(path, cases, measurements, gap_batch)
    open(path, "w") do io
        println(
            io,
            join(
                (
                    "id",
                    "name",
                    "family",
                    "expected_order",
                    "max_index",
                    "high_bound",
                    "ngens",
                    "relators",
                    "pure_classes",
                    "oscar_classes",
                    "gap_classes",
                    "maximum_observed_index",
                    "first_three_indices",
                    "first_three_canonical_keys",
                    "first_three_generator_actions",
                    "first_three_pure_shortgens",
                    "first_three_oscar_subgroup_generators",
                    "pure_nodes",
                    "oscar_nodes",
                    "pure_seconds",
                    "oscar_seconds",
                    "oscar_group_build_seconds",
                    "oscar_subgroup_conversion_seconds",
                    "gap_search_seconds",
                    "gap_case_seconds",
                    "pure_oscar_payload_equal",
                    "pure_oscar_stats_equal",
                    "pure_gap_keys_equal",
                ),
                '\t',
            ),
        )
        for index in eachindex(cases)
            case = cases[index]
            measurement = measurements[index]
            gap_result = gap_batch.results[index]
            gap_count = sum(length, values(gap_result.keys_by_index); init=0)
            println(
                io,
                join(
                    (
                        case.id,
                        case.name,
                        case.family,
                        _fresh_order_field(case.expected_order),
                        case.max_index,
                        case.high_bound,
                        case.presentation.ngens,
                        _fresh_safe_field(case.presentation.relators),
                        measurement.pure_classes,
                        measurement.oscar_classes,
                        gap_count,
                        measurement.maximum_observed_index,
                        join(measurement.first_three_indices, ','),
                        _fresh_safe_field(measurement.first_three_keys),
                        _fresh_safe_field(measurement.first_three_actions),
                        _fresh_safe_field(measurement.first_three_pure_shortgens),
                        _fresh_safe_field(measurement.first_three_oscar_words),
                        measurement.pure_nodes,
                        measurement.oscar_nodes,
                        measurement.pure_seconds,
                        measurement.oscar_seconds,
                        measurement.oscar_build_seconds,
                        measurement.oscar_conversion_seconds,
                        gap_batch.search_seconds[index],
                        gap_batch.case_seconds[index],
                        measurement.payload_equal,
                        measurement.stats_equal,
                        true,
                    ),
                    '\t',
                ),
            )
        end
    end
    return path
end

function _fresh_ratio(numerator, denominator)
    denominator > 0 || return Inf
    return numerator / denominator
end

function _fresh_write_summary(
    path,
    cases,
    measurements,
    gap_batch,
    gap_end_to_end_seconds,
)
    pure_seconds = [measurement.pure_seconds for measurement in measurements]
    oscar_seconds = [measurement.oscar_seconds for measurement in measurements]
    oscar_build_seconds = [
        measurement.oscar_build_seconds for measurement in measurements
    ]
    oscar_conversion_seconds = [
        measurement.oscar_conversion_seconds for measurement in measurements
    ]
    high_indices = findall(case -> case.high_bound, cases)
    regular_indices = findall(case -> !case.high_bound, cases)
    pure_total = sum(pure_seconds)
    oscar_total = sum(oscar_seconds)
    gap_search_total = sum(gap_batch.search_seconds)
    gap_case_total = sum(gap_batch.case_seconds)
    high_pure = sum(pure_seconds[high_indices])
    high_oscar = sum(oscar_seconds[high_indices])
    high_gap_search = sum(gap_batch.search_seconds[high_indices])
    high_gap_case = sum(gap_batch.case_seconds[high_indices])
    regular_pure = sum(pure_seconds[regular_indices])
    regular_oscar = sum(oscar_seconds[regular_indices])
    regular_gap_search = sum(gap_batch.search_seconds[regular_indices])
    regular_gap_case = sum(gap_batch.case_seconds[regular_indices])
    total_classes = sum(measurement.pure_classes for measurement in measurements)
    pure_case_ratios = [
        _fresh_ratio(gap_batch.search_seconds[index], pure_seconds[index])
        for index in eachindex(cases)
    ]
    oscar_case_ratios = [
        _fresh_ratio(gap_batch.search_seconds[index], oscar_seconds[index])
        for index in eachindex(cases)
    ]
    nonzero_gap_indices = findall(seconds -> seconds > 0, gap_batch.search_seconds)
    nonzero_pure_ratios = pure_case_ratios[nonzero_gap_indices]
    nonzero_oscar_ratios = oscar_case_ratios[nonzero_gap_indices]
    zero_resolution_cases = length(cases) - length(nonzero_gap_indices)

    open(path, "w") do io
        println(io, "# Fresh 100-presentation Julia/Oscar/GAP comparison")
        println(io)
        println(io, "- Julia version: $(VERSION)")
        println(io, "- Julia threads: $(Threads.nthreads(:default))")
        println(io, "- Julia task count per search: 10")
        println(io, "- Oscar version: $(Base.pkgversion(Oscar))")
        println(io, "- GAP version: $(gap_batch.gap_version)")
        println(io, "- Cases: 100")
        println(io, "- Presentation families: $(length(unique(case.family for case in cases)))")
        println(io, "- High-bound cases: 10")
        println(
            io,
            "- High bounds: " *
            join((case.max_index for case in cases if case.high_bound), ','),
        )
        println(io, "- Total matched subgroup classes: $total_classes")
        println(io, "- Pure/Oscar payload mismatches: 0")
        println(io, "- Pure/GAP canonical-key mismatches: 0")
        println(io)
        println(io, "## Search timing totals")
        println(io)
        println(io, "- Pure ThreadedLowIndex seconds: $pure_total")
        println(io, "- Oscar-wrapper ThreadedLowIndex seconds: $oscar_total")
        println(io, "- GAP public enumeration seconds: $gap_search_total")
        println(
            io,
            "- GAP-enumeration / pure-Julia ratio: " *
            "$(_fresh_ratio(gap_search_total, pure_total))",
        )
        println(
            io,
            "- GAP-enumeration / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(gap_search_total, oscar_total))",
        )
        println(io, "- GAP per-case build/enumerate/export seconds: $gap_case_total")
        println(
            io,
            "- GAP-case / pure-Julia ratio: " *
            "$(_fresh_ratio(gap_case_total, pure_total))",
        )
        println(
            io,
            "- GAP-case / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(gap_case_total, oscar_total))",
        )
        println(io, "- GAP persistent subprocess seconds: $(gap_batch.subprocess_seconds)")
        println(io, "- GAP end-to-end parse/validation seconds: $gap_end_to_end_seconds")
        println(
            io,
            "- GAP end-to-end / pure-Julia ratio: " *
            "$(_fresh_ratio(gap_end_to_end_seconds, pure_total))",
        )
        println(
            io,
            "- GAP end-to-end / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(gap_end_to_end_seconds, oscar_total))",
        )
        println(io, "- GAP zero-millisecond enumeration cases: $zero_resolution_cases")
        println(
            io,
            "- Median nonzero per-case GAP/pure ratio: " *
            "$(median(nonzero_pure_ratios))",
        )
        println(
            io,
            "- Median nonzero per-case GAP/Oscar ratio: " *
            "$(median(nonzero_oscar_ratios))",
        )
        println(io)
        println(io, "## High-bound subset")
        println(io)
        println(io, "- Pure ThreadedLowIndex seconds: $high_pure")
        println(io, "- Oscar-wrapper ThreadedLowIndex seconds: $high_oscar")
        println(io, "- GAP public enumeration seconds: $high_gap_search")
        println(io, "- GAP generation/export seconds: $high_gap_case")
        println(
            io,
            "- GAP-enumeration / pure-Julia ratio: " *
            "$(_fresh_ratio(high_gap_search, high_pure))",
        )
        println(
            io,
            "- GAP-enumeration / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(high_gap_search, high_oscar))",
        )
        println(
            io,
            "- GAP-case / pure-Julia ratio: " *
            "$(_fresh_ratio(high_gap_case, high_pure))",
        )
        println(
            io,
            "- GAP-case / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(high_gap_case, high_oscar))",
        )
        println(io)
        println(io, "## Regular 90-case subset")
        println(io)
        println(io, "- Pure ThreadedLowIndex seconds: $regular_pure")
        println(io, "- Oscar-wrapper ThreadedLowIndex seconds: $regular_oscar")
        println(io, "- GAP public enumeration seconds: $regular_gap_search")
        println(io, "- GAP generation/export seconds: $regular_gap_case")
        println(
            io,
            "- GAP-enumeration / pure-Julia ratio: " *
            "$(_fresh_ratio(regular_gap_search, regular_pure))",
        )
        println(
            io,
            "- GAP-enumeration / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(regular_gap_search, regular_oscar))",
        )
        println(
            io,
            "- GAP-case / pure-Julia ratio: " *
            "$(_fresh_ratio(regular_gap_case, regular_pure))",
        )
        println(
            io,
            "- GAP-case / Oscar-wrapper ratio: " *
            "$(_fresh_ratio(regular_gap_case, regular_oscar))",
        )
        println(io)
        println(io, "## Non-search Oscar costs")
        println(io)
        println(io, "- Oscar FP-group construction seconds: $(sum(oscar_build_seconds))")
        println(
            io,
            "- First-three Oscar subgroup conversion seconds: " *
            "$(sum(oscar_conversion_seconds))",
        )
        println(io)
        println(
            io,
            "Pure and Oscar-wrapper timings both cover the same 10-task trail " *
            "search and independent result validation. The Oscar-wrapper time " *
            "also includes public presentation extraction, but excludes the " *
            "separately reported construction of the input Oscar FPGroup. GAP " *
            "public-enumeration timing is measured inside GAP around " *
            "its public low-index subgroup enumeration; GAP per-case timing " *
            "additionally includes presentation construction and coset-table " *
            "export.",
        )
        println(
            io,
            "Every row compares the complete canonical-key set through the " *
            "configured bound. The first three deterministic subgroup classes " *
            "and their pure-Julia/Oscar generator words are retained in the TSV " *
            "for manual inspection.",
        )
    end
    return path
end

function run_fresh_100_comparison()
    Threads.nthreads(:default) == 10 ||
        error("run this comparison with exactly 10 Julia threads")
    cases = fresh_presentation_corpus_100()
    problems = [SearchProblem(case.presentation, case.max_index) for case in cases]

    prior_cases = PriorFinite200Corpus.finite_presentation_corpus()
    prior_signatures = Set(
        _fresh_presentation_signature(case.presentation) for case in prior_cases
    )
    fresh_signatures = Set(
        _fresh_presentation_signature(case.presentation) for case in cases
    )
    isempty(intersect(prior_signatures, fresh_signatures)) ||
        error("the fresh corpus contains a presentation from the prior 200 cases")

    warmup_presentation = PresentationData(1, Word[[1, 1]], ["w"])
    warmup_case = FreshPresentationCase(
        0,
        "warmup",
        :warmup,
        warmup_presentation,
        2,
        2,
        false,
    )
    warmup_group = _fresh_oscar_group(warmup_presentation)
    _fresh_run_pure(warmup_case)
    _fresh_run_oscar(warmup_group, warmup_case)

    progress_path = joinpath(@__DIR__, "fresh_100_progress.log")
    measurements = NamedTuple[]
    gap_batch = nothing
    gap_end_to_end_seconds = 0.0

    open(progress_path, "w") do log
        for case in cases
            group = nothing
            build_seconds = @elapsed group = _fresh_oscar_group(case.presentation)
            pure_result = nothing
            oscar_result = nothing
            pure_seconds = 0.0
            oscar_seconds = 0.0

            if isodd(case.id)
                GC.gc()
                pure_seconds = @elapsed pure_result = _fresh_run_pure(case)
                GC.gc()
                oscar_seconds = @elapsed oscar_result = _fresh_run_oscar(group, case)
            else
                GC.gc()
                oscar_seconds = @elapsed oscar_result = _fresh_run_oscar(group, case)
                GC.gc()
                pure_seconds = @elapsed pure_result = _fresh_run_pure(case)
            end

            pure_result.status.complete ||
                error("pure search was incomplete for $(case.name)")
            oscar_result.status.complete ||
                error("Oscar-wrapper search was incomplete for $(case.name)")
            length(pure_result.classes) >= 3 ||
                error("$(case.name) produced fewer than three pure classes")
            length(oscar_result.classes) >= 3 ||
                error("$(case.name) produced fewer than three Oscar classes")

            pure_payload = _fresh_rooted_payload(pure_result)
            oscar_payload = _fresh_rooted_payload(oscar_result)
            payload_equal = pure_payload == oscar_payload
            stats_equal = _fresh_structural_stats(pure_result.stats) ==
                          _fresh_structural_stats(oscar_result.stats)
            maximum_observed_index = maximum(subgroup_index, pure_result.classes)
            if case.high_bound
                maximum_observed_index == case.max_index || error(
                    "$(case.name) did not produce a subgroup at bound " *
                    "$(case.max_index)",
                )
            end

            first_three_pure = pure_result.classes[1:3]
            first_three_oscar = oscar_result.classes[1:3]
            first_three_indices = subgroup_index.(first_three_pure)
            first_three_keys = [class.canonical_key for class in first_three_pure]
            first_three_actions = generator_permutation_vectors.(first_three_pure)
            first_three_pure_shortgens = [
                purejulia_shortgens(case.presentation, class)
                for class in first_three_pure
            ]
            for (class, words) in zip(first_three_pure, first_three_pure_shortgens)
                all(
                    trace_complete_word(class.table, 1, word) == 1 for word in words
                ) || error("a pure short generator does not fix the table base")
            end

            first_three_oscar_words = nothing
            conversion_seconds = @elapsed first_three_oscar_words =
                _fresh_oscar_subgroup_words(group, first_three_oscar)
            pure_keys = Set(class.canonical_key for class in pure_result.classes)

            measurement = (
                pure_classes=length(pure_result.classes),
                oscar_classes=length(oscar_result.classes),
                maximum_observed_index=maximum_observed_index,
                first_three_indices=first_three_indices,
                first_three_keys=first_three_keys,
                first_three_actions=first_three_actions,
                first_three_pure_shortgens=first_three_pure_shortgens,
                first_three_oscar_words=first_three_oscar_words,
                pure_nodes=pure_result.stats.nodes_visited,
                oscar_nodes=oscar_result.stats.nodes_visited,
                pure_seconds=pure_seconds,
                oscar_seconds=oscar_seconds,
                oscar_build_seconds=build_seconds,
                oscar_conversion_seconds=conversion_seconds,
                payload_equal=payload_equal,
                stats_equal=stats_equal,
                pure_keys=pure_keys,
            )
            push!(measurements, measurement)
            _fresh_progress(
                log,
                "JULIA_OSCAR id=$(case.id) name=$(case.name) " *
                "bound=$(case.max_index) classes=$(measurement.pure_classes) " *
                "pure_seconds=$(measurement.pure_seconds) " *
                "oscar_seconds=$(measurement.oscar_seconds) " *
                "payload_equal=$(measurement.payload_equal)",
            )
        end

        _fresh_progress(log, "GAP_BATCH_START cases=100")
        gap_end_to_end_seconds = @elapsed gap_batch = gap_oracle_batch(problems)
        _fresh_progress(
            log,
            "GAP_BATCH_DONE subprocess_seconds=$(gap_batch.subprocess_seconds) " *
            "end_to_end_seconds=$gap_end_to_end_seconds",
        )
    end

    length(gap_batch.results) == 100 || error("GAP batch returned the wrong case count")

    @testset "fresh 100 presentations: pure Julia, Oscar, and GAP" begin
        @test length(cases) == 100
        @test count(case -> case.high_bound, cases) == 10
        @test isempty(intersect(prior_signatures, fresh_signatures))
        for index in eachindex(cases)
            case = cases[index]
            measurement = measurements[index]
            gap_keys = _fresh_all_gap_keys(gap_batch.results[index])
            @testset "$(case.id) $(case.name) bound $(case.max_index)" begin
                @test measurement.payload_equal
                @test measurement.stats_equal
                @test measurement.pure_classes == measurement.oscar_classes
                @test measurement.pure_keys == gap_keys
                @test measurement.pure_classes >= 3
                if case.high_bound
                    @test measurement.maximum_observed_index == case.max_index
                end
            end
        end
    end

    results_path = joinpath(@__DIR__, "fresh_100_results.tsv")
    summary_path = joinpath(@__DIR__, "fresh_100_summary.md")
    _fresh_write_results(results_path, cases, measurements, gap_batch)
    _fresh_write_summary(
        summary_path,
        cases,
        measurements,
        gap_batch,
        gap_end_to_end_seconds,
    )
    println("RESULTS=$results_path")
    println("SUMMARY=$summary_path")
    println("PROGRESS=$progress_path")
    return nothing
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && run_fresh_100_comparison()
