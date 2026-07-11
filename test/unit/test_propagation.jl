@testset "Propagation" begin
    @testset "required equations reach a fixpoint" begin
        presentation = PresentationData(1, [], ["a"])
        problem = SearchProblem(
            presentation,
            3;
            required_words=[[1, 1], [1]],
        )
        state = SearchState(3, 1)
        stats = PropagationStats()

        @test propagate!(state, problem, stats)
        @test lookup(state, 1, 1) == 1
        @test lookup(state, 1, -1) == 1
        @test state.nrows == 1
        @test stats.passes == 2
        @test stats.equation_scans == 4
        @test stats.forced_assignments == 1
        @test stats.assignment_conflicts == 0
        @test stats.contradictions == 0
    end

    @testset "relators propagate at every active row without creating rows" begin
        presentation = PresentationData(2, [[1]], ["a", "b"])
        problem = SearchProblem(presentation, 3)
        state = SearchState(3, 2)
        @test create_and_assign!(state, 1, 2, 3) == AssignmentApplied
        initial_nrows = state.nrows
        stats = PropagationStats()

        @test propagate!(state, problem, stats)
        @test state.nrows == initial_nrows == 2
        @test lookup(state, 1, 1) == 1
        @test lookup(state, 2, 1) == 2
        @test stats.forced_assignments == 2
        @test stats.passes == 2
    end

    @testset "contradictions and forced conflicts" begin
        relator_problem = SearchProblem(
            PresentationData(1, [[1]], ["a"]),
            2,
        )
        contradiction_state = SearchState(2, 1)
        @test create_and_assign!(contradiction_state, 1, 1, 2) == AssignmentApplied
        stats = PropagationStats()
        initial_nrows = contradiction_state.nrows
        @test !propagate!(contradiction_state, relator_problem, stats)
        @test contradiction_state.nrows == initial_nrows
        @test stats.contradictions == 1

        conflict_problem = SearchProblem(
            PresentationData(2, [[1, 2]], ["a", "b"]),
            2,
        )
        conflict_state = SearchState(2, 2)
        @test create_and_assign!(conflict_state, 1, 2, 2) == AssignmentApplied
        @test assign_existing!(conflict_state, 2, 2, 1) == AssignmentApplied
        @test assign_existing!(conflict_state, 2, -1, 2) == AssignmentApplied
        stats = PropagationStats()
        initial_nrows = conflict_state.nrows
        @test !propagate!(conflict_state, conflict_problem, stats)
        @test conflict_state.nrows == initial_nrows
        @test stats.assignment_conflicts == 1
        @test stats.contradictions == 1
    end

    @testset "impossible and empty problems" begin
        presentation = PresentationData(1, [], ["a"])
        impossible_problem = SearchProblem(
            presentation,
            2;
            excluded_words=[Int[]],
        )
        state = SearchState(2, 1)
        snapshot = copy(state.table)
        stats = PropagationStats()
        @test !propagate!(state, impossible_problem, stats)
        @test state.table == snapshot
        @test state.nrows == 1
        @test stats.contradictions == 1
        @test stats.equation_scans == 0

        empty_problem = SearchProblem(presentation, 2; excluded_words=[[1]])
        stats = PropagationStats()
        @test propagate!(state, empty_problem, stats)
        @test stats.passes == 1
        @test stats.equation_scans == 0
        @test all(iszero, state.table)

        wrong_rank_state = SearchState(2, 2)
        @test_throws DimensionMismatch propagate!(
            wrong_rank_state,
            empty_problem,
            PropagationStats(),
        )
    end
end
