using Test
using ThreadedLowIndex

const PROJECT_ROOT = normpath(joinpath(@__DIR__, ".."))

@testset "Stage 0 package skeleton" begin
    @test nameof(ThreadedLowIndex) == :ThreadedLowIndex

    for directory in (
        "src",
        "ext",
        "test/unit",
        "test/exhaustive",
        "test/oscar",
        "test/gap_oracle",
        "test/threading",
        "docs",
        "benchmark",
        "scripts",
    )
        @test isdir(joinpath(PROJECT_ROOT, directory))
    end

    for document in (
        "docs/INVARIANTS.md",
        "docs/ALGORITHM.md",
        "docs/INDEPENDENT_IMPLEMENTATION.md",
        "docs/ORACLE_TESTING.md",
    )
        @test isfile(joinpath(PROJECT_ROOT, document))
    end

    @test isfile(joinpath(PROJECT_ROOT, "ext", "ThreadedLowIndexOscarExt.jl"))
    @test Base.get_extension(ThreadedLowIndex, :ThreadedLowIndexOscarExt) === nothing
end

include(joinpath(PROJECT_ROOT, "scripts", "check_layering.jl"))
include(joinpath(@__DIR__, "unit", "test_words.jl"))
include(joinpath(@__DIR__, "unit", "test_word_formatting.jl"))
include(joinpath(@__DIR__, "unit", "test_presentation_data.jl"))
include(joinpath(@__DIR__, "unit", "test_coset_tables.jl"))
include(joinpath(@__DIR__, "unit", "test_equations.jl"))
include(joinpath(@__DIR__, "unit", "test_propagation.jl"))
include(joinpath(@__DIR__, "unit", "test_validation.jl"))
include(joinpath(@__DIR__, "unit", "test_search_serial.jl"))
include(joinpath(@__DIR__, "unit", "test_canonical.jl"))
include(joinpath(@__DIR__, "unit", "test_stats.jl"))
include(joinpath(@__DIR__, "threading", "test_seed_generation.jl"))
include(joinpath(@__DIR__, "threading", "test_thread_consistency.jl"))
include(joinpath(@__DIR__, "threading", "test_thread_determinism.jl"))
include(joinpath(@__DIR__, "unit", "test_trail.jl"))
include(joinpath(@__DIR__, "unit", "test_stage16.jl"))
include(joinpath(@__DIR__, "unit", "test_stage17.jl"))
include(joinpath(@__DIR__, "unit", "test_release_hardening.jl"))
include(joinpath(@__DIR__, "unit", "test_integer_safety.jl"))
include(joinpath(@__DIR__, "unit", "test_schreier.jl"))
include(joinpath(@__DIR__, "unit", "test_pure_shortgens.jl"))
include(joinpath(@__DIR__, "exhaustive", "PermutationOracle.jl"))
include(joinpath(@__DIR__, "exhaustive", "ExplicitActionIsomorphism.jl"))
include(joinpath(@__DIR__, "exhaustive", "test_exhaustive_oracle.jl"))
include(joinpath(@__DIR__, "randomized", "RandomCases.jl"))
include(joinpath(@__DIR__, "randomized", "test_randomized_small.jl"))
