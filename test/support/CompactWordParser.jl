module CompactWordParser

export expand_compact_expression

function _power_suffix(text::String, position::Int)
    position > lastindex(text) && return 1, position, false
    text[position] == '^' || return 1, position, false
    position = nextind(text, position)

    sign = 1
    if position <= lastindex(text) && text[position] == '-'
        sign = -1
        position = nextind(text, position)
    end
    position <= lastindex(text) && isdigit(text[position]) ||
        error("missing exponent in compact test expression")

    exponent = 0
    while position <= lastindex(text) && isdigit(text[position])
        exponent = 10 * exponent + Int(text[position]) - Int('0')
        position = nextind(text, position)
    end
    exponent > 0 || error("zero exponent in compact test expression")
    return sign * exponent, position, true
end

function _name_at(
    text::String,
    names::AbstractVector{<:AbstractString},
    position::Int,
)
    suffix = SubString(text, position)
    best_generator = 0
    best_length = 0
    for generator in eachindex(names)
        name = names[generator]
        startswith(suffix, name) || continue
        name_length = length(name)
        if name_length > best_length
            best_generator = generator
            best_length = name_length
        end
    end
    best_generator != 0 || error("unknown generator in compact test expression")
    return best_generator, nextind(text, position, best_length)
end

function _product(
    text::String,
    names::AbstractVector{<:AbstractString},
    position::Int,
)
    result = Int[]
    while position <= lastindex(text) && text[position] != ')'
        factor = Int[]
        if text[position] == '('
            position = nextind(text, position)
            factor, position = _product(text, names, position)
            position <= lastindex(text) && text[position] == ')' ||
                error("unclosed parenthesis in compact test expression")
            position = nextind(text, position)
            exponent, position, has_power = _power_suffix(text, position)
            has_power && exponent > 1 ||
                error("parenthesized factor must have a positive power")
            factor = repeat(factor, exponent)
        else
            generator, position = _name_at(text, names, position)
            exponent, position, _ = _power_suffix(text, position)
            letter = exponent > 0 ? generator : -generator
            factor = fill(letter, abs(exponent))
        end
        append!(result, factor)

        position > lastindex(text) && break
        text[position] == ')' && break
        text[position] == '*' ||
            error("missing product separator in compact test expression")
        position = nextind(text, position)
    end
    return result, position
end

"""
    expand_compact_expression(text, names)::Vector{Int}

Test-only parser for the expression grammar emitted by `word_to_string`.
It deliberately performs no group reduction: expansion must reproduce the
original signed-integer word letter for letter.
"""
function expand_compact_expression(
    text::String,
    names::AbstractVector{<:AbstractString},
)::Vector{Int}
    text == "1" && return Int[]
    word, position = _product(text, names, firstindex(text))
    position > lastindex(text) ||
        error("trailing input in compact test expression")
    return word
end

end
