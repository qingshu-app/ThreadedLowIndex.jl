@testset "Integer and allocation safety" begin
    presentation = PresentationData(1, [[1, 1]], ["a"])

    @testset "max_index normalization and compact range" begin
        for value in (Int8(2), Int32(2), Int64(2), big(2))
            problem = SearchProblem(presentation, value)
            @test problem.max_index == 2
            @test problem.max_index isa Int
        end

        @test_throws ArgumentError SearchProblem(presentation, true)
        @test_throws ArgumentError SearchProblem(
            presentation,
            2;
            exact_index=true,
        )

        unsupported = Int64(typemax(Int32)) + 1
        @test_logs (:warn, r"max_index exceeds the compact Int32") begin
            @test_throws ArgumentError SearchProblem(presentation, unsupported)
        end
        @test_logs (:warn, r"max_index exceeds the compact Int32") begin
            @test_throws ArgumentError SearchState(unsupported, 1)
        end
        @test_logs (:warn, r"max_index exceeds the compact Int32") begin
            @test_throws ArgumentError SearchProblem(
                presentation,
                big(typemax(Int32)) + 1,
            )
        end

        large_state = @test_logs (:warn, r"large low-index search requested") begin
            SearchState(1_000_000, 1)
        end
        @test size(large_state.table) == (1_000_000, 2)
        @test eltype(large_state.table) === Int32

        @test_throws ArgumentError SearchState(1, typemax(Int))
        @test_throws ArgumentError SearchState(true, 1)
        if Sys.WORD_SIZE == 64
            @test_throws ArgumentError SearchState(
                typemax(Int32),
                typemax(Int32) ÷ 2,
            )
        end
    end

    @testset "limit and worker count normalization" begin
        for value in (Int8(3), Int32(3), Int64(3), big(3))
            limits = SearchLimits(max_nodes=value, max_classes=value)
            @test limits.max_nodes == 3
            @test limits.max_classes == 3
        end
        positional = SearchLimits(Int32(4), Int16(5), Float32(0.25))
        @test positional.max_nodes == 4
        @test positional.max_classes == 5
        @test positional.max_time == 0.25

        @test_throws ArgumentError SearchLimits(max_nodes=true)
        @test_throws ArgumentError SearchLimits(max_classes=1.5)
        @test_throws ArgumentError SearchLimits(max_nodes=big(typemax(Int)) + 1)
        @test_throws ArgumentError ThreadedLowIndex.SerialSearchControl(
            SearchLimits(max_time=1.0e300),
        )

        accepted_tasks = @test_logs (:warn, r"large ntasks request accepted") begin
            ThreadedLowIndex._normalize_search_task_count(4097)
        end
        @test accepted_tasks == 4097
        @test ThreadedLowIndex._normalize_search_task_count(Int64(4)) == 4
        @test_throws ArgumentError ThreadedLowIndex._normalize_search_task_count(
            big(typemax(Int)) + 1,
        )
    end

    @testset "checked capacity helpers" begin
        @test_throws ArgumentError inverse_letter(true)
        @test_throws ArgumentError col(true)
        @test_throws ArgumentError invcol(true)
        @test ThreadedLowIndex._checked_int_add(2, 3, "test") == 5
        @test ThreadedLowIndex._checked_int_mul(2, 3, "test") == 6
        @test_throws ArgumentError ThreadedLowIndex._checked_int_add(
            typemax(Int),
            1,
            "test sum",
        )
        @test_throws ArgumentError ThreadedLowIndex._checked_int_mul(
            typemax(Int),
            2,
            "test product",
        )
        @test ThreadedLowIndex._bounded_sizehint(typemax(Int)) == 1_000_000
    end

    @testset "checkpoint dimension and integer guards" begin
        oversized_rows = IOBuffer()
        ThreadedLowIndex._write_u64(
            oversized_rows,
            Int64(typemax(Int32)) + 1,
        )
        ThreadedLowIndex._write_u64(oversized_rows, 2)
        seekstart(oversized_rows)
        @test_throws ArgumentError ThreadedLowIndex._read_table(oversized_rows)

        truncated_table = IOBuffer()
        ThreadedLowIndex._write_u64(truncated_table, 2)
        ThreadedLowIndex._write_u64(truncated_table, 2)
        seekstart(truncated_table)
        @test_throws ArgumentError ThreadedLowIndex._read_table(truncated_table)

        @test_throws ArgumentError ThreadedLowIndex._write_u64(
            IOBuffer(),
            big(typemax(UInt64)) + 1,
        )
        @test_throws ArgumentError ThreadedLowIndex._write_i64(
            IOBuffer(),
            big(typemax(Int64)) + 1,
        )

        checkpoint = create_search_checkpoint(presentation, 2; seed_target=2)
        io = IOBuffer()
        write_search_checkpoint(io, checkpoint)
        seekstart(io)
        restored = read_search_checkpoint(io)
        @test checkpoint_result(restored).status.complete
    end
end
