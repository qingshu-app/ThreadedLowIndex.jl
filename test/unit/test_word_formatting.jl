include(joinpath(@__DIR__, "..", "support", "CompactWordParser.jl"))
using .CompactWordParser: expand_compact_expression

function _format_test_signed_word(code::Int, length::Int)::Vector{Int}
    alphabet = (1, -1, 2, -2)
    word = Vector{Int}(undef, length)
    for index in 1:length
        word[index] = alphabet[(code & 0x03) + 1]
        code >>= 2
    end
    return word
end

@testset "Bounded compact word formatting" begin
    @testset "documented forms and compatibility escape" begin
        @test word_to_string([1, 1, 1], ["g1"]) == "g1^3"
        @test word_to_string([-1, -1, -1], ["g1"]) == "g1^-3"
        @test word_to_string([1, 2, 1, 2], ["a", "b"]) == "(a*b)^2"
        @test word_to_string([1, 1, 2, 1, 1, 2], ["a", "b"]) ==
              "(a^2*b)^2"
        @test word_to_string([1, 2, 1, 2, 1], ["a", "b"]) ==
              "(a*b)^2*a"
        @test word_to_string([1, 2, 1, 2, 1, 2], ["a", "b"]) ==
              "(a*b)^3"
        @test word_to_string([1, -1, 1, -1], ["a"]) ==
              "(a*a^-1)^2"
        @test word_to_string(Int[], ["a"]) == "1"

        user_word = [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3]
        user_names = ["g1", "g3", "g4"]
        @test word_to_string(user_word, user_names) ==
              "(g4*g1)^2*g3*g4*(g3^-1*g1^-1)^2*g4^-1"
        @test word_to_string(user_word, user_names; compact=false) ==
              "g4*g1*g4*g1*g3*g4*g3^-1*g1^-1*g3^-1*g1^-1*g4^-1"

        snapshot = copy(user_word)
        word_to_string(user_word, user_names)
        @test user_word == snapshot
        @test_throws ArgumentError word_to_string([0], ["a"])
        @test_throws ArgumentError word_to_string([2], ["a"])
    end

    @testset "exhaustive signed short words" begin
        names = ["a", "b"]
        roundtrip_failures = Tuple{Vector{Int},String}[]
        exact_failures = Tuple{Vector{Int},String,String}[]
        size_failures = Tuple{Vector{Int},String,String}[]
        checked = 0

        for word_length in 0:7
            for code in 0:(4^word_length - 1)
                word = _format_test_signed_word(code, word_length)
                compact = word_to_string(word, names)
                expanded = word_to_string(word, names; compact=false)
                parsed = expand_compact_expression(compact, names)
                parsed == word || push!(roundtrip_failures, (word, compact))
                ncodeunits(compact) <= ncodeunits(expanded) ||
                    push!(size_failures, (word, compact, expanded))

                exact = if isempty(word)
                    "1"
                else
                    expanded_bytes = ThreadedLowIndex._expanded_range_output_bytes(
                        word,
                        names,
                        firstindex(word),
                        lastindex(word),
                    )
                    ThreadedLowIndex._exact_compact_word_to_string(
                        word,
                        names,
                        expanded_bytes,
                    )
                end
                compact == exact ||
                    push!(exact_failures, (word, compact, exact))
                checked += 1
            end
        end

        @test checked == 21_845
        @test isempty(roundtrip_failures)
        @test isempty(size_failures)
        @test isempty(exact_failures)
    end

    @testset "linear-path adversarial words" begin
        same_letter = fill(1, 10_000)
        @test word_to_string(same_letter, ["a"]) == "a^10000"

        period_two = repeat([1, 2], 5_000)
        period_two_text = word_to_string(period_two, ["a", "b"])
        @test period_two_text == "(a*b)^5000"
        @test expand_compact_expression(
            period_two_text,
            ["a", "b"],
        ) == period_two

        names = ["x$index" for index in 1:1_000]
        period_sixteen = repeat(collect(1:16), 100)
        period_sixteen_text = word_to_string(period_sixteen, names)
        @test expand_compact_expression(
            period_sixteen_text,
            names,
        ) == period_sixteen

        period_seventeen = repeat(collect(1:17), 100)
        @test word_to_string(period_seventeen, names) ==
              word_to_string(period_seventeen, names; compact=false)

        near_repeat = repeat(collect(1:16), 100)
        near_repeat[end] = 17
        near_repeat_text = word_to_string(near_repeat, names)
        @test expand_compact_expression(
            near_repeat_text,
            names,
        ) == near_repeat

        no_repeat = collect(1:1_000)
        @test word_to_string(no_repeat, names) ==
              word_to_string(no_repeat, names; compact=false)
    end
end
