struct _NormalizedPresentationData end

"""
    PresentationData(ngens, relators, gen_names)

Construct a finite presentation from a nonnegative generator count, a vector
of signed-integer relator words, and one name per generator.

The constructor validates letters before reduction, freely reduces relators,
removes empty and exactly duplicated normalized relators, and copies all input
vectors so later caller mutation cannot change the stored presentation. It
does not perform Tietze transformations or add cyclic shifts.
"""
struct PresentationData
    ngens::Int
    relators::Vector{Word}
    gen_names::Vector{String}

    function PresentationData(
        ngens::Int,
        relators::Vector{Word},
        gen_names::Vector{String},
        ::_NormalizedPresentationData,
    )
        return new(ngens, relators, gen_names)
    end
end

function _copy_relator(relator, relator_index::Int)::Word
    relator isa AbstractVector ||
        throw(ArgumentError("relator $relator_index must be an AbstractVector"))

    copied = Word()
    sizehint!(copied, length(relator))
    for (letter_index, letter) in enumerate(relator)
        letter isa Integer || throw(
            ArgumentError(
                "letter $letter_index of relator $relator_index must be an Integer",
            ),
        )
        push!(copied, _letter_as_int(letter))
    end
    return copied
end

function PresentationData(
    ngens::Integer,
    relators::AbstractVector,
    gen_names::AbstractVector,
)
    generator_count = _integer_count_as_int(ngens, "number of generators")
    generator_count >= 0 ||
        throw(ArgumentError("number of generators must be nonnegative"))

    length(gen_names) == generator_count || throw(
        DimensionMismatch(
            "expected $generator_count generator names, got $(length(gen_names))",
        ),
    )

    copied_names = String[]
    sizehint!(copied_names, length(gen_names))
    for (name_index, name) in enumerate(gen_names)
        name isa AbstractString ||
            throw(ArgumentError("generator name $name_index must be a string"))
        push!(copied_names, String(name))
    end

    normalized_relators = Word[]
    for (relator_index, relator) in enumerate(relators)
        copied = _copy_relator(relator, relator_index)
        validate_word(copied, generator_count)
        normalized = free_reduce(copied)
        isempty(normalized) && continue

        if !any(existing == normalized for existing in normalized_relators)
            push!(normalized_relators, normalized)
        end
    end

    return PresentationData(
        generator_count,
        normalized_relators,
        copied_names,
        _NormalizedPresentationData(),
    )
end
