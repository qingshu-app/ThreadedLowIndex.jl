using Test
using ThreadedLowIndex
using Oscar

@testset "OSCAR constraint conversion" begin
    free = free_group(:a, :b)
    a, b = gens(free)

    @test word_from_oscar_element(free, one(free)) == Int[]
    @test word_from_oscar_element(free, a * b^-1 * a^-1) == [1, -2, -1]

    quotient, quotient_map = quo(free, [a^2, b^3, (a * b)^2])
    A, B = gens(quotient)
    @test word_from_oscar_element(quotient, one(quotient)) == Int[]
    @test word_from_oscar_element(quotient, A * B^-1) == [1, -2]

    # A word in the source free group is not an element of the quotient.
    @test_throws ArgumentError word_from_oscar_element(quotient, a * b^-1)

    # The public quotient map changes the parent and makes the conversion valid.
    mapped = quotient_map(a * b^-1)
    @test parent(mapped) === quotient
    @test word_from_oscar_element(quotient, mapped) == [1, -2]

    # Equal rank is insufficient: exact parent identity is required.
    other_quotient, _ = quo(free, [a^3, b^2])
    other_A = first(gens(other_quotient))
    @test length(gens(other_quotient)) == length(gens(quotient))
    @test parent(other_A) !== quotient
    @test_throws ArgumentError word_from_oscar_element(quotient, other_A)

    other_free = free_group(:u, :v)
    other_u = first(gens(other_free))
    @test length(gens(other_free)) == length(gens(free))
    @test parent(other_u) !== free
    @test_throws ArgumentError word_from_oscar_element(free, other_u)

    @testset "OSCAR public constraint keywords" begin
        constrained_search = low_index_table_classes(
            quotient,
            2;
            exact_index=2,
            required=[B],
            excluded=[A],
        )
        constrained = constrained_search.classes
        pure_search = low_index_table_classes(
            presentation_data(quotient),
            2;
            exact_index=2,
            required_words=[[2]],
            excluded_words=[[1]],
        )
        pure_constrained = pure_search.classes
        @test constrained_search isa LowIndexSearchResult
        @test constrained_search.status.complete
        @test pure_search.status.complete
        @test Set(result.canonical_key for result in constrained) == Set(
            result.canonical_key for result in pure_constrained
        )
        @test !isempty(constrained)

        problem = SearchProblem(
            presentation_data(quotient),
            2;
            exact_index=2,
            required_words=[[2]],
            excluded_words=[[1]],
        )
        for result in constrained
            report = validate_complete_table(
                result.table,
                problem;
                require_standard=true,
            )
            @test report.valid
            @test trace_complete_word(result.table, 1, [2]) == 1
            @test all(
                trace_complete_word(result.table, row, [1]) != row
                for row in axes(result.table, 1)
            )
        end

        mapped_required = low_index_table_classes(
            quotient,
            2;
            exact_index=2,
            required=[quotient_map(b)],
        ).classes
        direct_required = low_index_table_classes(
            quotient,
            2;
            exact_index=2,
            required=[B],
        ).classes
        @test Set(result.canonical_key for result in mapped_required) == Set(
            result.canonical_key for result in direct_required
        )

        required_identity = low_index_table_classes(
            quotient,
            2;
            exact_index=2,
            required=[one(quotient)],
        ).classes
        unconstrained = low_index_table_classes(
            quotient,
            2;
            exact_index=2,
        ).classes
        @test Set(result.canonical_key for result in required_identity) == Set(
            result.canonical_key for result in unconstrained
        )
        @test isempty(
            low_index_table_classes(
                quotient,
                2;
                exact_index=2,
                excluded=[one(quotient)],
            ).classes,
        )

        named_entry = threaded_low_index_subgroup_classes(
            quotient,
            2;
            exact_index=2,
            required=[B],
            excluded=[A],
        )
        @test named_entry isa LowIndexSearchResult
        @test named_entry.status.complete
        @test Set(result.canonical_key for result in named_entry.classes) == Set(
            result.canonical_key for result in constrained
        )
        two_task_entry = threaded_low_index_subgroup_classes(
            quotient,
            2;
            ntasks=2,
        )
        @test two_task_entry.status.complete
        @test two_task_entry.stats.worker_tasks == 2
        limited_entry = threaded_low_index_subgroup_classes(
            quotient,
            2;
            ntasks=1,
            limits=SearchLimits(max_nodes=0),
        )
        @test !limited_entry.status.complete
        @test limited_entry.status.reason === :node_limit
        @test limited_entry.stats.nodes_visited == 0

        threaded_free = threaded_low_index_subgroup_classes(
            free,
            4;
            exact_index=4,
            ntasks=4,
            backend=:trail,
        )
        copied_free = threaded_low_index_subgroup_classes(
            free,
            4;
            exact_index=4,
            ntasks=4,
            backend=:copy,
        )
        pure_threaded_free = low_index_table_classes(
            presentation_data(free),
            4;
            exact_index=4,
            ntasks=4,
        )
        @test threaded_free.status.complete
        @test threaded_free.stats.seed_count >= 32
        @test [
            (
                result.canonical_key,
                Tuple(serialize_table_row_major(result.table)),
            ) for result in copied_free.classes
        ] == [
            (
                result.canonical_key,
                Tuple(serialize_table_row_major(result.table)),
            ) for result in threaded_free.classes
        ]
        @test [
            (
                result.canonical_key,
                Tuple(serialize_table_row_major(result.table)),
            ) for result in threaded_free.classes
        ] == [
            (
                result.canonical_key,
                Tuple(serialize_table_row_major(result.table)),
            ) for result in pure_threaded_free.classes
        ]

        @test_throws ArgumentError low_index_table_classes(
            quotient,
            2;
            required=[b],
        )
        @test_throws ArgumentError low_index_table_classes(
            quotient,
            2;
            excluded=[other_A],
        )
        @test_throws ArgumentError low_index_table_classes(
            quotient,
            2;
            required=:not_a_vector,
        )
        @test_throws ArgumentError low_index_table_classes(
            quotient,
            2;
            excluded=[1],
        )
    end
end
