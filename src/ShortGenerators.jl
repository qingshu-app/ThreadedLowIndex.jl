function _trim_cyclically_reduced_owned!(reduced::Word)::Word
    first_index = 1
    last_index = length(reduced)
    while first_index < last_index && reduced[first_index] == -reduced[last_index]
        first_index += 1
        last_index -= 1
    end
    first_index == 1 && last_index == length(reduced) && return reduced
    if first_index > last_index
        resize!(reduced, 0)
        return reduced
    end

    new_length = last_index - first_index + 1
    first_index > 1 && copyto!(reduced, 1, reduced, first_index, new_length)
    resize!(reduced, new_length)
    return reduced
end

function _cyclic_reduce(word::Word)::Word
    return _trim_cyclically_reduced_owned!(free_reduce(word))
end

function _schreier_presentation(
    presentation::PresentationData,
    result::LowIndexTableClass,
)
    table = result.table
    number_of_generators(result) == presentation.ngens || throw(
        DimensionMismatch(
            "the table class has $(number_of_generators(result)) generators, " *
            "but the presentation has $(presentation.ngens)",
        ),
    )
    representatives = coset_representatives(result)
    row_count = subgroup_index(result)
    symbol = zeros(Int, row_count, presentation.ngens)
    ambient_words = Word[]

    for row in 1:row_count
        for generator in 1:presentation.ngens
            @inbounds target = Int(table[row, 2 * generator - 1])
            ambient = _schreier_word(
                representatives[row],
                generator,
                representatives[target],
            )
            isempty(ambient) && continue
            push!(ambient_words, ambient)
            symbol[row, generator] = length(ambient_words)
        end
    end

    relators = Word[]
    relator_capacity = _checked_int_mul(
        row_count,
        length(presentation.relators),
        "Schreier relator capacity",
    )
    sizehint!(relators, _bounded_sizehint(relator_capacity))
    for start_row in 1:row_count
        for original_relator in presentation.relators
            rewritten = Word()
            current = start_row
            for letter in original_relator
                generator = abs(letter)
                if letter > 0
                    edge_symbol = symbol[current, generator]
                    edge_symbol != 0 && push!(rewritten, edge_symbol)
                    current = Int(table[current, col(generator)])
                else
                    current = Int(table[current, col(-generator)])
                    edge_symbol = symbol[current, generator]
                    edge_symbol != 0 && push!(rewritten, -edge_symbol)
                end
            end
            current == start_row || error("a presentation relator does not close in the table")
            rewritten = _cyclic_reduce(rewritten)
            isempty(rewritten) || push!(relators, rewritten)
        end
    end
    return ambient_words, relators
end

function _substitute_generator(
    relator::Word,
    generator::Int,
    replacement::Word,
    replacement_inverse::Word,
)::Word
    result = Word()
    sizehint!(result, length(relator))
    for letter in relator
        if letter == generator
            _append_reduced!(result, replacement)
        elseif letter == -generator
            _append_reduced!(result, replacement_inverse)
        else
            if !isempty(result) && result[end] == -letter
                pop!(result)
            else
                push!(result, letter)
            end
        end
    end
    return _trim_cyclically_reduced_owned!(result)
end


function _substitute_generator(
    relator::Word,
    generator::Int,
    replacement::Word,
)::Word
    return _substitute_generator(
        relator,
        generator,
        replacement,
        inverse_word(replacement),
    )
end

function _single_occurrence(relator::Word, generator::Int)::Int
    position = 0
    for index in eachindex(relator)
        abs(relator[index]) == generator || continue
        position == 0 || return 0
        position = index
    end
    return position
end

function _elimination_replacement(relator::Word, position::Int)::Word
    rest = Word()
    sizehint!(rest, length(relator) - 1)
    if position < length(relator)
        for index in (position + 1):length(relator)
            push!(rest, relator[index])
        end
    end
    if position > 1
        for index in 1:(position - 1)
            push!(rest, relator[index])
        end
    end
    return relator[position] > 0 ? inverse_word(rest) : rest
end

