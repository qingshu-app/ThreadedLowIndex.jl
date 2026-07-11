@testset "Complete-table validation" begin
    c2_presentation = PresentationData(1, [[1, 1]], ["a"])
    c2_problem = SearchProblem(
        c2_presentation,
        2;
        exact_index=2,
        required_words=[[1, 1]],
        excluded_words=[[1]],
    )
    c2_table = Int32[
        2 2
        1 1
    ]

    @testset "complete word tracing" begin
        @test trace_complete_word(c2_table, 1, Int[]) == 1
        @test trace_complete_word(c2_table, 1, [1]) == 2
        @test trace_complete_word(c2_table, 1, [-1]) == 2
        @test trace_complete_word(c2_table, 1, [1, 1]) == 1
        @test trace_complete_word(c2_table, 2, [1]) == 1

        @test_throws ArgumentError trace_complete_word(c2_table, 0, [1])
        @test_throws ArgumentError trace_complete_word(c2_table, 1, [2])
        @test_throws DimensionMismatch trace_complete_word(ones(Int32, 1, 1), 1, Int[])
        @test_throws ArgumentError trace_complete_word(Int32[0 1], 1, [1])
        @test_throws ArgumentError trace_complete_word(Int32[2 1], 1, [1])
    end

    @testset "hand-built legal tables" begin
        report = validate_complete_table(c2_table, c2_problem)
        @test report.valid
        @test report.reason == :valid
        @test (report.row, report.column, report.word_index) == (0, 0, 0)

        trivial_problem = SearchProblem(PresentationData(0, [], []), 1; exact_index=1)
        rank_zero_table = zeros(Int32, 1, 0)
        @test validate_complete_table(rank_zero_table, trivial_problem).valid

        free_cyclic_problem = SearchProblem(
            PresentationData(1, [], ["a"]),
            3;
            exact_index=3,
        )
        standard_three_cycle = Int32[
            2 3
            3 1
            1 2
        ]
        @test validate_complete_table(
            standard_three_cycle,
            free_cyclic_problem;
            require_standard=true,
        ).valid
    end

    @testset "structural failures have stable reasons" begin
        report = validate_complete_table(ones(Int32, 2, 1), c2_problem)
        @test !report.valid
        @test report.reason == :dimension_mismatch

        zero_entry = copy(c2_table)
        zero_entry[1, 1] = 0
        report = validate_complete_table(zero_entry, c2_problem)
        @test report.reason == :zero_entry
        @test (report.row, report.column) == (1, 1)

        out_of_range = copy(c2_table)
        out_of_range[1, 1] = 3
        report = validate_complete_table(out_of_range, c2_problem)
        @test report.reason == :entry_out_of_range
        @test (report.row, report.column) == (1, 1)

        non_permutation = Int32[
            1 1
            1 1
        ]
        report = validate_complete_table(non_permutation, c2_problem)
        @test report.reason == :non_permutation
        @test report.column == 1

        inverse_mismatch = Int32[
            2 1
            1 2
        ]
        report = validate_complete_table(inverse_mismatch, c2_problem)
        @test report.reason == :inverse_mismatch
        @test report.row == 1
        @test report.column == 1
    end

    @testset "mathematical and constraint failures" begin
        three_cycle = Int32[
            2 3
            3 1
            1 2
        ]
        relator_problem = SearchProblem(c2_presentation, 3)
        report = validate_complete_table(three_cycle, relator_problem)
        @test report.reason == :relator_failure
        @test report.row == 1
        @test report.word_index == 1

        disconnected = Int32[
            2 2
            1 1
            3 3
        ]
        disconnected_problem = SearchProblem(c2_presentation, 3)
        report = validate_complete_table(disconnected, disconnected_problem)
        @test report.reason == :disconnected
        @test report.row == 3

        free_presentation = PresentationData(1, [], ["a"])
        required_problem = SearchProblem(
            free_presentation,
            2;
            exact_index=2,
            required_words=[[1]],
        )
        report = validate_complete_table(c2_table, required_problem)
        @test report.reason == :required_failure
        @test report.word_index == 1

        excluded_problem = SearchProblem(
            free_presentation,
            1;
            exact_index=1,
            excluded_words=[[1]],
        )
        report = validate_complete_table(Int32[1 1], excluded_problem)
        @test report.reason == :excluded_fixed_point
        @test report.row == 1
        @test report.word_index == 1

        impossible_problem = SearchProblem(
            free_presentation,
            1;
            excluded_words=[Int[]],
        )
        report = validate_complete_table(Int32[1 1], impossible_problem)
        @test report.reason == :impossible_problem
    end

    @testset "index and standard-numbering failures" begin
        wrong_exact_problem = SearchProblem(c2_presentation, 2; exact_index=1)
        report = validate_complete_table(c2_table, wrong_exact_problem)
        @test report.reason == :exact_index_mismatch

        too_small_problem = SearchProblem(c2_presentation, 1)
        report = validate_complete_table(c2_table, too_small_problem)
        @test report.reason == :max_index_exceeded

        free_cyclic_problem = SearchProblem(
            PresentationData(1, [], ["a"]),
            3;
            exact_index=3,
        )
        nonstandard_three_cycle = Int32[
            3 2
            1 3
            2 1
        ]
        @test validate_complete_table(nonstandard_three_cycle, free_cyclic_problem).valid
        report = validate_complete_table(
            nonstandard_three_cycle,
            free_cyclic_problem;
            require_standard=true,
        )
        @test report.reason == :nonstandard_numbering
        @test (report.row, report.column) == (1, 1)
    end
end
