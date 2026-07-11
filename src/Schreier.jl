"""
    CosetTree

A deterministic breadth-first tree of a complete transitive coset action.
For the root row `1`, both entries are zero. For every other row, `parent`
stores the preceding row and `parent_letter` stores the signed generator used
on the tree edge.
"""
struct CosetTree
    parent::Vector{Coset}
    parent_letter::Vector{Int}
end

"""
    coset_tree(table)::CosetTree

Build the breadth-first tree rooted at row `1`, scanning each row in fixed
column order. The table must be complete, inverse-consistent, and transitive.
"""
function coset_tree(table::AbstractMatrix{<:Integer})::CosetTree
    row_count, column_count = _validate_complete_action_structure(table)
    parent = zeros(Coset, row_count)
    parent_letter = zeros(Int, row_count)
    queue = Vector{Coset}(undef, row_count)
    queue[1] = Coset(1)
    queued = 1
    position = 1

    while position <= queued
        row = Int(queue[position])
        position += 1
        for column in 1:column_count
            target = Int(table[row, column])
            if target != 1 && parent[target] == 0
                parent[target] = Coset(row)
                parent_letter[target] = letter_from_col(column)
                queued += 1
                queue[queued] = Coset(target)
            end
        end
    end

    queued == row_count ||
        throw(ArgumentError("coset action must be transitive from row 1"))
    return CosetTree(parent, parent_letter)
end

"""
    coset_representatives(table)::Vector{Word}
    coset_representatives(result::LowIndexTableClass)::Vector{Word}

Return freely reduced words `tᵢ` such that acting from row `1` by `tᵢ`
reaches row `i`. Representatives are recovered from the deterministic coset
tree and are not stored in search state.
"""
function coset_representatives(
    table::AbstractMatrix{<:Integer},
)::Vector{Word}
    tree = coset_tree(table)
    representatives = [Word() for _ in eachindex(tree.parent)]

    for row in 2:length(tree.parent)
        reversed_path = Word()
        current = row
        while current != 1
            parent = Int(tree.parent[current])
            parent != 0 || error("coset tree contains a disconnected row")
            push!(reversed_path, tree.parent_letter[current])
            current = parent
        end
        reverse!(reversed_path)
        representatives[row] = free_reduce(reversed_path)
    end
    return representatives
end

coset_representatives(result::LowIndexTableClass) =
    coset_representatives(result.table)

function _schreier_word(
    representative::Word,
    generator::Int,
    target_representative::Word,
)::Word
    word = Word()
    sizehint!(
        word,
        length(representative) + 1 + length(target_representative),
    )
    _append_reduced!(word, representative)
    _append_reduced_letter!(word, generator)
    for letter in Iterators.reverse(target_representative)
        _append_reduced_letter!(word, -letter)
    end
    return word
end

"""
    schreier_generators(result::LowIndexTableClass)::Vector{Word}

Derive deterministic Schreier generator words from a complete table-class
witness. Only positive presentation generators are traversed. Words are
freely reduced, empty tree-edge words are removed, duplicates are removed,
and the result is sorted lexicographically.
"""
function schreier_generators(result::LowIndexTableClass)::Vector{Word}
    table = result.table
    representatives = coset_representatives(table)
    row_count, column_count = size(table)
    generator_count = column_count ÷ 2
    words = Word[]
    seen = Set{Tuple{Vararg{Int}}}()

    for row in 1:row_count
        for generator in 1:generator_count
            @inbounds target = Int(table[row, 2 * generator - 1])
            word = _schreier_word(
                representatives[row],
                generator,
                representatives[target],
            )
            isempty(word) && continue

            key = Tuple(word)
            if !(key in seen)
                push!(seen, key)
                push!(words, word)
            end
        end
    end

    sort!(words; lt=lexless)
    return words
end

"""
    generator_permutation_vectors(result::LowIndexTableClass)

Return one copied permutation vector for each positive presentation generator.
For generator `g`, the returned vector satisfies
`permutations[g][row] == result.table[row, col(g)]`.
"""
function generator_permutation_vectors(result::LowIndexTableClass)
    table = result.table
    coset_tree(table)  # Also rejects a mutated, nontransitive result table.
    row_count, column_count = size(table)
    generator_count = column_count ÷ 2
    permutations = Vector{Vector{Coset}}(undef, generator_count)
    for generator in 1:generator_count
        permutation = Vector{Coset}(undef, row_count)
        for row in 1:row_count
            permutation[row] = table[row, col(generator)]
        end
        permutations[generator] = permutation
    end
    return permutations
