using Test
using ThreadedLowIndex

const RANDOM_GAP_TEST_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(@__DIR__, "GapOracle.jl"))
include(joinpath(RANDOM_GAP_TEST_ROOT, "exhaustive", "PermutationOracle.jl"))
include(joinpath(RANDOM_GAP_TEST_ROOT, "randomized", "RandomCases.jl"))

using .GapOracle

@testset "Stage 18 fixed-seed randomized GAP triple oracle" begin
    cases = release_random_cases(cases_per_seed=2)
    @test length(cases) == length(RELEASE_RANDOM_SEEDS) * 2
    for case in cases
        label = release_random_case_label(case)
        @testset "$label" begin
            problem = case.problem
            exact_index = problem.exact_index::Int
            julia_result = low_index_table_classes(
                problem.presentation,
                exact_index;
                exact_index=exact_index,
                required_words=problem.required_words,
                excluded_words=problem.excluded_words,
                ntasks=1,
            )
            julia_keys = Set(
                class.canonical_key for class in julia_result.classes
            )
            exhaustive_keys = bruteforce_action_keys(
                problem,
                exact_index;
                max_cases=10_000,
            )
            gap_result = gap_oracle(problem)
            gap_keys = gap_exact_keys(gap_result, exact_index)

            @test !isempty(gap_result.gap_version)
            @test julia_result.status.complete
            @test julia_keys == exhaustive_keys == gap_keys
        end
    end
end
