function stage14_seed_signature(seed)
    return (
        seed.depth,
        seed.state.nrows,
        Tuple(vec(seed.state.table)),
    )
end

function stage14_serial_stats_signature(stats)
    scalar_stats = Tuple(
        getfield(stats, field) for field in fieldnames(typeof(stats))
        if field !== :propagation && field !== :termination_reason
    )
    propagation_stats = Tuple(
        getfield(stats.propagation, field)
        for field in fieldnames(typeof(stats.propagation))
    )
    return (scalar_stats, propagation_stats)
end

@testset "Stage 14 deterministic seed generation" begin
    @testset "input validation and terminal root" begin
        terminal_problem = SearchProblem(PresentationData(0, [], []), 1)
        @test_throws ArgumentError ThreadedLowIndex.generate_search_seeds(
            terminal_problem,
            0,
        )
        @test_throws ArgumentError ThreadedLowIndex.generate_search_seeds(
            terminal_problem,
            true,
        )

        generated = ThreadedLowIndex.generate_search_seeds(terminal_problem, 8)
        @test isempty(generated.seeds)
        @test generated.stats.nodes_visited == 1
        @test generated.stats.complete_candidates == 1
        @test generated.stats.accepted_tables == 1
        @test length(generated.collector.by_key) == 1
    end

    @testset "prepared, disjoint, deterministic frontier" begin
        problem = SearchProblem(
            PresentationData(2, [], ["a", "b"]),
            4;
            exact_index=4,
        )
        first = ThreadedLowIndex.generate_search_seeds(problem, 32)
        second = ThreadedLowIndex.generate_search_seeds(problem, 32)

        @test length(first.seeds) >= 32
        @test length(first.seeds) == length(second.seeds)
        @test stage14_seed_signature.(first.seeds) ==
              stage14_seed_signature.(second.seeds)
        @test stage14_serial_stats_signature(first.stats) ==
              stage14_serial_stats_signature(second.stats)
        first_prefix = [
            (
                class.canonical_key,
                Tuple(serialize_table_row_major(class.table)),
            ) for class in ThreadedLowIndex.result_classes(first.collector)
        ]
        second_prefix = [
            (
                class.canonical_key,
                Tuple(serialize_table_row_major(class.table)),
            ) for class in ThreadedLowIndex.result_classes(second.collector)
        ]
        @test first_prefix == second_prefix

        table_ids = [objectid(seed.state.table) for seed in first.seeds]
        @test length(unique(table_ids)) == length(table_ids)
        for seed in first.seeds
            @test seed.depth >= 0
            @test ThreadedLowIndex.rooted_standard_invariant(seed.state)
            @test first_undefined(seed.state) !== nothing

            probe = copy_state(seed.state)
            propagation_stats = PropagationStats()
            @test propagate!(probe, problem, propagation_stats)
            @test probe.nrows == seed.state.nrows
            @test probe.table == seed.state.table
        end

        chunks = ThreadedLowIndex._partition_search_seeds(first.seeds, 4)
        @test length(chunks) == 4
        @test sum(length, chunks) == length(first.seeds)
        chunk_seed_ids = [
            objectid(seed.state.table) for chunk in chunks for seed in chunk
        ]
        @test length(unique(chunk_seed_ids)) == length(first.seeds)

        empty_workers = [
            ThreadedLowIndex._run_seed_chunk(
                ThreadedLowIndex.SearchSeed[],
                problem,
            ) for _ in 1:2
        ]
        @test empty_workers[1].collector !== empty_workers[2].collector
        @test empty_workers[1].stats !== empty_workers[2].stats
        @test empty_workers[1].stats.propagation !==
              empty_workers[2].stats.propagation

        through_problem = SearchProblem(
            PresentationData(2, [], ["a", "b"]),
            4,
        )
        through_generation =
            ThreadedLowIndex.generate_search_seeds(through_problem, 32)
        @test length(through_generation.seeds) >= 32
        @test through_generation.stats.accepted_tables > 0
        @test !isempty(through_generation.collector.by_key)
    end
end