end

function _copy_permutation_action(permutations::AbstractVector, rank::Int)
    length(permutations) == rank || return nothing
    degree = rank == 0 ? 1 : begin
        first_permutation = permutations[1]
        first_permutation isa AbstractVector || return nothing
        length(first_permutation)
    end
    degree >= 1 || return nothing

    generators = Vector{Vector{Int}}(undef, rank)
    inverse_generators = Vector{Vector{Int}}(undef, rank)
    for generator in 1:rank
        candidate = permutations[generator]
        candidate isa AbstractVector || return nothing
        length(candidate) == degree || return nothing
        permutation = Vector{Int}(undef, degree)
        inverse = zeros(Int, degree)
        for point in 1:degree
            image = candidate[point]
            image isa Integer || return nothing
            image_int = try
                Int(image)
            catch exception
                if exception isa InexactError || exception isa OverflowError
                    return nothing
                end
                rethrow()
            end
            1 <= image_int <= degree || return nothing
            inverse[image_int] == 0 || return nothing
            permutation[point] = image_int
            inverse[image_int] = point
        end
        generators[generator] = permutation
        inverse_generators[generator] = inverse
    end
    return degree, generators, inverse_generators
end

function _trace_permutation_word(
    generators::Vector{Vector{Int}},
    inverse_generators::Vector{Vector{Int}},
    start::Int,
    word::Word,
)::Int
    current = start
    for letter in word
        permutation = letter > 0 ? generators[letter] : inverse_generators[-letter]
        current = permutation[current]
    end
    return current
end

function _permutation_action_is_transitive(
    generators::Vector{Vector{Int}},
    inverse_generators::Vector{Vector{Int}},
    degree::Int,
)::Bool
    reached = falses(degree)
    queue = Vector{Int}(undef, degree)
    queue[1] = 1
    reached[1] = true
    queued = 1
    position = 1

    while position <= queued
        point = queue[position]
        position += 1
        for family in (generators, inverse_generators)
            for permutation in family
                image = permutation[point]
                if !reached[image]
                    reached[image] = true
                    queued += 1
                    queue[queued] = image
                end
            end
        end
    end
    return queued == degree
end

"""
    verify_generator_permutation_action(permutations, problem)::Bool
    verify_generator_permutation_action(result, problem)::Bool

Directly verify a pure Julia generator-permutation action. The verifier checks
permutation structure, index bounds, relators, transitivity, required words,
and excluded fixed points without using partial-table propagation.
"""
function verify_generator_permutation_action(
    permutations::AbstractVector,
    problem::SearchProblem,
)::Bool
    copied = _copy_permutation_action(permutations, problem.presentation.ngens)
    copied === nothing && return false
    degree, generators, inverse_generators = copied

    degree <= problem.max_index || return false
    problem.exact_index === nothing || degree == problem.exact_index || return false
    problem.impossible && return false

    for relator in problem.presentation.relators
        for point in 1:degree
            _trace_permutation_word(
                generators,
                inverse_generators,
                point,
                relator,
            ) == point || return false
        end
    end

    _permutation_action_is_transitive(
        generators,
        inverse_generators,
        degree,
    ) || return false

    for word in problem.required_words
        _trace_permutation_word(generators, inverse_generators, 1, word) == 1 ||
            return false
    end
    for word in problem.excluded_words
        for point in 1:degree
            _trace_permutation_word(generators, inverse_generators, point, word) !=
            point || return false
        end
    end
    return true
end

function verify_generator_permutation_action(
    result::LowIndexTableClass,
    problem::SearchProblem,
)::Bool
    subgroup_index(result) <= problem.max_index || return false
    problem.exact_index === nothing ||
        subgroup_index(result) == problem.exact_index || return false
    return verify_generator_permutation_action(
        generator_permutation_vectors(result),
        problem,
    )
end
