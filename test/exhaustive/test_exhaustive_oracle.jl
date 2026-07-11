function serial_exact_keys(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    ThreadedLowIndex._with_search_invariant_audits() do
        ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    end
    return Set(result.canonical_key for result in ThreadedLowIndex.result_classes(collector))
end

function oracle_relabel_table(table::AbstractMatrix{<:Integer}, old_to_new)
    degree, column_count = size(table)
    relabeled = Matrix{Int32}(undef, degree, column_count)
    for old_row in 1:degree
        new_row = old_to_new[old_row]
        for column in 1:column_count
            relabeled[new_row, column] = old_to_new[Int(table[old_row, column])]
        end
    end
    return relabeled
end

@testset "Pure Julia exhaustive permutation oracle" begin
    @testset "independent permutation primitives and guard" begin
        permutations = oracle_permutations(3)
        @test length(permutations) == 6
        @test length(Set(Tuple(permutation) for permutation in permutations)) == 6

        cycle = [2, 3, 1]
        inverse = oracle_inverse_permutation(cycle)
        @test inverse == [3, 1, 2]
        @test [inverse[cycle[point]] for point in 1:3] == [1, 2, 3]
        @test oracle_evaluate_word([cycle], [inverse], 1, [1, 1]) == 3
        @test oracle_evaluate_word([cycle], [inverse], 1, [-1]) == 3

        rank_two_free = SearchProblem(PresentationData(2, [], ["a", "b"]), 4)
        @test oracle_case_count(4, 2) == 576
        @test_throws ArgumentError bruteforce_action_keys(
            rank_two_free,
            4;
            max_cases=500,
        )
    end

    @testset "serial keys equal exhaustive keys by exact index" begin
        cases = [
            (
                "trivial",
                PresentationData(0, [], []),
                1:2,
            ),
            (
                "Z",
                PresentationData(1, [], ["a"]),
                1:4,
            ),
            (
                "C2",
                PresentationData(1, [[1, 1]], ["a"]),
                1:3,
            ),
            (
                "C3",
                PresentationData(1, [[1, 1, 1]], ["a"]),
                1:3,
            ),
            (
                "C2xC2",
                PresentationData(
                    2,
                    [[1, 1], [2, 2], [1, 2, -1, -2]],
                    ["a", "b"],
                ),
                1:4,
            ),
            (
                "S3",
                PresentationData(
                    2,
                    [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
                    ["a", "b"],
                ),
                1:4,
            ),
            (
                "F2",
                PresentationData(2, [], ["a", "b"]),
                1:3,
            ),
        ]

        for (name, presentation, indices) in cases
            for exact_index in indices
                @testset "$name index $exact_index" begin
                    problem = SearchProblem(
                        presentation,
                        exact_index;
                        exact_index=exact_index,
                    )
                    search_keys = serial_exact_keys(problem)
                    exhaustive_keys = bruteforce_action_keys(
                        problem,
                        exact_index;
                        max_cases=10_000,
                    )
                    @test search_keys == exhaustive_keys
                end
            end
        end
    end

    @testset "constraint cases by exact index" begin
        presentation = PresentationData(1, [], ["a"])
        for exact_index in 1:3
            required_problem = SearchProblem(
                presentation,
                exact_index;
                exact_index=exact_index,
                required_words=[[1]],
            )
            @test serial_exact_keys(required_problem) == bruteforce_action_keys(
                required_problem,
                exact_index,
            )

            excluded_problem = SearchProblem(
                presentation,
                exact_index;
                exact_index=exact_index,
                excluded_words=[[1]],
            )
            @test serial_exact_keys(excluded_problem) == bruteforce_action_keys(
                excluded_problem,
                exact_index,
            )
        end

        impossible_problem = SearchProblem(
            presentation,
            1;
            exact_index=1,
            excluded_words=[Int[]],
        )
        @test isempty(serial_exact_keys(impossible_problem))
        @test isempty(bruteforce_action_keys(impossible_problem, 1))
    end

    @testset "public constraint keywords preserve rooted witnesses" begin
        presentation = PresentationData(2, [], ["a", "b"])
        cases = [
            ("single required", [[1]], Word[]),
            ("multiple required", [[1], [2]], Word[]),
            ("single excluded", Word[], [[1]]),
            ("multiple excluded", Word[], [[1], [2]]),
            ("required and excluded", [[1]], [[2]]),
            ("required identity", [Int[]], Word[]),
            ("impossible excluded identity", Word[], [Int[]]),
        ]

        for (name, required_words, excluded_words) in cases
            @testset "$name" begin
                problem = SearchProblem(
                    presentation,
                    3;
                    exact_index=3,
                    required_words=required_words,
                    excluded_words=excluded_words,
                )
                search_result = low_index_table_classes(
                    presentation,
                    3;
                    exact_index=3,
                    required_words=required_words,
                    excluded_words=excluded_words,
                )
                classes = search_result.classes
                @test search_result.status.complete
                keys = Set(result.canonical_key for result in classes)
                @test keys == bruteforce_action_keys(problem, 3)
                @test length(keys) == length(classes)

                for result in classes
                    report = validate_complete_table(
                        result.table,
                        problem;
                        require_standard=true,
                    )
                    @test report.valid
                    for word in problem.required_words
                        @test trace_complete_word(result.table, 1, word) == 1
                    end
                    for word in problem.excluded_words
                        @test all(
                            trace_complete_word(result.table, row, word) != row
                            for row in axes(result.table, 1)
                        )
                    end
                end
            end
        end

        unconstrained = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
            ).classes
        )
        required_identity = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                required_words=[Int[]],
            ).classes
        )
        @test required_identity == unconstrained

        required_word = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                required_words=[[1, 2]],
            ).classes
        )
        required_inverse = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                required_words=[[-2, -1]],
            ).classes
        )
        @test required_word == required_inverse

        excluded_word = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                excluded_words=[[1, 2]],
            ).classes
        )
        excluded_inverse = Set(
            result.canonical_key for result in low_index_table_classes(
                presentation,
                3;
                exact_index=3,
                excluded_words=[[-2, -1]],
            ).classes
        )
        @test excluded_word == excluded_inverse
    end

    @testset "canonical keys agree with explicit action isomorphism" begin
        first_action = Int32[
            2 2 1 1
            1 1 3 3
            3 3 2 2
        ]
        second_action = Int32[
            1 1 2 3
            2 2 3 1
            3 3 1 2
        ]
        actions = [
            first_action,
            standardize_from_base(first_action, 2),
            oracle_relabel_table(first_action, [2, 3, 1]),
            second_action,
            standardize_from_base(second_action, 2),
        ]

        for left in actions
            for right in actions
                @test (
                    canonical_conjugacy_key(left) == canonical_conjugacy_key(right)
                ) == explicitly_isomorphic_actions(left, right)
            end
        end

        degree_two_permutations = oracle_permutations(2)
        degree_two_actions = Matrix{Int32}[]
        for first_generator in degree_two_permutations
            for second_generator in degree_two_permutations
                generators = [first_generator, second_generator]
                inverses = [
                    oracle_inverse_permutation(first_generator),
                    oracle_inverse_permutation(second_generator),
                ]
                if oracle_action_is_transitive(generators, inverses, 2)
                    push!(
                        degree_two_actions,
                        oracle_table_from_permutations(generators, inverses, 2),
                    )
                end
            end
        end

        for left in degree_two_actions
            for right in degree_two_actions
                @test (
                    canonical_conjugacy_key(left) == canonical_conjugacy_key(right)
                ) == explicitly_isomorphic_actions(left, right)
            end
        end
    end
end
