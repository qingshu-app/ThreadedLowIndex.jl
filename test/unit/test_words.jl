@testset "Words" begin
    @test Letter === Int
    @test Word === Vector{Int}

    @testset "letter and word inverses" begin
        @test inverse_letter(1) == -1
        @test inverse_letter(-3) == 3
        @test_throws ArgumentError inverse_letter(0)
        @test_throws ArgumentError inverse_letter(typemin(Int))

        word = [1, 2, -1]
        snapshot = copy(word)
        @test inverse_word(word) == [1, -2, -1]
        @test inverse_word(Int[]) == Int[]
        @test word == snapshot
    end

    @testset "free reduction" begin
        @test free_reduce([1, -1, 2]) == [2]
        @test free_reduce(Int[]) == Int[]
        @test free_reduce([1, -1]) == Int[]
        @test free_reduce([1, 2, -2, -1]) == Int[]
        @test free_reduce([1, 2, -2, 3, -3, -1]) == Int[]
        @test free_reduce(Int8[1, -1, 2]) == [2]
        @test_throws ArgumentError free_reduce([0])

        word = [1, -1, 2]
        snapshot = copy(word)
        reduced = free_reduce(word)
        @test word == snapshot
        @test reduced !== word
    end

    @testset "multiplication" begin
        @test multiply_words([1, 2], [-2, 3]) == [1, 3]
        @test multiply_words(Int[], [1]) == [1]
        @test multiply_words([1], Int[]) == [1]
        @test multiply_words([1, 2], [-2, -1]) == Int[]

        left = [1, 2]
        right = [-2, 3]
        left_snapshot = copy(left)
        right_snapshot = copy(right)
        multiply_words(left, right)
        @test left == left_snapshot
        @test right == right_snapshot
    end

    @testset "validation and formatting" begin
        @test validate_word(Int[], 0) === nothing
        @test validate_word([1, -2], 2) === nothing
        @test_throws ArgumentError validate_word([0], 2)
        @test_throws ArgumentError validate_word([3], 2)
        @test_throws ArgumentError validate_word([-3], 2)
        @test_throws ArgumentError validate_word([1], -1)

        @test word_to_string(Int[], ["a", "b"]) == "1"
        @test word_to_string([1, 2, -1], ["a", "b"]) == "a*b*a^-1"
        @test_throws ArgumentError word_to_string([3], ["a", "b"])
    end
end
