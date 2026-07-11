function stage14_result_signature(result::LowIndexSearchResult)
    return [
        (
            class.canonical_key,
            Tuple(serialize_table_row_major(class.table)),
        ) for class in result.classes
    ]
end

const STAGE14_EXECUTION_STATS = Set((
    :seed_count,
    :worker_tasks,
    :elapsed_seconds,
))

function stage14_structural_stats(stats::LowIndexStats)
    return Tuple(
        getfield(stats, field) for field in fieldnames(LowIndexStats)
        if !(field in STAGE14_EXECUTION_STATS)
    )
end

@testset "Stage 14 serial/parallel consistency" begin
    ThreadedLowIndex._with_search_invariant_audits() do
    cases = [
        (
            "F2 through index 4 with prefix results",
            PresentationData(2, [], ["a", "b"]),
            4,
            nothing,
            Word[],
            Word[],
        ),
        (
            "F2 exact index 4",
            PresentationData(2, [], ["a", "b"]),
            4,
            4,
            Word[],
            Word[],
        ),
        (
            "C2xC2 through index 4",
            PresentationData(
                2,
                [[1, 1], [2, 2], [1, 2, -1, -2]],
                ["a", "b"],
            ),
            4,
            nothing,
            Word[],
            Word[],
        ),
        (
            "S3 through index 6",
            PresentationData(
                2,
                [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
                ["a", "b"],
            ),
            6,
            nothing,
            Word[],
            Word[],
        ),
        (
            "constrained F2 exact index 4",
            PresentationData(2, [], ["a", "b"]),
            4,
            4,
            [[1]],
            [[2]],
        ),
    ]

    for (
        name,
        presentation,
        maximum_index,
        exact_index,
        required_words,
        excluded_words,
    ) in cases
        @testset "$name" begin
            serial = low_index_table_classes(
                presentation,
                maximum_index;
                exact_index=exact_index,
                required_words=required_words,
                excluded_words=excluded_words,
                ntasks=1,
            )
            serial_signature = stage14_result_signature(serial)
            serial_stats = stage14_structural_stats(serial.stats)
            @test serial.status.complete

            for task_count in (2, 3, 4)
                parallel = low_index_table_classes(
                    presentation,
                    maximum_index;
                    exact_index=exact_index,
                    required_words=required_words,
                    excluded_words=excluded_words,
                    ntasks=task_count,
                )
                @test parallel.status == serial.status
                @test stage14_result_signature(parallel) == serial_signature
                @test stage14_structural_stats(parallel.stats) == serial_stats
                @test parallel.stats.worker_tasks == task_count
                @test parallel.stats.seed_count >= 0
                if name == "F2 exact index 4"
                    @test parallel.stats.seed_count >= 32
                end
            end

            default_result = low_index_table_classes(
                presentation,
                maximum_index;
                exact_index=exact_index,
                required_words=required_words,
                excluded_words=excluded_words,
            )
            @test stage14_result_signature(default_result) == serial_signature
            @test default_result.stats.worker_tasks ==
                  Threads.nthreads(:default)
        end
    end

    presentation = PresentationData(1, [], ["a"])
    @test_throws ArgumentError low_index_table_classes(
        presentation,
        4;
        ntasks=2,
        limits=SearchLimits(max_nodes=1),
    )
    @test_throws ArgumentError low_index_table_classes(
        presentation,
        4;
        ntasks=2,
        limits=SearchLimits(max_classes=1),
    )
    @test_throws ArgumentError low_index_table_classes(
        presentation,
        4;
        ntasks=0,
    )
    @test_throws ArgumentError low_index_table_classes(
        presentation,
        4;
        ntasks=true,
    )
    end
end
