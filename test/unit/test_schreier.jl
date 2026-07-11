@testset "Schreier generators and permutation output" begin
    @testset "deterministic coset tree and representatives" begin
        c3_table = Int32[
            2 3
            3 1
            1 2
        ]
        tree = coset_tree(c3_table)
        @test tree.parent == Int32[0, 1, 1]
        @test tree.parent_letter == [0, 1, -1]
        repeated_tree = coset_tree(c3_table)
        @test repeated_tree.parent == tree.parent
        @test repeated_tree.parent_letter == tree.parent_letter

        representatives = coset_representatives(c3_table)
        @test representatives == [Int[], [1], [-1]]
        for row in axes(c3_table, 1)
            @test trace_complete_word(c3_table, 1, representatives[row]) == row
        end

        nontransitive = Int32[
            1 1
            2 2
        ]
        @test_throws ArgumentError coset_tree(nontransitive)
        @test_throws ArgumentError coset_tree(Int32[0 0])
    end

    @testset "Schreier words" begin
        c3_table = Int32[
            2 3
            3 1
            1 2
        ]
        c3_class = LowIndexTableClass(
            c3_table,
            canonical_conjugacy_key(c3_table),
        )

        # The two tree-edge words reduce to empty and are omitted.
        generators = schreier_generators(c3_class)
        @test generators == [[1, 1, 1]]
        @test all(word -> !isempty(word), generators)
        @test length(generators) == length(Set(Tuple(word) for word in generators))
        @test all(
            !lexless(generators[index + 1], generators[index])
            for index in 1:(length(generators) - 1)
        )
        @test all(
            trace_complete_word(c3_table, 1, word) == 1
            for word in generators
        )
        @test schreier_generators(c3_class) == generators

        trivial_table = Matrix{Int32}(undef, 1, 0)
        trivial_class = LowIndexTableClass(
            trivial_table,
            canonical_conjugacy_key(trivial_table),
        )
        @test coset_representatives(trivial_class) == [Int[]]
        @test isempty(schreier_generators(trivial_class))
        @test isempty(generator_permutation_vectors(trivial_class))
    end

    @testset "generator permutation vectors and verifier" begin
        c3_presentation = PresentationData(1, [[1, 1, 1]], ["a"])
        c3_problem = SearchProblem(c3_presentation, 3; exact_index=3)
        c3_table = Int32[
            2 3
            3 1
            1 2
        ]
        c3_class = LowIndexTableClass(
            c3_table,
            canonical_conjugacy_key(c3_table),
        )
        permutations = generator_permutation_vectors(c3_class)
        @test permutations == [Int32[2, 3, 1]]
        @test all(sort(Int.(permutation)) == collect(1:3) for permutation in permutations)
        @test verify_generator_permutation_action(permutations, c3_problem)
        @test verify_generator_permutation_action(c3_class, c3_problem)
        @test !verify_generator_permutation_action([Int32[1, 2, 3]], c3_problem)
        @test !verify_generator_permutation_action([Int32[2, 1, 3]], c3_problem)
        @test !verify_generator_permutation_action([Int32[2, 2, 1]], c3_problem)

        free_presentation = PresentationData(1, [], ["a"])
        constrained = SearchProblem(
            free_presentation,
            2;
            exact_index=2,
            required_words=[[1, 1]],
            excluded_words=[[1]],
        )
        swap = [Int32[2, 1]]
        @test verify_generator_permutation_action(swap, constrained)

        required_failure = SearchProblem(
            free_presentation,
            2;
            exact_index=2,
            required_words=[[1]],
        )
        excluded_failure = SearchProblem(
            free_presentation,
            2;
            exact_index=2,
            excluded_words=[[1, 1]],
        )
        @test !verify_generator_permutation_action(swap, required_failure)
        @test !verify_generator_permutation_action(swap, excluded_failure)
    end

    @testset "all serial table classes export valid data" begin
        presentation = PresentationData(
            2,
            [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
            ["a", "b"],
        )
        problem = SearchProblem(presentation, 4)
        state = SearchState(problem.max_index, presentation.ngens)
        collector = ThreadedLowIndex.ResultCollector()
        stats = ThreadedLowIndex.SerialSearchStats()
        ThreadedLowIndex.search_serial!(collector, state, problem, stats)
        classes = ThreadedLowIndex.result_classes(collector)
        @test !isempty(classes)

        for result in classes
            representatives = coset_representatives(result)
            @test length(representatives) == subgroup_index(result)
            for row in eachindex(representatives)
                @test trace_complete_word(result.table, 1, representatives[row]) == row
            end

            words = schreier_generators(result)
            @test length(words) == length(Set(Tuple(word) for word in words))
            @test all(
                !lexless(words[index + 1], words[index])
                for index in 1:(length(words) - 1)
            )
            for word in words
                @test all(
                    word[index] != -word[index + 1]
                    for index in 1:(length(word) - 1)
                )
                @test trace_complete_word(result.table, 1, word) == 1
            end
            @test verify_generator_permutation_action(result, problem)
        end
    end
end
