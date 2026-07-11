function stage16_key_set(result::LowIndexSearchResult)
    return Set(class.canonical_key for class in result.classes)
end

@testset "Stage 16 incremental propagation and low-risk pruning" begin
    @testset "forced queue, occurrence index, and affected rescans" begin
        presentation = PresentationData(
            2,
            [[2, 2], [2, 2, 2], [2, 2, 2, 2], [2, 2, 2, 2, 2]],
            ["a", "b"],
        )
        problem = SearchProblem(presentation, 3; required_words=[[1]])

        reference_state = SearchState(3, 2)
        reference_stats = PropagationStats()
        @test propagate!(reference_state, problem, reference_stats)

        optimized_state = SearchState(3, 2)
        optimized_stats = PropagationStats()
        plan = ThreadedLowIndex.IncrementalPropagationPlan(problem)
        workspace = ThreadedLowIndex.IncrementalPropagationWorkspace(problem)
        @test propagate_incremental!(
            optimized_state,
            problem,
            optimized_stats,
            plan,
            workspace,
        )

        @test optimized_state.table == reference_state.table
        @test optimized_state.nrows == reference_state.nrows
        @test optimized_stats.forced_assignments ==
              reference_stats.forced_assignments == 1
        @test optimized_stats.equation_scans < reference_stats.equation_scans
        @test isempty(workspace.equations)
        @test isempty(workspace.forced)
        @test !any(workspace.relator_queued)
        @test !any(workspace.required_queued)
    end

    @testset "incremental trail propagation rolls back" begin
        problem = SearchProblem(
            PresentationData(1, [], ["a"]),
            3;
            required_words=[[1]],
        )
        state = SearchState(3, 1)
        initial_table = copy(state.table)
        trail = Trail()
        marker = mark_trail(state, trail)
        stats = PropagationStats()
        @test propagate_incremental!(
            state,
            problem,
            stats,
            ThreadedLowIndex.IncrementalPropagationPlan(problem),
            ThreadedLowIndex.IncrementalPropagationWorkspace(problem),
            trail,
        )
        @test lookup(state, 1, 1) == 1
        rollback!(state, trail, marker)
        @test isempty(trail)
        @test state.table == initial_table
    end

    @testset "partial excluded rule is conservative" begin
        problem = SearchProblem(
            PresentationData(2, [], ["a", "b"]),
            3;
            excluded_words=[[1, 2]],
        )
        state = SearchState(3, 2)
        @test assign_existing!(state, 1, 1, 1) == AssignmentApplied
        @test !ThreadedLowIndex.partial_excluded_violation(
            state,
            problem.excluded_words,
        )
        @test assign_existing!(state, 1, 2, 1) == AssignmentApplied
        @test ThreadedLowIndex.partial_excluded_violation(
            state,
            problem.excluded_words,
        )
    end

    @testset "partial excluded pruning reduces nodes without changing keys" begin
        presentation = PresentationData(2, [], ["a", "b"])
        reference = low_index_table_classes(
            presentation,
            4;
            excluded_words=[[1]],
            ntasks=1,
            backend=:trail,
            incremental=false,
        )
        optimized = low_index_table_classes(
            presentation,
            4;
            excluded_words=[[1]],
            ntasks=1,
            backend=:trail,
            incremental=true,
        )
        @test stage16_key_set(optimized) == stage16_key_set(reference)
        @test optimized.stats.nodes_visited < reference.stats.nodes_visited
        @test optimized.stats.branch_attempts < reference.stats.branch_attempts
    end

    @testset "exact-index terminal pruning preserves rejection semantics" begin
        presentation = PresentationData(1, [[1]], ["a"])
        reference = low_index_table_classes(
            presentation,
            2;
            exact_index=2,
            ntasks=1,
            incremental=false,
        )
        optimized = low_index_table_classes(
            presentation,
            2;
            exact_index=2,
            ntasks=1,
            incremental=true,
        )
        @test isempty(reference.classes)
        @test stage16_key_set(optimized) == stage16_key_set(reference)
        @test optimized.stats.index_rejections == reference.stats.index_rejections == 1
    end

    @testset "canonical buffers are reusable and content-equivalent" begin
        table = Coset[2 2; 1 1]
        workspace = ThreadedLowIndex.CanonicalWorkspace()
        first = ThreadedLowIndex.canonical_conjugacy_key(table, workspace)
        old_to_new_buffer = workspace.old_to_new
        candidate_buffer = workspace.candidate
        second = ThreadedLowIndex.canonical_conjugacy_key(table, workspace)
        @test first == canonical_conjugacy_key(table) == second
        @test workspace.old_to_new === old_to_new_buffer
        @test workspace.candidate === candidate_buffer

        collector = ThreadedLowIndex.ResultCollector()
        collector_buffer = collector.canonical_workspace.candidate
        @test ThreadedLowIndex.add_table_class!(collector, table) == :inserted
        @test ThreadedLowIndex.add_table_class!(collector, table) == :duplicate
        @test collector.canonical_workspace.candidate === collector_buffer
    end

    @testset "reference/incremental, copy/trail, and task key sets agree" begin
        cases = [
            (
                PresentationData(1, [[1, 1]], ["a"]),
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
                5,
                nothing,
                Word[],
                Word[],
            ),
            (
                PresentationData(2, [], ["a", "b"]),
                4,
                4,
                [[1, 2, -1, -2]],
                [[1]],
            ),
        ]

        for (presentation, bound, exact, required, excluded) in cases
            results = LowIndexSearchResult[]
            for incremental in (false, true), backend in (:copy, :trail), ntasks in (1, 2)
                push!(
                    results,
                    low_index_table_classes(
                        presentation,
                        bound;
                        exact_index=exact,
                        required_words=required,
                        excluded_words=excluded,
                        ntasks=ntasks,
                        backend=backend,
                        incremental=incremental,
                    ),
                )
            end
            expected = stage16_key_set(first(results))
            @test all(stage16_key_set(result) == expected for result in results)
            @test all(result.status.complete for result in results)
        end
    end
end
