function stage15_result_signature(result::LowIndexSearchResult)
    return [
        (
            class.canonical_key,
            Tuple(serialize_table_row_major(class.table)),
        ) for class in result.classes
    ]
end

function stage15_stats_signature(stats::LowIndexStats)
    return Tuple(
        getfield(stats, field) for field in fieldnames(LowIndexStats)
        if field !== :elapsed_seconds
    )
end

function stage15_allocated_search(presentation, degree, backend)
    return @allocated low_index_table_classes(
        presentation,
        degree;
        exact_index=degree,
        ntasks=1,
        backend=backend,
        verify_results=false,
    )
end

@testset "Stage 15 trail rollback backend" begin
    @testset "records, nested markers, and inactive-row cleanup" begin
        @test fieldtypes(UndoRecord) == (Int32, Int32, Int32)
        @test fieldtypes(TrailMarker) == (Int, Int)

        state = SearchState(4, 2)
        initial_table = copy(state.table)
        trail = Trail()
        root = mark_trail(state, trail)
        @test root == TrailMarker(0, 1)
        @test isempty(trail)

        @test assign_existing!(state, trail, 1, 1, 1) == AssignmentApplied
        @test length(trail) == 2
        @test assign_existing!(state, trail, 1, 1, 1) == AssignmentUnchanged
        @test length(trail) == 2

        nested = mark_trail(state, trail)
        @test create_and_assign!(state, trail, 1, 2, 4) == AssignmentApplied
        @test state.nrows == 2
        @test length(trail) == 4
        before_conflict = length(trail)
        @test assign_existing!(state, trail, 1, 1, 2) == AssignmentConflict
        @test length(trail) == before_conflict
        @test assign_existing!(state, trail, 2, 1, 2) == AssignmentApplied
        @test length(trail) == 6

        rollback!(state, trail, nested)
        @test state.nrows == 1
        @test length(trail) == 2
        @test lookup(state, 1, 1) == 1
        @test lookup(state, 1, -1) == 1
        @test all(iszero, @view state.table[2:4, :])

        rollback!(state, trail, root)
        @test state.nrows == 1
        @test isempty(trail)
        @test state.table == initial_table

        @test_throws ArgumentError rollback!(
            state,
            trail,
            TrailMarker(-1, 1),
        )
        @test_throws ArgumentError rollback!(
            state,
            trail,
            TrailMarker(1, 1),
        )
        @test_throws ArgumentError rollback!(
            state,
            trail,
            TrailMarker(0, 2),
        )

        dirty = SearchState(3, 1)
        dirty.table[2, 1] = 1
        @test_throws ErrorException create_and_assign!(
            dirty,
            Trail(),
            1,
            1,
            3,
        )
        @test_throws ErrorException create_and_assign!(dirty, 1, 1, 3)
    end

    @testset "propagation writes roll back" begin
        presentation = PresentationData(1, [], ["a"])
        problem = SearchProblem(
            presentation,
            3;
            required_words=[[1]],
        )
        state = SearchState(3, 1)
        initial_table = copy(state.table)
        trail = Trail()
        marker = mark_trail(state, trail)
        propagation_stats = PropagationStats()

        @test propagate!(state, problem, propagation_stats, trail)
        @test lookup(state, 1, 1) == 1
        @test lookup(state, 1, -1) == 1
        @test length(trail) == 2
        rollback!(state, trail, marker)
        @test isempty(trail)
        @test state.nrows == 1
        @test state.table == initial_table
    end

    @testset "low-level trail search restores its state" begin
        presentation = PresentationData(1, [], ["a"])
        problem = SearchProblem(presentation, 4)
        trail_state = SearchState(4, 1)
        initial_table = copy(trail_state.table)
        trail_collector = ThreadedLowIndex.ResultCollector()
        trail_stats = ThreadedLowIndex.SerialSearchStats()
        trail = Trail()
        returned = ThreadedLowIndex.search_trail!(
            trail_collector,
            trail_state,
            problem,
            trail_stats,
            trail,
        )
        @test returned === trail_collector
        @test isempty(trail)
        @test trail_state.nrows == 1
        @test trail_state.table == initial_table

        copy_collector = ThreadedLowIndex.ResultCollector()
        copy_stats = ThreadedLowIndex.SerialSearchStats()
        ThreadedLowIndex.search_serial!(
            copy_collector,
            SearchState(4, 1),
            problem,
            copy_stats,
        )
        copy_classes = ThreadedLowIndex.result_classes(copy_collector)
        trail_classes = ThreadedLowIndex.result_classes(trail_collector)
        @test [
            (class.canonical_key, Tuple(serialize_table_row_major(class.table)))
            for class in copy_classes
        ] == [
            (class.canonical_key, Tuple(serialize_table_row_major(class.table)))
            for class in trail_classes
        ]
        @test copy_stats.nodes_visited == trail_stats.nodes_visited
        @test copy_stats.branch_attempts == trail_stats.branch_attempts

        nonempty_trail = Trail([UndoRecord(Int32(1), Int32(1), Int32(0))])
        @test_throws ArgumentError ThreadedLowIndex.search_trail!(
            ThreadedLowIndex.ResultCollector(),
            SearchState(4, 1),
            problem,
            ThreadedLowIndex.SerialSearchStats(),
            nonempty_trail,
        )
    end

    @testset "copy/trail serial and threaded equality" begin
        cases = [
            (
                PresentationData(1, [], ["a"]),
                4,
                nothing,
                Word[],
                Word[],
            ),
            (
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
                PresentationData(2, [], ["a", "b"]),
                4,
                4,
                [[1]],
                [[2]],
            ),
        ]

        for (
            presentation,
            maximum_index,
            exact_index,
            required_words,
            excluded_words,
        ) in cases
            for task_count in (1, 4)
                copy_result = low_index_table_classes(
                    presentation,
                    maximum_index;
                    exact_index=exact_index,
                    required_words=required_words,
                    excluded_words=excluded_words,
                    ntasks=task_count,
                    backend=:copy,
                )
                trail_result = low_index_table_classes(
                    presentation,
                    maximum_index;
                    exact_index=exact_index,
                    required_words=required_words,
                    excluded_words=excluded_words,
                    ntasks=task_count,
                    backend=:trail,
                )
                @test trail_result.status == copy_result.status
                @test stage15_result_signature(trail_result) ==
                      stage15_result_signature(copy_result)
                @test stage15_stats_signature(trail_result.stats) ==
                      stage15_stats_signature(copy_result.stats)
            end
        end

        limited_presentation = PresentationData(1, [], ["a"])
        copy_limited = low_index_table_classes(
            limited_presentation,
            4;
            ntasks=1,
            backend=:copy,
            limits=SearchLimits(max_nodes=2),
        )
        trail_limited = low_index_table_classes(
            limited_presentation,
            4;
            ntasks=1,
            backend=:trail,
            limits=SearchLimits(max_nodes=2),
        )
        @test !trail_limited.status.complete
        @test stage15_result_signature(trail_limited) ==
              stage15_result_signature(copy_limited)
        @test stage15_stats_signature(trail_limited.stats) ==
              stage15_stats_signature(copy_limited.stats)

        @test_throws ArgumentError low_index_table_classes(
            limited_presentation,
            4;
            backend=:unknown,
        )
        @test_throws ArgumentError low_index_table_classes(
            limited_presentation,
            4;
            backend="trail",
        )

        worker_problem = SearchProblem(
            PresentationData(2, [], ["a", "b"]),
            4;
            exact_index=4,
        )
        generated =
            ThreadedLowIndex.generate_search_seeds(worker_problem, 32)
        chunks = ThreadedLowIndex._partition_search_seeds(generated.seeds, 4)
        worker_chunk = first(chunks)
        seed_snapshots = [copy(seed.state.table) for seed in worker_chunk]
        first_worker = ThreadedLowIndex._run_seed_chunk(
            worker_chunk,
            worker_problem,
            :trail,
        )
        second_worker = ThreadedLowIndex._run_seed_chunk(
            worker_chunk,
            worker_problem,
            :trail,
        )
        @test all(
            seed.state.table == snapshot
            for (seed, snapshot) in zip(worker_chunk, seed_snapshots)
        )
        @test first_worker.collector !== second_worker.collector
        @test [
            (class.canonical_key, Tuple(serialize_table_row_major(class.table)))
            for class in ThreadedLowIndex.result_classes(first_worker.collector)
        ] == [
            (class.canonical_key, Tuple(serialize_table_row_major(class.table)))
            for class in ThreadedLowIndex.result_classes(second_worker.collector)
        ]
        @test first_worker.stats.nodes_visited ==
              second_worker.stats.nodes_visited
    end

    @testset "trail reduces allocations" begin
        presentation = PresentationData(2, [], ["a", "b"])
        low_index_table_classes(
            presentation,
            5;
            exact_index=5,
            ntasks=1,
            backend=:copy,
            verify_results=false,
        )
        low_index_table_classes(
            presentation,
            5;
            exact_index=5,
            ntasks=1,
            backend=:trail,
            verify_results=false,
        )
        GC.gc()
        copy_allocations = stage15_allocated_search(presentation, 5, :copy)
        GC.gc()
        trail_allocations = stage15_allocated_search(presentation, 5, :trail)
        @test trail_allocations < copy_allocations
    end
end
