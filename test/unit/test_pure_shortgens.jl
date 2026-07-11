using Random

function reference_cyclic_reduce(word::Word)::Word
    reduced = free_reduce(word)
    first_index = 1
    last_index = length(reduced)
    while first_index < last_index && reduced[first_index] == -reduced[last_index]
        first_index += 1
        last_index -= 1
    end
    first_index == 1 && last_index == length(reduced) && return reduced
    first_index > last_index && return Word()
    return reduced[first_index:last_index]
end

function reference_substitute_generator(
    relator::Word,
    generator::Int,
    replacement::Word,
)::Word
    replacement_inverse = inverse_word(replacement)
    expanded = Word()
    for letter in relator
        if letter == generator
            append!(expanded, replacement)
        elseif letter == -generator
            append!(expanded, replacement_inverse)
        else
            push!(expanded, letter)
        end
    end
    return reference_cyclic_reduce(expanded)
end

@testset "pure Julia short subgroup generators" begin
    @testset "owned cyclic reduction" begin
        rng = MersenneTwister(0x51a7c1c)
        for _ in 1:300
            word = Int[
                (rand(rng, Bool) ? 1 : -1) * rand(rng, 1:4)
                for _ in 1:rand(rng, 0:40)
            ]
            @test ThreadedLowIndex._cyclic_reduce(word) ==
                  reference_cyclic_reduce(word)

            generator = rand(rng, 1:4)
            replacement = Int[
                (rand(rng, Bool) ? 1 : -1) * rand(rng, 1:4)
                for _ in 1:rand(rng, 0:12)
            ]
            @test ThreadedLowIndex._substitute_generator(
                word,
                generator,
                replacement,
            ) == reference_substitute_generator(word, generator, replacement)
        end
    end

    @testset "small exact cases" begin
        presentation = PresentationData(1, [[1, 1, 1]], ["a"])

        whole_table = Int32[1 1]
        whole_class = LowIndexTableClass(
            whole_table,
            canonical_conjugacy_key(whole_table),
        )
        @test purejulia_shortgens(presentation, whole_class) == [[1]]

        trivial_table = Int32[
            2 3
            3 1
            1 2
        ]
        trivial_class = LowIndexTableClass(
            trivial_table,
            canonical_conjugacy_key(trivial_table),
        )
        @test isempty(purejulia_shortgens(presentation, trivial_class))

        wrong_rank = PresentationData(2, [], ["a", "b"])
        @test_throws DimensionMismatch purejulia_shortgens(wrong_rank, whole_class)
    end

    @testset "six-generator example" begin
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
            ["a", "b", "c", "d", "e", "f"],
        )
        result = low_index_table_classes(
            presentation,
            4;
            excluded_words=[[1], [5], [6]],
            ntasks=1,
        )
        @test result.status.complete
        @test length(result.classes) == 11

        serial_outputs = [
            purejulia_shortgens(presentation, class) for class in result.classes
        ]
        parallel_outputs = Vector{Vector{Word}}(undef, length(result.classes))
        Threads.@threads for index in eachindex(result.classes)
            parallel_outputs[index] = purejulia_shortgens(
                presentation,
                result.classes[index],
            )
        end
        @test parallel_outputs == serial_outputs

        for (class, shortened) in zip(result.classes, serial_outputs)
            raw = schreier_generators(class)
            @test purejulia_shortgens(presentation, class) == shortened
            @test length(shortened) <= length(raw)
            @test all(!isempty, shortened)
            @test all(
                trace_complete_word(class.table, 1, word) == 1
                for word in shortened
            )
        end
    end
end
