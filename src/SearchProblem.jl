struct _NormalizedSearchProblem end

"""
    SearchProblem(presentation, max_index; exact_index=nothing,
                  required_words=Word[], excluded_words=Word[])

Describe a low-index table problem using only pure Julia data. Constraint words
are copied, validated, freely reduced, and deduplicated. Required identity
words are discarded; an excluded identity word sets `impossible = true`.
"""
struct SearchProblem
    presentation::PresentationData
    max_index::Int
    exact_index::Union{Nothing,Int}
    required_words::Vector{Word}
    excluded_words::Vector{Word}
    impossible::Bool

    function SearchProblem(
        presentation::PresentationData,
        max_index::Int,
        exact_index::Union{Nothing,Int},
        required_words::Vector{Word},
        excluded_words::Vector{Word},
        impossible::Bool,
        ::_NormalizedSearchProblem,
    )
        return new(
            presentation,
            max_index,
            exact_index,
            required_words,
            excluded_words,
            impossible,
        )
    end
end

function _copy_constraint_word(word, kind::Symbol, word_index::Int)::Word
    word isa AbstractVector ||
        throw(ArgumentError("$kind word $word_index must be an AbstractVector"))

    copied = Word()
    sizehint!(copied, length(word))
    for (letter_index, letter) in enumerate(word)
        letter isa Integer || throw(
            ArgumentError(
                "letter $letter_index of $kind word $word_index must be an Integer",
            ),
        )
        push!(copied, _letter_as_int(letter))
    end
    return copied
end

function _normalize_constraint_words(
    words,
    presentation::PresentationData,
    kind::Symbol,
)
    words isa AbstractVector ||
        throw(ArgumentError("$kind words must be an AbstractVector"))

    normalized_words = Word[]
    contains_identity = false
    for (word_index, word) in enumerate(words)
        copied = _copy_constraint_word(word, kind, word_index)
        validate_word(copied, presentation.ngens)
        normalized = free_reduce(copied)

        if isempty(normalized)
            contains_identity = true
            continue
        end
        if !any(existing == normalized for existing in normalized_words)
            push!(normalized_words, normalized)
        end
    end
    return normalized_words, contains_identity
end

function SearchProblem(
    presentation::PresentationData,
    max_index::Integer;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
)
    maximum_index = _normalize_search_max_index(max_index)
    _normalize_search_generator_count(presentation.ngens)

    normalized_exact_index = if exact_index === nothing
        nothing
    else
        exact_index isa Integer && !(exact_index isa Bool) ||
            throw(ArgumentError("exact index must be an Integer or nothing"))
        value = _integer_count_as_int(exact_index, "exact index")
        1 <= value <= maximum_index || throw(
            ArgumentError("exact index must lie between 1 and maximum index"),
        )
        value
    end

    normalized_required, _ =
        _normalize_constraint_words(required_words, presentation, :required)
    normalized_excluded, excluded_contains_identity =
        _normalize_constraint_words(excluded_words, presentation, :excluded)

    return SearchProblem(
        presentation,
        maximum_index,
        normalized_exact_index,
        normalized_required,
        normalized_excluded,
        excluded_contains_identity,
        _NormalizedSearchProblem(),
    )
end

"""Search-owned column-number form of already validated presentation words."""
struct CompiledSearchWords
    relators::Vector{Vector{Int}}
    required::Vector{Vector{Int}}
    excluded::Vector{Vector{Int}}
end

function _compile_word_columns(word::Word)::Vector{Int}
    columns = Vector{Int}(undef, length(word))
    @inbounds for index in eachindex(word)
        letter = word[index]
        columns[index] = letter > 0 ? 2 * letter - 1 : -2 * letter
    end
    return columns
end

function CompiledSearchWords(problem::SearchProblem)
    return CompiledSearchWords(
        _compile_word_columns.(problem.presentation.relators),
        _compile_word_columns.(problem.required_words),
        _compile_word_columns.(problem.excluded_words),
    )
end
