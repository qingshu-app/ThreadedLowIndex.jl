@testset "SearchProblem and Equations" begin
    @testset "SearchProblem normalization" begin
        presentation = PresentationData(2, [[1, 2]], ["a", "b"])
        required = [Int[], [1, -1, 2], [2], [1, 1]]
        excluded = [Int[], [2, -2, 1], [1]]
        required_snapshot = deepcopy(required)
        excluded_snapshot = deepcopy(excluded)

        problem = SearchProblem(
            presentation,
            4;
            exact_index=3,
            required_words=required,
            excluded_words=excluded,
        )

        @test problem.presentation === presentation
        @test problem.max_index == 4
        @test problem.exact_index == 3
        @test problem.required_words == [[2], [1, 1]]
        @test problem.excluded_words == [[1]]
        @test problem.impossible
        @test required == required_snapshot
        @test excluded == excluded_snapshot

        required[2][1] = 2
        excluded[2][1] = 1
        @test problem.required_words == [[2], [1, 1]]
        @test problem.excluded_words == [[1]]

        possible = SearchProblem(
            presentation,
            4;
            required_words=[[1, -1]],
            excluded_words=[[2]],
        )
        @test isempty(possible.required_words)
        @test possible.excluded_words == [[2]]
        @test !possible.impossible

        @test_throws ArgumentError SearchProblem(presentation, 0)
        @test_logs (:warn, r"max_index exceeds the compact Int32") begin
            @test_throws ArgumentError SearchProblem(
                presentation,
                Int64(typemax(Int32)) + 1,
            )
        end
        @test_throws ArgumentError SearchProblem(presentation, 4; exact_index=0)
        @test_throws ArgumentError SearchProblem(presentation, 4; exact_index=5)
        @test_throws ArgumentError SearchProblem(presentation, 4; exact_index=1.5)
        @test_throws ArgumentError SearchProblem(
            presentation,
            4;
            required_words=[[3, -3]],
        )
        @test_throws ArgumentError SearchProblem(
            presentation,
            4;
            excluded_words=[[:not_a_letter]],
        )
    end

    @testset "equation statuses and gap locations" begin
        state = SearchState(3, 2)
        @test create_and_assign!(state, 1, 2, 3) == AssignmentApplied

        empty_satisfied = scan_equation(state, 1, Int[], 1)
        @test empty_satisfied.status == EquationSatisfied
        @test (empty_satisfied.row, empty_satisfied.letter, empty_satisfied.target) ==
              (0, 0, 0)

        empty_contradiction = scan_equation(state, 1, Int[], 2)
        @test empty_contradiction.status == EquationContradiction
        @test (empty_contradiction.row, empty_contradiction.letter,
               empty_contradiction.target) == (0, 0, 0)

        full_satisfied = scan_equation(state, 1, [2], 2)
        @test full_satisfied.status == EquationSatisfied
        full_contradiction = scan_equation(state, 1, [2], 1)
        @test full_contradiction.status == EquationContradiction

        at_beginning = scan_equation(state, 1, [1, 2], 2)
        @test at_beginning.status == EquationForced
        @test (at_beginning.row, at_beginning.letter, at_beginning.target) ==
              (1, 1, 1)

        in_middle = scan_equation(state, 1, [2, 1, -2], 1)
        @test in_middle.status == EquationForced
        @test (in_middle.row, in_middle.letter, in_middle.target) == (2, 1, 2)

        at_end = scan_equation(state, 1, [2, 1], 1)
        @test at_end.status == EquationForced
        @test (at_end.row, at_end.letter, at_end.target) == (2, 1, 1)

        unresolved = scan_equation(state, 1, [1, 1], 1)
        @test unresolved.status == EquationUnresolved
        @test (unresolved.row, unresolved.letter, unresolved.target) == (0, 0, 0)

        @test_throws ArgumentError scan_equation(state, 0, [1], 1)
        @test_throws ArgumentError scan_equation(state, 1, [1], 3)
        @test_throws ArgumentError scan_equation(state, 1, [3], 1)
    end

    @testset "forced assignments and conflicts" begin
        state = SearchState(3, 2)
        @test create_and_assign!(state, 1, 2, 3) == AssignmentApplied
        forced = scan_equation(state, 1, [1, 2], 2)
        @test forced.status == EquationForced
        @test assign_existing!(state, forced.row, forced.letter, forced.target) ==
              AssignmentApplied
        @test lookup(state, 1, 1) == 1
        @test lookup(state, 1, -1) == 1

        conflict_state = SearchState(3, 2)
        @test create_and_assign!(conflict_state, 1, 2, 3) == AssignmentApplied
        @test assign_existing!(conflict_state, 2, -1, 2) == AssignmentApplied
        conflicting = scan_equation(conflict_state, 1, [1], 2)
        @test conflicting.status == EquationForced
        @test assign_existing!(
            conflict_state,
            conflicting.row,
            conflicting.letter,
            conflicting.target,
        ) == AssignmentConflict
    end
end