function _tietze_eliminate_generators(
    ambient_words::Vector{Word},
    initial_relators::Vector{Word},
)::Vector{Word}
    relators = copy(initial_relators)
    active = trues(length(ambient_words))

    while true
        best_generator = 0
        best_relator = 0
        best_position = 0
        best_score = nothing

        for (relator_index, relator) in pairs(relators)
            for generator in eachindex(active)
                active[generator] || continue
                position = _single_occurrence(relator, generator)
                position == 0 && continue
                score = (
                    -length(ambient_words[generator]),
                    length(relator) - 1,
                    length(relator),
                    generator,
                    relator_index,
                )
                if best_score === nothing || score < best_score
                    best_score = score
                    best_generator = generator
                    best_relator = relator_index
                    best_position = position
                end
            end
        end

        best_generator == 0 && break
        replacement = _elimination_replacement(
            relators[best_relator],
            best_position,
        )
        replacement_inverse = inverse_word(replacement)
        deleteat!(relators, best_relator)
        active[best_generator] = false

        write_index = 1
        for read_index in eachindex(relators)
            rewritten = _substitute_generator(
                relators[read_index],
                best_generator,
                replacement,
                replacement_inverse,
            )
            isempty(rewritten) && continue
            relators[write_index] = rewritten
            write_index += 1
        end
        resize!(relators, write_index - 1)
    end

    return Word[copy(ambient_words[index]) for index in eachindex(active) if active[index]]
end

struct _ReducedProductCandidate
    left::Word
    left_inverse::Bool
    right::Word
    right_inverse::Bool
    cancellations::Int
    result_length::Int
end

@inline function _oriented_letter(
    word::Word,
    inverse::Bool,
    position::Int,
)::Int
    @inbounds return inverse ?
                     -word[length(word) - position + 1] : word[position]
end

@inline function _reduced_product_candidate(
    left::Word,
    left_inverse::Bool,
    right::Word,
    right_inverse::Bool,
)::_ReducedProductCandidate
    cancellations = 0
    maximum_cancellations = min(length(left), length(right))
    while cancellations < maximum_cancellations
        left_letter = _oriented_letter(
            left,
            left_inverse,
            length(left) - cancellations,
        )
        right_letter = _oriented_letter(
            right,
            right_inverse,
            cancellations + 1,
        )
        left_letter == -right_letter || break
        cancellations += 1
    end
    return _ReducedProductCandidate(
        left,
        left_inverse,
        right,
        right_inverse,
        cancellations,
        length(left) + length(right) - 2 * cancellations,
    )
end

@inline function _candidate_letter(
    candidate::_ReducedProductCandidate,
    position::Int,
)::Int
    left_length = length(candidate.left) - candidate.cancellations
    if position <= left_length
        return _oriented_letter(
            candidate.left,
            candidate.left_inverse,
            position,
        )
    end
    return _oriented_letter(
        candidate.right,
        candidate.right_inverse,
        candidate.cancellations + position - left_length,
    )
end

@inline function _lexcompare(
    left::_ReducedProductCandidate,
    right::Word,
)::Int
    shared_length = min(left.result_length, length(right))
    for position in 1:shared_length
        left_letter = _candidate_letter(left, position)
        @inbounds right_letter = right[position]
        left_letter == right_letter || return left_letter < right_letter ? -1 : 1
    end
    return left.result_length < length(right) ? -1 :
           left.result_length > length(right) ? 1 : 0
end

@inline _lexcompare(left::Word, right::_ReducedProductCandidate) =
    -_lexcompare(right, left)

@inline function _lexcompare(
    left::_ReducedProductCandidate,
    right::_ReducedProductCandidate,
)::Int
    shared_length = min(left.result_length, right.result_length)
    for position in 1:shared_length
        left_letter = _candidate_letter(left, position)
        right_letter = _candidate_letter(right, position)
        left_letter == right_letter || return left_letter < right_letter ? -1 : 1
    end
    return left.result_length < right.result_length ? -1 :
           left.result_length > right.result_length ? 1 : 0
end

function _replacement_candidate_lexless(
    current::Vector{Word},
    left_index::Int,
    left_replacement::_ReducedProductCandidate,
    right_index::Int,
    right_replacement::_ReducedProductCandidate,
)::Bool
    for index in eachindex(current)
        comparison = if index == left_index
            index == right_index ?
            _lexcompare(left_replacement, right_replacement) :
            _lexcompare(left_replacement, current[index])
        elseif index == right_index
            _lexcompare(current[index], right_replacement)
        else
            0
        end
        comparison == 0 || return comparison < 0
    end
    return false
