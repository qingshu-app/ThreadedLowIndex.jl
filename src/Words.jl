"""
    Letter

A signed generator index. Positive values denote generators and negative
values their inverses; zero is never a valid letter.
"""
const Letter = Int

"""
    Word

A word represented from left to right as a mutable vector of signed generator
indices.
"""
const Word = Vector{Letter}

# Capacity hints are only performance hints. Capping them prevents a malformed
# or accidentally huge count from forcing a large eager allocation before the
# corresponding work has actually been produced.
const _MAX_EAGER_SIZEHINT = 1_000_000

@inline _bounded_sizehint(count::Int)::Int = min(count, _MAX_EAGER_SIZEHINT)

function _integer_as_int(value::Integer, description::AbstractString)::Int
    try
        return Int(value)
    catch exception
        if exception isa InexactError || exception isa OverflowError
            throw(ArgumentError("$description must fit in Int"))
        end
        rethrow()
    end
end

function _integer_count_as_int(value::Integer, description::AbstractString)::Int
    value isa Bool && throw(ArgumentError("$description must be an integer count"))
    return _integer_as_int(value, description)
end

function _checked_int_add(
    left::Int,
    right::Int,
    description::AbstractString,
)::Int
    try
        return Base.checked_add(left, right)
    catch exception
        exception isa OverflowError || rethrow()
        throw(ArgumentError("$description is too large to fit in Int"))
    end
end

function _checked_int_mul(
    left::Int,
    right::Int,
    description::AbstractString,
)::Int
    try
        return Base.checked_mul(left, right)
    catch exception
        exception isa OverflowError || rethrow()
        throw(ArgumentError("$description is too large to fit in Int"))
    end
end

function _letter_as_int(letter::Integer)::Int
    letter isa Bool && throw(ArgumentError("a word letter must be a signed integer"))
    value = _integer_as_int(letter, "letter")
    value == 0 && throw(ArgumentError("a word letter must be nonzero"))
    value == typemin(Int) &&
        throw(ArgumentError("a word letter and its inverse must both fit in Int"))
    return value
end

"""
    inverse_letter(letter::Integer)::Int

Return the inverse signed generator letter. Throw `ArgumentError` for zero or
for an integer that cannot be represented together with its inverse as `Int`.
"""
function inverse_letter(letter::Integer)::Int
    return -_letter_as_int(letter)
end

"""
    inverse_word(word::AbstractVector{<:Integer})::Word

Return a new word obtained by reversing `word` and inverting every letter. The
input is not modified.
"""
function inverse_word(word::AbstractVector{<:Integer})::Word
    result = Word()
    sizehint!(result, length(word))
    for letter in Iterators.reverse(word)
        push!(result, inverse_letter(letter))
    end
    return result
end

@inline function _append_reduced_letter!(reduced::Word, letter::Int)
    if !isempty(reduced) && reduced[end] == -letter
        pop!(reduced)
    else
        push!(reduced, letter)
    end
    return reduced
end

# `reduced` remains freely reduced after every appended input letter.
function _append_reduced!(reduced::Word, word::AbstractVector{<:Integer})::Word
    for raw_letter in word
        letter = _letter_as_int(raw_letter)
        _append_reduced_letter!(reduced, letter)
    end
    return reduced
end

"""
    free_reduce(word::AbstractVector{<:Integer})::Word

Return a freely reduced copy of `word`, cancelling adjacent inverse pairs until
none remain. The input is not modified.
"""
function free_reduce(word::AbstractVector{<:Integer})::Word
    result = Word()
    sizehint!(result, length(word))
    return _append_reduced!(result, word)
end

"""
    multiply_words(left, right)::Word

Concatenate two signed-integer words and return their freely reduced product.
Neither input is modified.
"""
function multiply_words(
    left::AbstractVector{<:Integer},
    right::AbstractVector{<:Integer},
)::Word
    result = free_reduce(left)
    sizehint!(result, length(result) + length(right))
    return _append_reduced!(result, right)
end

"""
    validate_word(word, ngens)::Nothing

Validate that `ngens` is a nonnegative `Int`-sized generator count and every
letter in `word` is nonzero with absolute generator index at most `ngens`.
Throw `ArgumentError` on invalid input and return `nothing` otherwise.
"""
function validate_word(
    word::AbstractVector{<:Integer},
    ngens::Integer,
)::Nothing
    generator_count = _integer_count_as_int(ngens, "number of generators")
    generator_count >= 0 ||
        throw(ArgumentError("number of generators must be nonnegative"))

    for raw_letter in word
        letter = _letter_as_int(raw_letter)
        if letter > generator_count || letter < -generator_count
            throw(
                ArgumentError(
                    "letter $letter is outside the valid generator range " *
                    "±1:±$generator_count",
                ),
            )
        end
    end
    return nothing
end

"""
    word_to_string(word, names)::String

Format a word using generator `names`, `^-1` for inverse letters, `*` between
letters, and `1` for the empty word. Letter indices are validated against the
number of names.
"""
function word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
)::String
    validate_word(word, length(names))
    isempty(word) && return "1"

    factors = String[]
    sizehint!(factors, length(word))
    for raw_letter in word
        letter = _letter_as_int(raw_letter)
        name = String(names[abs(letter)])
        push!(factors, letter > 0 ? name : name * "^-1")
    end
    return join(factors, "*")
end
