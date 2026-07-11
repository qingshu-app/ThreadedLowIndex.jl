using Test
using ThreadedLowIndex
using Oscar

function stage11_serial_classes(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    return ThreadedLowIndex.result_classes(collector)
end

@testset "OSCAR subgroup conversion" begin
    @testset "integer word conversion" begin
        free = free_group(:a, :b)
        a, b = gens(free)
        word = [1, -2, -1]
        original = copy(word)
        element = word_to_oscar_element(free, word)
        @test element == a * b^-1 * a^-1
        @test parent(element) === free
        @test word == original
        @test word_to_oscar_element(free, Int[]) == one(free)
        @test_throws ArgumentError word_to_oscar_element(free, [0])
        @test_throws ArgumentError word_to_oscar_element(free, [3])

        quotient, quotient_map = quo(free, [a^2, b^3, (a * b)^2])
        A, B = gens(quotient)
        @test word_to_oscar_element(quotient, [1, -2]) == A * B^-1
        @test word_to_oscar_element(quotient, [1, 2]) == quotient_map(a * b)

        rank_zero = free_group(0)
        @test word_to_oscar_element(rank_zero, Int[]) == one(rank_zero)
    end

    @testset "index and embedding" begin
        free = free_group(:a)
        a = first(gens(free))
        group, _ = quo(free, [a^3])
        presentation = presentation_data(group)
        problem = SearchProblem(presentation, 3)
        classes = stage11_serial_classes(problem)
        @test Set(subgroup_index(result) for result in classes) == Set([1, 3])

        for result in classes
            subgroup, embedding_map = to_oscar_subgroup(group, result)
            @test subgroup isa Oscar.SubFPGroup
            @test domain(embedding_map) === subgroup
            @test codomain(embedding_map) === group
            @test index(Int, group, subgroup) == subgroup_index(result)
        end

        regular_class = only(
            result for result in classes if subgroup_index(result) == 3
        )
        @test !isempty(schreier_generators(regular_class))
        @test all(
            word_to_oscar_element(group, word) == one(group)
            for word in schreier_generators(regular_class)
        )
        trivial_subgroup_result, trivial_embedding = to_oscar_subgroup(
            group,
            regular_class,
        )
        @test all(
            element -> trivial_embedding(element) == one(group),
            gens(trivial_subgroup_result),
        )

        rank_zero_group = free_group(0)
        rank_zero_table = Matrix{Int32}(undef, 1, 0)
        rank_zero_class = LowIndexTableClass(
            rank_zero_table,
            canonical_conjugacy_key(rank_zero_table),
        )
        @test isempty(schreier_generators(rank_zero_class))
        rank_zero_subgroup, rank_zero_embedding = to_oscar_subgroup(
            rank_zero_group,
            rank_zero_class,
        )
        @test isempty(gens(rank_zero_subgroup))
        @test codomain(rank_zero_embedding) === rank_zero_group
        @test index(Int, rank_zero_group, rank_zero_subgroup) == 1

        wrong_rank = free_group(:x, :y)
        @test_throws DimensionMismatch to_oscar_subgroup(wrong_rank, regular_class)
    end

    @testset "required generator lies in converted subgroup" begin
        free = free_group(:a, :b)
        a, b = gens(free)
        group, _ = quo(free, [a^2, b^3, (a * b)^2])
        _, B = gens(group)
        presentation = presentation_data(group)
        problem = SearchProblem(
            presentation,
            2;
            exact_index=2,
            required_words=[[2]],
        )
        result = only(stage11_serial_classes(problem))
        subgroup, _ = to_oscar_subgroup(group, result)
        @test B in subgroup
        @test word_to_oscar_element(group, problem.required_words[1]) in subgroup
        @test index(Int, group, subgroup) == subgroup_index(result)
    end

    @testset "Tietze-simplified clean subgroup generators" begin
        free = free_group(:a, :b, :c, :d, :e, :f)
        a, b, c, d, e, f = gens(free)
        group, _ = quo(
            free,
            [
                a^2,
                f^2,
                e^2,
                b^-1 * f^-1 * a^-1,
                c^-1 * e^-1 * b,
                d^-1 * d^-1 * c,
            ],
        )
        ga, _, _, _, ge, gf = gens(group)
        result = threaded_low_index_subgroup_classes(
            group,
            4;
            exact_index=4,
            excluded=[ga, ge, gf],
            ntasks=1,
        )
        @test result.status.complete
        @test length(result.classes) == 11

        pure_total_length = 0
        for class in result.classes
            expected, expected_embedding = to_oscar_subgroup(group, class)
            pure_words = purejulia_shortgens(presentation_data(group), class)
            pure_elements = word_to_oscar_element.(Ref(group), pure_words)
            reconstructed, _ = sub(group, pure_elements; check=false)
            @test reconstructed == expected
            @test all(element -> element in expected, pure_elements)
            @test all(
                element -> expected_embedding(element) in reconstructed,
                gens(expected),
            )
            @test length(pure_words) == 4
            pure_total_length += sum(length, pure_words)
        end
        @test pure_total_length <= 107

        subgroup, _ = to_oscar_subgroup(group, first(result.classes))
        @test length(gens(subgroup)) == length(schreier_generators(first(result.classes)))
        clean = shortgens(subgroup)
        @test length(clean) == 4
        @test all(element -> parent(element) == group, clean)
        @test all(element -> element in subgroup, clean)
        @test all(element -> !occursin("|", string(element)), clean)

        ninth_subgroup, ninth_embedding = to_oscar_subgroup(
            group,
            result.classes[9],
        )
        ninth_clean = shortgens(ninth_subgroup)
        ninth_from_clean, _ = sub(group, ninth_clean; check=false)
        ninth_lengths = length.(letters.(ninth_clean))
        @test ninth_subgroup == ninth_from_clean
        @test all(element -> element in ninth_subgroup, ninth_clean)
        @test all(
            element -> ninth_embedding(element) in ninth_from_clean,
            gens(ninth_subgroup),
        )
        @test length(ninth_clean) == 4
        @test sum(ninth_lengths) <= 8
        @test maximum(ninth_lengths) <= 3
        @test all(element -> !occursin("|", string(element)), ninth_clean)

        symmetric = symmetric_group(4)
        @test shortgens(symmetric) == small_generating_set(symmetric)

        abelian = abelian_group([2, 4, 8])
        @test shortgens(abelian) == small_generating_set(abelian)
    end
end
