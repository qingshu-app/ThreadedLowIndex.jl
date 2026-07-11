using Test
using ThreadedLowIndex
using Oscar

@testset "OSCAR presentation extraction" begin
    extension_module = Base.get_extension(
        ThreadedLowIndex,
        :ThreadedLowIndexOscarExt,
    )
    @test extension_module !== nothing

    free = free_group(:alpha, :beta)
    free_presentation = presentation_data(free)
    @test free_presentation isa PresentationData
    @test free_presentation.ngens == 2
    @test isempty(free_presentation.relators)
    @test free_presentation.gen_names == ["alpha", "beta"]

    alpha, beta = gens(free)
    quotient, _ = quo(free, [alpha^2, beta^3, (alpha * beta)^2])
    quotient_presentation = presentation_data(quotient)
    @test quotient_presentation.ngens == 2
    @test quotient_presentation.relators == [
        [1, 1],
        [2, 2, 2],
        [1, 2, 1, 2],
    ]
    @test quotient_presentation.gen_names == ["alpha", "beta"]

    # The extension boundary returns only copied core data. The existing
    # search structures therefore cannot retain the source group object.
    problem = SearchProblem(quotient_presentation, 2; exact_index=2)
    state = SearchState(problem.max_index, quotient_presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    ThreadedLowIndex.search_serial!(collector, state, problem, stats)

    @test problem.presentation === quotient_presentation
    @test quotient_presentation.relators isa Vector{Word}
    @test all(word -> word isa Vector{Int}, quotient_presentation.relators)
    @test quotient_presentation.gen_names isa Vector{String}
    @test state.table isa Matrix{Int32}
    @test all(result -> result.table isa Matrix{Int32},
              ThreadedLowIndex.result_classes(collector))
end
