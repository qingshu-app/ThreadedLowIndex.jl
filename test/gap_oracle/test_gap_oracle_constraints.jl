using Test
using ThreadedLowIndex

const STAGE12_TEST_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(@__DIR__, "GapOracle.jl"))
include(joinpath(STAGE12_TEST_ROOT, "exhaustive", "PermutationOracle.jl"))

using .GapOracle

function stage12_compare_oracle_keys(
    problem,
    exact_index,
    reference,
    candidate,
    gap_version,
    candidate_label,
)
    if reference != candidate
        println(
            stderr,
            key_set_mismatch_diagnostics(
                problem,
                exact_index,
                reference,
                candidate;
                reference_label="serial Julia",
                candidate_label=candidate_label,
                gap_version=gap_version,
            ),
        )
    end
    @test reference == candidate
end

@testset "GAP constrained differential oracle" begin
    presentation = PresentationData(2, [], ["a", "b"])
    case_specs = [
        ("unconstrained", Word[], Word[]),
        ("single required", [[1]], Word[]),
        ("multiple required", [[1], [2]], Word[]),
        ("single excluded", Word[], [[1]]),
        ("multiple excluded", Word[], [[1], [2]]),
        ("required and excluded", [[1]], [[2]]),
        ("impossible excluded identity", Word[], [Int[]]),
        ("required identity", [Int[]], Word[]),
        ("required word", [[1, 2]], Word[]),
        ("required inverse", [[-2, -1]], Word[]),
        ("excluded word", Word[], [[1, 2]]),
        ("excluded inverse", Word[], [[-2, -1]]),
    ]
    keys_by_name = Dict{String,Set{CanonicalKey}}()

    for (name, required_words, excluded_words) in case_specs
        @testset "$name" begin
            problem = SearchProblem(
                presentation,
                3;
                exact_index=3,
                required_words=required_words,
                excluded_words=excluded_words,
            )
            search_result = low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                required_words=required_words,
                excluded_words=excluded_words,
            )
            @test search_result.status.complete
            classes = search_result.classes
            serial_keys = Set(result.canonical_key for result in classes)
            exhaustive_keys = bruteforce_action_keys(problem, 3; max_cases=10_000)
            gap_result = gap_oracle(problem)
            gap_keys = gap_exact_keys(gap_result, 3)

            stage12_compare_oracle_keys(
                problem,
                3,
                serial_keys,
                exhaustive_keys,
                gap_result.gap_version,
                "exhaustive Julia",
            )
            stage12_compare_oracle_keys(
                problem,
                3,
                serial_keys,
                gap_keys,
                gap_result.gap_version,
                "GAP",
            )
            @test length(classes) == length(serial_keys)

            for result in classes
                report = validate_complete_table(
                    result.table,
                    problem;
                    require_standard=true,
                )
                @test report.valid
                for word in problem.required_words
                    @test trace_complete_word(result.table, 1, word) == 1
                end
                for word in problem.excluded_words
                    @test all(
                        trace_complete_word(result.table, row, word) != row
                        for row in axes(result.table, 1)
                    )
                end
            end
            keys_by_name[name] = serial_keys
        end
    end

    @test keys_by_name["required identity"] == keys_by_name["unconstrained"]
    @test isempty(keys_by_name["impossible excluded identity"])
    @test keys_by_name["required word"] == keys_by_name["required inverse"]
    @test keys_by_name["excluded word"] == keys_by_name["excluded inverse"]

    @testset "threaded worker frontier at exact index 4" begin
        threaded_problem = SearchProblem(
            presentation,
            4;
            exact_index=4,
        )
        threaded_result = low_index_table_classes(
            presentation,
            4;
            exact_index=4,
            ntasks=4,
            backend=:trail,
        )
        copy_result = low_index_table_classes(
            presentation,
            4;
            exact_index=4,
            ntasks=4,
            backend=:copy,
        )
        @test threaded_result.status.complete
        @test threaded_result.stats.worker_tasks == 4
        @test threaded_result.stats.seed_count >= 32

        threaded_keys = Set(
            result.canonical_key for result in threaded_result.classes
        )
        copy_keys = Set(result.canonical_key for result in copy_result.classes)
        @test copy_keys == threaded_keys
        @test [
            Tuple(serialize_table_row_major(result.table))
            for result in copy_result.classes
        ] == [
            Tuple(serialize_table_row_major(result.table))
            for result in threaded_result.classes
        ]
        exhaustive_keys = bruteforce_action_keys(
            threaded_problem,
            4;
            max_cases=10_000,
        )
        gap_result = gap_oracle(threaded_problem)
        gap_keys = gap_exact_keys(gap_result, 4)
        stage12_compare_oracle_keys(
            threaded_problem,
            4,
            threaded_keys,
            exhaustive_keys,
            gap_result.gap_version,
            "exhaustive Julia",
        )
        stage12_compare_oracle_keys(
            threaded_problem,
            4,
            threaded_keys,
            gap_keys,
            gap_result.gap_version,
            "GAP",
        )
    end

    diagnostic_problem = SearchProblem(
        presentation,
        3;
        exact_index=3,
        required_words=[[1]],
        excluded_words=[[2]],
    )
    reference = Set([CanonicalKey(1, 4, Int32[1, 1, 1, 1])])
    diagnostic = key_set_mismatch_diagnostics(
        diagnostic_problem,
        3,
        reference,
        Set{CanonicalKey}();
        candidate_label="GAP",
        gap_version="test-version",
    )
    @test occursin("required=[[1]]", diagnostic)
    @test occursin("excluded=[[2]]", diagnostic)
    @test occursin("impossible=false", diagnostic)
    @test occursin("missing from GAP", diagnostic)
end
