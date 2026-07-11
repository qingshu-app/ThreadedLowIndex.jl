using Test
using ThreadedLowIndex
using Oscar

function stage11_action_serial_classes(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    return ThreadedLowIndex.result_classes(collector)
end

function stage11_oscar_right_action_table(G::Oscar.FPGroup, K::Oscar.SubFPGroup)
    cosets = right_cosets(G, K)
    action = action_homomorphism(cosets)
    degree = length(cosets)
    generators = gens(G)
    table = Matrix{Int32}(undef, degree, 2 * length(generators))

    for generator in eachindex(generators)
        permutation = action(generators[generator])
        inverse_permutation = inv(permutation)
        for row in 1:degree
            table[row, col(generator)] = Int32(row^permutation)
            table[row, col(-generator)] = Int32(row^inverse_permutation)
        end
    end
    return table
end

@testset "OSCAR permutation action convention" begin
    cases = [
        (
            PresentationData(1, [[1, 1, 1]], ["a"]),
            3,
            1:3,
        ),
        (
            PresentationData(
                2,
                [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
                ["a", "b"],
            ),
            3,
            1:3,
        ),
    ]

    for (presentation, max_index, expected_indices) in cases
        free = free_group(Symbol.(presentation.gen_names)...)
        free_generators = gens(free)
        relators = [
            map_word(word, free_generators; init=one(free))
            for word in presentation.relators
        ]
        group, _ = quo(free, relators)
        problem = SearchProblem(presentation, max_index)
        classes = stage11_action_serial_classes(problem)
        @test all(subgroup_index(result) in expected_indices for result in classes)

        for result in classes
            subgroup, _ = to_oscar_subgroup(group, result)
            oscar_table = stage11_oscar_right_action_table(group, subgroup)
            exact_problem = SearchProblem(
                presentation,
                subgroup_index(result);
                exact_index=subgroup_index(result),
            )
            report = validate_complete_table(oscar_table, exact_problem)
            @test report.valid
            @test size(oscar_table, 1) == subgroup_index(result)
            @test canonical_conjugacy_key(oscar_table) == result.canonical_key

            vectors = generator_permutation_vectors(result)
            @test all(
                vectors[generator][row] == result.table[row, col(generator)]
                for generator in eachindex(vectors)
                for row in axes(result.table, 1)
            )
        end
    end
end
