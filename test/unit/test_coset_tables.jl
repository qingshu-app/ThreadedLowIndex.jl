@testset "CosetTables" begin
    @test Coset === Int32

    @testset "column mappings" begin
        @test col(1) == 1
        @test col(-1) == 2
        @test col(2) == 3
        @test col(-2) == 4
        @test invcol(1) == 2
        @test invcol(2) == 1
        @test invcol(3) == 4
        @test invcol(4) == 3
        @test letter_from_col(1) == 1
        @test letter_from_col(2) == -1
        @test letter_from_col(3) == 2
        @test letter_from_col(4) == -2

        for letter in (-4, -3, -2, -1, 1, 2, 3, 4)
            @test letter_from_col(col(letter)) == letter
            @test invcol(col(letter)) == col(-letter)
        end

        @test_throws ArgumentError col(0)
        @test_throws ArgumentError invcol(0)
        @test_throws ArgumentError invcol(-1)
        @test_throws ArgumentError letter_from_col(0)
        @test_throws ArgumentError letter_from_col(-1)
        @test_throws ArgumentError col(typemax(Int) ÷ 2 + 1)
        @test_throws ArgumentError invcol(typemax(Int))
        @test_throws ArgumentError letter_from_col(typemax(Int))
    end

    @testset "state construction and lookup" begin
        state = SearchState(4, 2)
        @test state.nrows == 1
        @test size(state.table) == (4, 4)
        @test eltype(state.table) === Int32
        @test all(iszero, state.table)
        @test lookup(state, 1, 1) === Int32(0)
        @test lookup(state, 1, -2) === Int32(0)

        @test_throws ArgumentError SearchState(0, 2)
        @test_throws ArgumentError SearchState(2, -1)
        @test_logs (:warn, r"max_index exceeds the compact Int32") begin
            @test_throws ArgumentError SearchState(
                Int64(typemax(Int32)) + 1,
                1,
            )
        end
        @test_throws ArgumentError lookup(state, 0, 1)
        @test_throws ArgumentError lookup(state, 2, 1)
        @test_throws ArgumentError lookup(state, 1, 0)
        @test_throws ArgumentError lookup(state, 1, 3)

        rank_zero = SearchState(3, 0)
        @test size(rank_zero.table) == (3, 0)
        @test size(active_table_view(rank_zero)) == (1, 0)
        @test size(active_table_copy(rank_zero)) == (1, 0)
        @test first_undefined(rank_zero) === nothing
        @test_throws ArgumentError lookup(rank_zero, 1, 1)
    end

    @testset "existing-row assignments" begin
        self_loop = SearchState(2, 1)
        @test assign_existing!(self_loop, 1, 1, 1) == AssignmentApplied
        @test lookup(self_loop, 1, 1) == 1
        @test lookup(self_loop, 1, -1) == 1
        @test assign_existing!(self_loop, 1, 1, 1) == AssignmentUnchanged
        @test self_loop.nrows == 1

        reverse_direction = SearchState(3, 2)
        @test create_and_assign!(reverse_direction, 1, 2, 3) == AssignmentApplied
        @test assign_existing!(reverse_direction, 2, -1, 1) == AssignmentApplied
        @test lookup(reverse_direction, 2, -1) == 1
        @test lookup(reverse_direction, 1, 1) == 2

        forward_only = SearchState(3, 1)
        @test create_and_assign!(forward_only, 1, 1, 3) == AssignmentApplied
        forward_only.table[1, col(1)] = 0
        @test assign_existing!(forward_only, 2, -1, 1) == AssignmentApplied
        @test lookup(forward_only, 1, 1) == 2
        @test lookup(forward_only, 2, -1) == 1

        forward_conflict = SearchState(3, 2)
        @test create_and_assign!(forward_conflict, 1, 2, 3) == AssignmentApplied
        @test assign_existing!(forward_conflict, 1, 1, 2) == AssignmentApplied
        before_conflict = copy(forward_conflict.table)
        @test assign_existing!(forward_conflict, 1, 1, 1) == AssignmentConflict
        @test forward_conflict.table == before_conflict

        reverse_conflict = SearchState(3, 2)
        @test create_and_assign!(reverse_conflict, 1, 2, 3) == AssignmentApplied
        @test assign_existing!(reverse_conflict, 2, -1, 2) == AssignmentApplied
        before_conflict = copy(reverse_conflict.table)
        @test assign_existing!(reverse_conflict, 1, 1, 2) == AssignmentConflict
        @test reverse_conflict.table == before_conflict

        @test_throws ArgumentError assign_existing!(self_loop, 2, 1, 1)
        @test_throws ArgumentError assign_existing!(self_loop, 1, 1, 2)
    end

    @testset "new-row assignments" begin
        state = SearchState(3, 2)
        @test create_and_assign!(state, 1, 2, 3) == AssignmentApplied
        @test state.nrows == 2
        @test lookup(state, 1, 2) == 2
        @test lookup(state, 2, -2) == 1
        @test all(iszero, @view state.table[3, :])

        snapshot = copy(state.table)
        @test create_and_assign!(state, 1, 2, 3) == AssignmentConflict
        @test state.nrows == 2
        @test state.table == snapshot

        limited = SearchState(2, 2)
        @test create_and_assign!(limited, 1, 1, 2) == AssignmentApplied
        snapshot = copy(limited.table)
        @test create_and_assign!(limited, 1, 2, 2) == AssignmentIndexLimit
        @test limited.nrows == 2
        @test limited.table == snapshot

        @test_throws ArgumentError create_and_assign!(state, 0, 1, 3)
        @test_throws ArgumentError create_and_assign!(state, 1, 3, 3)
        @test_throws DimensionMismatch create_and_assign!(state, 1, 1, 4)
    end

    @testset "copying, active tables, and branch order" begin
        state = SearchState(3, 2)
        @test first_undefined(state) == (1, 1)
        @test create_and_assign!(state, 1, 1, 3) == AssignmentApplied
        @test first_undefined(state) == (1, 2)

        active_view = active_table_view(state)
        active_copy = active_table_copy(state)
        @test size(active_view) == (2, 4)
        @test size(active_copy) == (2, 4)
        active_view[1, 2] = 1
        @test state.table[1, 2] == 1
        active_copy[1, 3] = 2
        @test state.table[1, 3] == 0

        child = copy_state(state)
        @test child !== state
        @test child.table !== state.table
        @test child.table == state.table
        @test child.nrows == state.nrows
        child.table[1, 3] = 2
        @test state.table[1, 3] == 0

        complete_active_row = SearchState(3, 1)
        @test assign_existing!(complete_active_row, 1, 1, 1) == AssignmentApplied
        @test first_undefined(complete_active_row) === nothing
        @test all(iszero, @view complete_active_row.table[2:3, :])
    end
end
