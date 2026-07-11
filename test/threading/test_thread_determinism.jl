function stage14_deterministic_stats(stats::LowIndexStats)
    return Tuple(
        getfield(stats, field) for field in fieldnames(LowIndexStats)
        if field !== :elapsed_seconds
    )
end

@testset "Stage 14 threaded determinism and ownership" begin
    presentation = PresentationData(2, [], ["a", "b"])
    serial = low_index_table_classes(
        presentation,
        5;
        exact_index=5,
        ntasks=1,
    )
    reference_signature = stage14_result_signature(serial)
    reference_structural_stats = stage14_structural_stats(serial.stats)

    for task_count in (2, 3, 4, 5)
        runs = [
            low_index_table_classes(
                presentation,
                5;
                exact_index=5,
                ntasks=task_count,
            ) for _ in 1:3
        ]
        @test all(
            stage14_result_signature(run) == reference_signature for run in runs
        )
        @test all(
            stage14_structural_stats(run.stats) == reference_structural_stats
            for run in runs
        )
        @test all(
            stage14_deterministic_stats(run.stats) ==
            stage14_deterministic_stats(first(runs).stats) for run in runs
        )
    end

    concurrent_tasks = [
        Threads.@spawn low_index_table_classes(
            presentation,
            5;
            exact_index=5,
            ntasks=2,
        ) for _ in 1:3
    ]
    concurrent_results = fetch.(concurrent_tasks)
    @test all(
        stage14_result_signature(result) == reference_signature
        for result in concurrent_results
    )
    @test all(
        stage14_structural_stats(result.stats) == reference_structural_stats
        for result in concurrent_results
    )

    parallel_source = read(
        joinpath(PROJECT_ROOT, "src", "ParallelSearch.jl"),
        String,
    )
    @test !occursin(r"threadid\s*\(", parallel_source)
    @test !occursin(r"\bOscar\b", parallel_source)
    @test !occursin(r"\bGAP\b", parallel_source)
    @test occursin("Threads.@spawn", parallel_source)
    @test occursin("_run_seed_chunk", parallel_source)
end
