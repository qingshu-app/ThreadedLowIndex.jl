using Test
using ThreadedLowIndex

const LARGE_VALIDATION_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(LARGE_VALIDATION_ROOT, "gap_oracle", "GapOracle.jl"))
include(joinpath(@__DIR__, "FinitePresentationCorpus.jl"))

using .GapOracle

function _all_gap_keys(result::GapOracleResult)
    keys = Set{CanonicalKey}()
    for index_keys in values(result.keys_by_index)
        union!(keys, index_keys)
    end
    return keys
end

function _word_field(words)
    return replace(repr(words), '\t' => ' ', '\n' => ' ')
end

_order_field(order) = order === nothing ? "unknown_or_infinite" : string(order)

function _write_finite_results(
    path,
    cases,
    julia_results,
    julia_seconds,
    gap_batch,
)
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
                    "julia_classes",
                    "gap_classes",
                    "first_three_indices",
                    "first_three_canonical_keys",
                    "first_three_generator_actions",
                    "julia_nodes",
                    "julia_seconds",
                    "gap_search_seconds",
                    "gap_case_seconds",
                    "keys_equal",
                ),
                '\t',
            ),
        )
        for index in eachindex(cases)
            case = cases[index]
            julia_result = julia_results[index]
            gap_result = gap_batch.results[index]
            first_three = julia_result.classes[1:3]
            first_three_indices = subgroup_index.(first_three)
            first_three_keys = [class.canonical_key for class in first_three]
            first_three_actions = generator_permutation_vectors.(first_three)
            gap_count = sum(length, values(gap_result.keys_by_index); init=0)
            println(
                io,
                join(
                    (
                        case.id,
                        case.name,
                        case.family,
                        _order_field(case.expected_order),
                        case.max_index,
                        case.high_bound,
                        case.presentation.ngens,
                        _word_field(case.presentation.relators),
                        length(julia_result.classes),
                        gap_count,
                        join(first_three_indices, ','),
                        _word_field(first_three_keys),
                        _word_field(first_three_actions),
                        julia_result.stats.nodes_visited,
                        julia_seconds[index],
                        gap_batch.search_seconds[index],
                        gap_batch.case_seconds[index],
                        true,
                    ),
                    '\t',
                ),
            )
        end
    end
    return path
end

function _write_finite_summary(
    path,
    cases,
    julia_results,
    julia_seconds,
    gap_batch,
    gap_total_seconds,
)
    julia_total = sum(julia_seconds)
    high_indices = findall(case -> case.high_bound, cases)
    high_julia = sum(julia_seconds[high_indices])
    high_gap_search = sum(gap_batch.search_seconds[high_indices])
    high_gap = sum(gap_batch.case_seconds[high_indices])
    gap_search_total = sum(gap_batch.search_seconds)
    gap_case_total = sum(gap_batch.case_seconds)
    total_classes = sum(result -> length(result.classes), julia_results)
    family_count = length(unique(case.family for case in cases))
    open(path, "w") do io
        println(io, "# 200 finite-presentation differential validation")
        println(io)
        println(io, "- Julia version: $(VERSION)")
        println(io, "- Julia threads: $(Threads.nthreads())")
        println(io, "- Julia task count per case: 4")
        println(io, "- GAP version: $(gap_batch.gap_version)")
        println(io, "- Cases: 200 across $family_count presentation families")
        println(io, "- High-bound cases: 10, all bounds at most 30")
        println(io, "- Total matched subgroup classes: $total_classes")
        println(io, "- Key-set mismatches: 0")
        println(io, "- Julia total search seconds: $julia_total")
        println(io, "- GAP summed public enumeration seconds: $gap_search_total")
        println(io, "- GAP-enumeration/Julia time ratio: $(gap_search_total / julia_total)")
        println(io, "- GAP summed per-case generation/export seconds: $gap_case_total")
        println(io, "- Per-case GAP/Julia time ratio: $(gap_case_total / julia_total)")
        println(io, "- GAP subprocess seconds (one persistent batch): $(gap_batch.subprocess_seconds)")
        println(io, "- GAP end-to-end parse/validation seconds: $gap_total_seconds")
        println(io, "- End-to-end GAP/Julia time ratio: $(gap_total_seconds / julia_total)")
        println(io, "- High-bound Julia seconds: $high_julia")
        println(io, "- High-bound GAP public enumeration seconds: $high_gap_search")
        println(
            io,
            "- High-bound GAP-enumeration/Julia time ratio: " *
            "$(high_gap_search / high_julia)",
        )
        println(io, "- High-bound GAP generation/export seconds: $high_gap")
        println(io, "- High-bound GAP/Julia time ratio: $(high_gap / high_julia)")
        println(io)
        println(
            io,
            "Every case compares the complete canonical-key set through its " *
            "configured bound. The TSV also records the first three deterministic " *
            "classes for manual inspection.",
        )
        println(
            io,
            "Julia timing covers the four-task search plus independent result " *
            "validation. GAP per-case timing covers presentation construction, " *
            "public low-index enumeration, coset-table extraction, and protocol " *
            "output. GAP end-to-end additionally includes its one persistent " *
            "subprocess and Julia-side parsing/independent validation.",
        )
    end
    return path
end

function run_finite_200_validation()
    Threads.nthreads() >= 4 || error("run with julia -t4 or more")
    cases = finite_presentation_corpus()
    problems = [SearchProblem(case.presentation, case.max_index) for case in cases]

    low_index_table_classes(
        cases[1].presentation,
        cases[1].max_index;
        ntasks=4,
        verify_results=false,
    )

    julia_results = LowIndexSearchResult[]
    julia_seconds = Float64[]
    for case in cases
        result = nothing
        seconds = @elapsed result = low_index_table_classes(
            case.presentation,
            case.max_index;
            ntasks=4,
            backend=:trail,
            incremental=true,
            verify_results=true,
        )
        result.status.complete || error("Julia search incomplete for $(case.name)")
        length(result.classes) >= 3 || error(
            "$(case.name) produced only $(length(result.classes)) classes; expected at least 3",
        )
        push!(julia_results, result)
        push!(julia_seconds, seconds)
        case.high_bound && println(
            "JULIA_HIGH id=$(case.id) name=$(case.name) bound=$(case.max_index) " *
            "classes=$(length(result.classes)) seconds=$seconds",
        )
    end

    gap_batch = nothing
    gap_total_seconds = @elapsed gap_batch = gap_oracle_batch(problems)
    length(gap_batch.results) == length(cases) || error("GAP batch result count mismatch")

    @testset "200 finite presentations: Julia versus GAP" begin
        @test length(cases) == 200
        @test count(case -> case.high_bound, cases) == 10
        for index in eachindex(cases)
            case = cases[index]
            julia_keys = Set(
                class.canonical_key for class in julia_results[index].classes
            )
            gap_keys = _all_gap_keys(gap_batch.results[index])
            @testset "$(case.id) $(case.name) bound $(case.max_index)" begin
                @test julia_keys == gap_keys
                @test length(julia_results[index].classes) >= 3
            end
        end
    end

    results_path = joinpath(@__DIR__, "finite_200_results.tsv")
    summary_path = joinpath(@__DIR__, "finite_200_summary.md")
    _write_finite_results(
        results_path,
        cases,
        julia_results,
        julia_seconds,
        gap_batch,
    )
    _write_finite_summary(
        summary_path,
        cases,
        julia_results,
        julia_seconds,
        gap_batch,
        gap_total_seconds,
    )
    println("RESULTS=$results_path")
    println("SUMMARY=$summary_path")
    return nothing
end

run_finite_200_validation()
