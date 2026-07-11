@testset "PresentationData" begin
    @testset "construction and normalization" begin
        presentation = PresentationData(
            Int8(2),
            [
                [1, -1],
                [1, -1, 2],
                [2],
                [2, -2, 1, 1, -1],
                [1],
            ],
            ["a", "b"],
        )

        @test presentation.ngens == 2
        @test presentation.relators == [[2], [1]]
        @test presentation.gen_names == ["a", "b"]
        @test presentation.relators isa Vector{Word}
        @test presentation.gen_names isa Vector{String}

        no_cyclic_dedup = PresentationData(2, [[1, 2], [2, 1]], ["a", "b"])
        @test no_cyclic_dedup.relators == [[1, 2], [2, 1]]

        empty_presentation = PresentationData(0, [], [])
        @test empty_presentation.ngens == 0
        @test isempty(empty_presentation.relators)
        @test isempty(empty_presentation.gen_names)
    end

    @testset "caller inputs are not aliased or modified" begin
        relators = [[1, -1, 2], [1, 1]]
        names = ["a", "b"]
        original_relators = deepcopy(relators)
        original_names = copy(names)

        presentation = PresentationData(2, relators, names)
        @test relators == original_relators
        @test names == original_names
        @test presentation.relators == [[2], [1, 1]]

        relators[1][1] = 2
        push!(relators[2], -1)
        push!(relators, [2, 2])
        names[1] = "changed"

        @test presentation.relators == [[2], [1, 1]]
        @test presentation.gen_names == ["a", "b"]
        @test presentation.relators !== relators
        @test presentation.gen_names !== names
    end

    @testset "input validation" begin
        @test_throws ArgumentError PresentationData(-1, [], [])
        @test_throws DimensionMismatch PresentationData(2, [], ["a"])
        @test_throws ArgumentError PresentationData(2, [[0]], ["a", "b"])
        @test_throws ArgumentError PresentationData(2, [[3]], ["a", "b"])

        # Letters are validated before free reduction, so invalid inverse pairs
        # cannot disappear during normalization.
        @test_throws ArgumentError PresentationData(2, [[3, -3]], ["a", "b"])
        @test_throws ArgumentError PresentationData(1, [[:not_a_letter]], ["a"])
        @test_throws ArgumentError PresentationData(1, [[1]], [:not_a_name])
    end
end
