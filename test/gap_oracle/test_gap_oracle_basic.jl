using Test
using ThreadedLowIndex

const STAGE9_TEST_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(@__DIR__, "GapOracle.jl"))
include(joinpath(STAGE9_TEST_ROOT, "exhaustive", "PermutationOracle.jl"))

using .GapOracle

function stage9_serial_exact_keys(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    return Set(
        result.canonical_key for result in ThreadedLowIndex.result_classes(collector)
    )
end

function stage9_compare_keys(
    presentation,
    exact_index,
    reference,
    candidate,
    gap_version,
    reference_label,
    candidate_label,
)
    if reference != candidate
        println(
            stderr,
            key_set_mismatch_diagnostics(
                presentation,
                exact_index,
                reference,
                candidate;
                reference_label=reference_label,
                candidate_label=candidate_label,
                gap_version=gap_version,
            ),
        )
    end
    @test reference == candidate
end

@testset "GAP basic differential oracle" begin
    cases = [
        (
            "C2",
            PresentationData(1, [[1, 1]], ["a"]),
            1:3,
        ),
        (
            "C3",
            PresentationData(1, [[1, 1, 1]], ["a"]),
            1:4,
        ),
        (
            "C2xC2",
            PresentationData(
                2,
                [[1, 1], [2, 2], [1, 2, -1, -2]],
                ["a", "b"],
            ),
            1:4,
        ),
        (
            "S3",
            PresentationData(
                2,
                [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
                ["a", "b"],
            ),
            1:4,
        ),
        (
            "D8 (dihedral group of order 8)",
            PresentationData(
                2,
                [[1, 1, 1, 1], [2, 2], [1, 2, 1, 2]],
                ["r", "s"],
            ),
            1:4,
        ),
        (
            "F2",
            PresentationData(2, [], ["a", "b"]),
            1:3,
        ),
        (
            "triangle (2,3,3)",
            PresentationData(
                2,
                [[1, 1], [2, 2, 2], [1, 2, 1, 2, 1, 2]],
                ["a", "b"],
            ),
            1:4,
        ),
    ]

    for (name, presentation, indices) in cases
        @testset "$name" begin
            oracle = gap_oracle(presentation, last(indices))
            @test !isempty(oracle.gap_version)

            # GAP promises conjugacy-class representatives. A one-to-one count
            # here guards against an accidental merge by the Julia key.
            for index in indices
                tables = get(oracle.tables_by_index, index, Matrix{Int32}[])
                keys = get(oracle.keys_by_index, index, Set{CanonicalKey}())
                @test length(tables) == length(keys)

                problem = SearchProblem(
                    presentation,
                    last(indices);
                    exact_index=index,
                )
                serial_keys = stage9_serial_exact_keys(problem)
                exhaustive_keys = bruteforce_action_keys(
                    problem,
                    index;
                    max_cases=10_000,
                )
                gap_keys = gap_exact_keys(oracle, index)

                stage9_compare_keys(
                    presentation,
                    index,
                    serial_keys,
                    exhaustive_keys,
                    oracle.gap_version,
                    "serial Julia",
                    "exhaustive Julia",
                )
                stage9_compare_keys(
                    presentation,
                    index,
                    serial_keys,
                    gap_keys,
                    oracle.gap_version,
                    "serial Julia",
                    "GAP",
                )
            end
        end
    end

    @testset "mismatch diagnostics and directory boundary" begin
        presentation = PresentationData(1, [[1, 1]], ["a"])
        reference = Set([CanonicalKey(1, 2, Int32[1, 1])])
        candidate = Set([CanonicalKey(1, 2, Int32[1, 2])])
        diagnostic = key_set_mismatch_diagnostics(
            presentation,
            1,
            reference,
            candidate;
            reference_label="serial Julia",
            candidate_label="GAP",
            gap_version="test-version",
        )
        @test occursin("presentation:", diagnostic)
        @test occursin("exact_index: 1", diagnostic)
        @test occursin("required=[], excluded=[]", diagnostic)
        @test occursin("GAP version: test-version", diagnostic)
        @test occursin("missing from GAP", diagnostic)
        @test occursin("extra in GAP", diagnostic)

        project_root = normpath(joinpath(@__DIR__, "..", ".."))
        for directory in ("src", "ext", "test/unit", "test/exhaustive", "test/oscar")
            for (root, _, files) in walkdir(joinpath(project_root, directory))
                for file in files
                    endswith(file, ".jl") || continue
                    contents = read(joinpath(root, file), String)
                    @test !occursin("LowIndexSubgroupsFpGroup", contents)
                end
            end
        end
    end
end
