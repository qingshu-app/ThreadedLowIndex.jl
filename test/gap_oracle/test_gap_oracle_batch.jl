using Test
using ThreadedLowIndex

include(joinpath(@__DIR__, "GapOracle.jl"))
include(joinpath(@__DIR__, "..", "large_validation", "FinitePresentationCorpus.jl"))

using .GapOracle

function all_keys(result::GapOracleResult)
    keys = Set{CanonicalKey}()
    for index_keys in values(result.keys_by_index)
        union!(keys, index_keys)
    end
    return keys
end

@testset "persistent GAP batch protocol" begin
    corpus = finite_presentation_corpus()
    cases = [corpus[1], corpus[end]]
    problems = [SearchProblem(case.presentation, case.max_index) for case in cases]
    batch = gap_oracle_batch(problems)

    @test !isempty(batch.gap_version)
    @test length(batch.results) == 2
    @test length(batch.search_seconds) == 2
    @test length(batch.case_seconds) == 2
    @test all(seconds -> seconds >= 0, batch.search_seconds)
    @test all(seconds -> seconds >= 0, batch.case_seconds)
    @test batch.subprocess_seconds >= 0

    for (problem, batch_result) in zip(problems, batch.results)
        single_result = gap_oracle(problem)
        @test all_keys(batch_result) == all_keys(single_result)
    end
end