end

function _materialize_candidate(
    candidate::_ReducedProductCandidate,
)::Word
    result = Vector{Int}(undef, candidate.result_length)
    left_length = length(candidate.left) - candidate.cancellations
    position = 1
    for source_position in 1:left_length
        @inbounds result[position] = _oriented_letter(
            candidate.left,
            candidate.left_inverse,
            source_position,
        )
        position += 1
    end
    for source_position in
        (candidate.cancellations + 1):length(candidate.right)
        @inbounds result[position] = _oriented_letter(
            candidate.right,
            candidate.right_inverse,
            source_position,
        )
        position += 1
    end
    position == candidate.result_length + 1 ||
        error("internal Nielsen candidate length mismatch")
    return result
end

function _length_summary(lengths::Vector{Int})
    total = 0
    maximum_length = 0
    second_maximum = 0
    maximum_count = 0
    for value in lengths
        total += value
        if value > maximum_length
            second_maximum = maximum_length
            maximum_length = value
            maximum_count = 1
        elseif value == maximum_length
            maximum_count += 1
        elseif value > second_maximum
            second_maximum = value
        end
    end
    return total, maximum_length, second_maximum, maximum_count
end

function _nielsen_shorten_words(
    initial::Vector{Word};
    max_rounds::Int=1_000,
)
    current = [free_reduce(word) for word in initial]

    for _ in 1:max_rounds
        lengths = length.(current)
        total_length, maximum_length, second_maximum, maximum_count =
            _length_summary(lengths)
        current_primary = (total_length, maximum_length)
        best_primary = current_primary
        best_index = 0
        best_candidate = nothing

        for index in eachindex(current)
            remaining_maximum = if lengths[index] == maximum_length &&
                                   maximum_count == 1
                second_maximum
            else
                maximum_length
            end
            for other_index in eachindex(current)
                index == other_index && continue
                for variant in 1:4
                    candidate = if variant == 1
                        _reduced_product_candidate(
                            current[index],
                            false,
                            current[other_index],
                            false,
                        )
                    elseif variant == 2
                        _reduced_product_candidate(
                            current[index],
                            false,
                            current[other_index],
                            true,
                        )
                    elseif variant == 3
                        _reduced_product_candidate(
                            current[other_index],
                            false,
                            current[index],
                            false,
                        )
                    else
                        _reduced_product_candidate(
                            current[other_index],
                            true,
                            current[index],
                            false,
                        )
                    end
                    replacement_length = candidate.result_length
                    proposal_primary = (
                        current_primary[1] - lengths[index] + replacement_length,
                        max(remaining_maximum, replacement_length),
                    )
                    if proposal_primary < current_primary &&
                       (
                           proposal_primary < best_primary ||
                           (
                               proposal_primary == best_primary &&
                               _replacement_candidate_lexless(
                                   current,
                                   index,
                                   candidate,
                                   best_index,
                                   best_candidate::_ReducedProductCandidate,
                               )
                           )
                       )
                        best_index = index
                        best_candidate = candidate
                        best_primary = proposal_primary
                    end
                end
            end
        end

        best_primary < current_primary || return current
        current[best_index] = _materialize_candidate(
            best_candidate::_ReducedProductCandidate,
        )
    end
    return current
end

"""
    purejulia_shortgens(presentation, class)::Vector{Word}

Return a short generating set for the subgroup represented by a complete
low-index table class. The result uses the package's signed-integer word
encoding in the original presentation generators.

The implementation is entirely Julia. It constructs a deterministic
Reidemeister--Schreier presentation, performs exact single-occurrence Tietze
generator eliminations, and applies invertible Nielsen shortening. The result
is heuristic rather than a proof of globally minimal word length.
"""
function purejulia_shortgens(
    presentation::PresentationData,
    result::LowIndexTableClass,
)::Vector{Word}
    ambient_words, relators = _schreier_presentation(presentation, result)
    reduced = _tietze_eliminate_generators(ambient_words, relators)
    return _nielsen_shorten_words(reduced)
end
