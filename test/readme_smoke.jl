using Test
using ThreadedLowIndex
using Oscar

@testset "README pure Julia and Oscar examples" begin
    names = ["a", "b", "c", "d", "e", "f"]
    presentation = PresentationData(
        6,
        [
            [1, 1],
            [6, 6],
            [5, 5],
            [-2, -6, -1],
            [-3, -5, 2],
            [-4, -4, 3],
        ],
        names,
    )
    torsion = [[1], [5], [6]]

    pure_result = low_index_table_classes(
        presentation,
        4;
        exact_index=4,
        excluded_words=torsion,
        ntasks=Threads.nthreads(:default),
        backend=:trail,
    )

    @test pure_result.status.complete
    @test length(pure_result.classes) == 11
    @test all(==(4), subgroup_index.(pure_result.classes))

    short_words = purejulia_shortgens(presentation, pure_result.classes[1])
    @test !isempty(short_words)
    @test all(word -> word_to_string(word, names) isa String, short_words)
    formatting_word = [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3]
    formatting_names = ["g1", "g3", "g4"]
    @test word_to_string(formatting_word, formatting_names) ==
          "(g4*g1)^2*g3*g4*(g3^-1*g1^-1)^2*g4^-1"
    @test word_to_string(formatting_word, formatting_names; compact=false) ==
          "g4*g1*g4*g1*g3*g4*g3^-1*g1^-1*g3^-1*g1^-1*g4^-1"

    free = free_group(:a, :b, :c, :d, :e, :f)
    a, b, c, d, e, f = gens(free)
    group, quotient_map = quo(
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
    ga, gb, gc, gd, ge, gf = gens(group)

    oscar_result = threaded_low_index_subgroup_classes(
        group,
        4;
        exact_index=4,
        excluded=[ga, ge, gf],
        ntasks=Threads.nthreads(:default),
        backend=:trail,
    )

    @test oscar_result.status.complete
    @test length(oscar_result.classes) == 11
    @test getfield.(pure_result.classes, :canonical_key) ==
          getfield.(oscar_result.classes, :canonical_key)

    subgroup, embedding = to_oscar_subgroup(group, oscar_result.classes[1])
    @test !isempty(shortgens(subgroup))
    @test quotient_map(a) == ga
    @test codomain(embedding) === group
end
