function oracle_permutations(degree::Integer)
    n = Int(degree)
    n >= 0 || throw(ArgumentError("permutation degree must be nonnegative"))

    permutations = Vector{Vector{Int}}()
    current = zeros(Int, n)
    used = falses(n)

    function extend!(position::Int)
        if position > n
            push!(permutations, copy(current))
            return
        end
        for image in 1:n
            if !used[image]
                used[image] = true
                current[position] = image
                extend!(position + 1)
                used[image] = false
            end
        end
    end

    extend!(1)
    return permutations
end

function oracle_inverse_permutation(permutation::AbstractVector{<:Integer})
    degree = length(permutation)
    inverse = zeros(Int, degree)
    for point in 1:degree
        image = Int(permutation[point])
        1 <= image <= degree ||
            throw(ArgumentError("permutation image is outside its degree"))
        inverse[image] == 0 ||
            throw(ArgumentError("permutation contains a duplicate image"))
        inverse[image] = point
    end
    return inverse
end

function oracle_evaluate_word(
    generators::AbstractVector,
    inverse_generators::AbstractVector,
    start::Integer,
    word::AbstractVector{<:Integer},
)
    degree = isempty(generators) ? 1 : length(generators[1])
    current = Int(start)
    1 <= current <= degree || throw(ArgumentError("start point is outside the action"))

    for raw_letter in word
        letter = Int(raw_letter)
        letter != 0 || throw(ArgumentError("word letters must be nonzero"))
        generator = abs(letter)
        generator <= length(generators) ||
            throw(ArgumentError("word letter is outside the generator range"))
        permutation = letter > 0 ? generators[generator] : inverse_generators[generator]
        current = permutation[current]
    end
    return current
end

function oracle_action_is_transitive(
    generators::AbstractVector,
    inverse_generators::AbstractVector,
    degree::Int,
)
    reachable = falses(degree)
    queue = Int[1]
    reachable[1] = true
    position = 1
    while position <= length(queue)
        point = queue[position]
        position += 1
        for permutations in (generators, inverse_generators)
            for permutation in permutations
                image = permutation[point]
                if !reachable[image]
                    reachable[image] = true
                    push!(queue, image)
                end
            end
        end
    end
    return all(reachable)
end

function oracle_action_satisfies_problem(
    problem::SearchProblem,
    generators::AbstractVector,
    inverse_generators::AbstractVector,
    degree::Int,
)
    for relator in problem.presentation.relators
        for point in 1:degree
            oracle_evaluate_word(
                generators,
                inverse_generators,
                point,
                relator,
            ) == point || return false
        end
    end

    oracle_action_is_transitive(generators, inverse_generators, degree) || return false

    for required_word in problem.required_words
        oracle_evaluate_word(
            generators,
            inverse_generators,
            1,
            required_word,
        ) == 1 || return false
    end

    for excluded_word in problem.excluded_words
        for point in 1:degree
            oracle_evaluate_word(
                generators,
                inverse_generators,
                point,
                excluded_word,
            ) != point || return false
        end
    end
    return !problem.impossible
end

function oracle_table_from_permutations(
    generators::AbstractVector,
    inverse_generators::AbstractVector,
    degree::Int,
)
    rank = length(generators)
    table = Matrix{Int32}(undef, degree, 2 * rank)
    for generator in 1:rank
        for point in 1:degree
            table[point, 2 * generator - 1] = generators[generator][point]
            table[point, 2 * generator] = inverse_generators[generator][point]
        end
    end
    return table
end

function oracle_case_count(degree::Int, rank::Int)
    permutation_count = big(1)
    for factor in 2:degree
        permutation_count *= factor
    end
    return permutation_count^rank
end

function bruteforce_action_keys(
    problem::SearchProblem,
    exact_index::Integer;
    max_cases::Integer=1_000_000,
)
    degree = Int(exact_index)
    degree >= 1 || throw(ArgumentError("exact index must be positive"))
    degree <= problem.max_index ||
        throw(ArgumentError("exact index exceeds the problem maximum"))
    if problem.exact_index !== nothing && problem.exact_index != degree
        throw(ArgumentError("exact index disagrees with the problem"))
    end

    case_limit = Int(max_cases)
    case_limit >= 1 || throw(ArgumentError("max_cases must be positive"))
    rank = problem.presentation.ngens
    cases = oracle_case_count(degree, rank)
    cases <= case_limit || throw(
        ArgumentError(
            "permutation oracle requires $cases cases, exceeding max_cases=$case_limit",
        ),
    )

    permutations = oracle_permutations(degree)
    inverses = [oracle_inverse_permutation(permutation) for permutation in permutations]
    selected_generators = Vector{Vector{Int}}(undef, rank)
    selected_inverses = Vector{Vector{Int}}(undef, rank)
    keys = Set{CanonicalKey}()

    function enumerate_tuples!(generator::Int)
        if generator > rank
            if oracle_action_satisfies_problem(
                problem,
                selected_generators,
                selected_inverses,
                degree,
            )
                table = oracle_table_from_permutations(
                    selected_generators,
                    selected_inverses,
                    degree,
                )
                push!(keys, canonical_conjugacy_key(table))
            end
            return
        end

        for index in eachindex(permutations)
            selected_generators[generator] = permutations[index]
            selected_inverses[generator] = inverses[index]
            enumerate_tuples!(generator + 1)
        end
    end

    enumerate_tuples!(1)
    return keys
end
