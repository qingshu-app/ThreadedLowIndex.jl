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

const _COMPACT_EXACT_WORD_LIMIT = 64
const _COMPACT_LONG_PERIOD_LIMIT = 16
const _COMPACT_OUTPUT_INITIAL_BYTES = 128 * 1024

const _COMPACT_LITERAL = UInt8(1)
const _COMPACT_CONCAT = UInt8(2)
const _COMPACT_POWER = UInt8(3)

struct _CompactPlan
    bytes::Int
    factors::UInt8
    kind::UInt8
    argument::UInt8
end

const _COMPACT_WRITE_INTERVAL = UInt8(1)
const _COMPACT_WRITE_STAR = UInt8(2)
const _COMPACT_WRITE_OPEN = UInt8(3)
const _COMPACT_WRITE_POWER_SUFFIX = UInt8(4)

struct _CompactWriteOp
    kind::UInt8
    first::UInt8
    second::UInt8
end

mutable struct _CompactOutputBuffer <: IO
    bytes::Vector{UInt8}
    position::Int
    maximum::Int
end

function _CompactOutputBuffer(maximum_bytes::Int)
    maximum_bytes >= 0 || throw(ArgumentError("output size must be nonnegative"))
    # A fixed first capacity avoids allocation cliffs for small long words.
    # It is independent of the input length and grows geometrically by 2x.
    bytes = Vector{UInt8}(undef, _COMPACT_OUTPUT_INITIAL_BYTES)
    return _CompactOutputBuffer(bytes, 0, maximum_bytes)
end

Base.isopen(::_CompactOutputBuffer) = true
Base.iswritable(::_CompactOutputBuffer) = true

function _ensure_compact_output_space!(
    io::_CompactOutputBuffer,
    additional::Int,
)
    required = _checked_int_add(
        io.position,
        additional,
        "formatted word length",
    )
    required <= io.maximum ||
        throw(AssertionError("compact output length exceeded expanded output"))
    if required > length(io.bytes)
        capacity = length(io.bytes)
        while capacity < required
            capacity = min(
                io.maximum,
                _checked_int_add(
                    capacity,
                    capacity,
                    "formatted word buffer capacity",
                ),
            )
        end
        resize!(io.bytes, capacity)
    end
    return nothing
end

@inline function Base.write(io::_CompactOutputBuffer, byte::UInt8)
    _ensure_compact_output_space!(io, 1)
    io.position += 1
    @inbounds io.bytes[io.position] = byte
    return 1
end

function Base.unsafe_write(
    io::_CompactOutputBuffer,
    source::Ptr{UInt8},
    count::UInt,
)::UInt
    count <= UInt(typemax(Int)) || throw(ArgumentError("write is too large"))
    amount = Int(count)
    _ensure_compact_output_space!(io, amount)
    bytes = io.bytes
    GC.@preserve bytes begin
        unsafe_copyto!(
            pointer(bytes, io.position + 1),
            source,
            amount,
        )
    end
    io.position += amount
    return count
end

function _compact_output_string(io::_CompactOutputBuffer)::String
    resize!(io.bytes, io.position)
    return String(io.bytes)
end

@inline function _format_length_add(left::Int, right::Int)::Int
    return _checked_int_add(left, right, "formatted word length")
end

@inline function _decimal_digit_count(value::Int)::Int
    value > 0 || throw(ArgumentError("decimal digit count requires a positive value"))
    count = 1
    while value >= 10
        value ÷= 10
        count += 1
    end
    return count
end

@inline function _word_letter(
    word::AbstractVector{<:Integer},
    index::Int,
)::Int
    # Every formatting entry point validates the complete word before calling
    # this internal accessor. Repeating `_letter_as_int` in every sizing and
    # writing pass only duplicates the same overflow and zero checks.
    return Int(@inbounds word[index])
end

@inline function _letter_output_bytes(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    index::Int,
)::Int
    letter = _word_letter(word, index)
    bytes = ncodeunits(@inbounds names[abs(letter)])
    return letter > 0 ? bytes : _format_length_add(bytes, 3)
end

@inline function _letter_power_output_bytes(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    index::Int,
    exponent::Int,
)::Int
    letter = _word_letter(word, index)
    bytes = ncodeunits(@inbounds names[abs(letter)])
    bytes = _format_length_add(bytes, letter > 0 ? 1 : 2)
    return _format_length_add(bytes, _decimal_digit_count(exponent))
end

function _expanded_range_output_bytes(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    first::Int,
    last::Int,
)::Int
    first <= last || return 0
    bytes = last - first
    for index in first:last
        bytes = _format_length_add(
            bytes,
            _letter_output_bytes(word, names, index),
        )
    end
    return bytes
end

@inline function _repeated_range_output_bytes(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    first::Int,
    period::Int,
    exponent::Int,
)::Int
    base_bytes = _expanded_range_output_bytes(
        word,
        names,
        first,
        first + period - 1,
    )
    repeated_bytes = _checked_int_mul(
        _format_length_add(base_bytes, 1),
        exponent,
        "formatted word length",
    )
    return repeated_bytes - 1
end

@inline function _write_letter!(
    io::IO,
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    index::Int,
)::Nothing
    letter = _word_letter(word, index)
    print(io, @inbounds names[abs(letter)])
    letter < 0 && print(io, "^-1")
    return nothing
end

@inline function _write_letter_power!(
    io::IO,
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    index::Int,
    exponent::Int,
)::Nothing
    letter = _word_letter(word, index)
    print(io, @inbounds names[abs(letter)])
    print(io, letter > 0 ? "^" : "^-", exponent)
    return nothing
end

function _write_expanded_range!(
    io::IO,
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    first::Int,
    last::Int;
    leading_separator::Bool=false,
)::Nothing
    wrote_factor = leading_separator
    for index in first:last
        wrote_factor && print(io, '*')
        _write_letter!(io, word, names, index)
        wrote_factor = true
    end
    return nothing
end

function _expanded_word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    expanded_bytes::Int,
)::String
    # The complete expanded output is necessarily materialized, so its exact
    # checked byte count is also the safest capacity: geometric growth at the
    # generic eager-sizehint cap otherwise creates a visible scaling cliff.
    io = IOBuffer(; sizehint=expanded_bytes)
    _write_expanded_range!(io, word, names, firstindex(word), lastindex(word))
    return String(take!(io))
end

@inline function _same_block(
    word::AbstractVector{<:Integer},
    left::Int,
    right::Int,
    length::Int,
)::Bool
    @inbounds for offset in 0:(length - 1)
        word[left + offset] == word[right + offset] || return false
    end
    return true
end

@inline function _first_tandem_repeat(
    word::AbstractVector{<:Integer},
    start::Int,
    last::Int,
    period_limit::Int,
)::Tuple{Int,Int,Int}
    maximum_period = min(period_limit, (last - start + 1) ÷ 2)
    maximum_period <= 64 || throw(
        AssertionError("compact period window exceeded its fixed bound"),
    )
    first_letter = @inbounds word[start]
    candidate_mask = UInt64(0)
    @inbounds @simd for period in 1:maximum_period
        candidate_mask |= ifelse(
            word[start + period] == first_letter,
            UInt64(1) << (period - 1),
            UInt64(0),
        )
    end
    candidate_mask == 0 && return 0, 0, start

    for period in 1:maximum_period
        candidate_mask & (UInt64(1) << (period - 1)) != 0 || continue
        if period == 1 ||
           _same_block(word, start + 1, start + period + 1, period - 1)
            exponent = 2
            next_block = start + 2 * period
            while next_block <= last - period + 1 &&
                  _same_block(word, start, next_block, period)
                exponent += 1
                next_block += period
            end
            return period, exponent, start + exponent * period - 1
        end
    end
    return 0, 0, start
end

# Return 0 for no repeat, 1 when left-to-right greedy powers are exact, and 2
# when overlapping or competing powers require interval dynamic programming.
function _short_compact_classification(
    word::AbstractVector{<:Integer},
    first::Int,
    length::Int,
)::UInt8
    last = first + length - 1
    cursor = first
    saw_repeat = false

    while cursor < last
        maximum_period = (last - cursor + 1) ÷ 2
        period, _, repeat_last = _first_tandem_repeat(
            word,
            cursor,
            last,
            maximum_period,
        )
        if period == 0
            cursor += 1
            continue
        end
        saw_repeat = true

        # A later period at the same start can cover a better factorization,
        # for example a^2*b*a^2*b -> (a^2*b)^2.
        for competing_period in (period + 1):maximum_period
            _same_block(
                word,
                cursor,
                cursor + competing_period,
                competing_period,
            ) && return UInt8(2)
        end

        # A power beginning inside the greedy interval competes with it.  If
        # no such interval exists, greedy factors are disjoint and additive.
        for competing_start in (cursor + 1):min(repeat_last, last - 1)
            competing_period, _, _ = _first_tandem_repeat(
                word,
                competing_start,
                last,
                (last - competing_start + 1) ÷ 2,
            )
            competing_period != 0 && return UInt8(2)
        end
        cursor = repeat_last + 1
    end
    return saw_repeat ? UInt8(1) : UInt8(0)
end

@inline _compact_plan_index(first::Int, last::Int, length::Int) =
    (first - 1) * length + last

@inline _compact_lcp_index(first::Int, second::Int, stride::Int) =
    (first - 1) * stride + second

@inline function _compact_kind_rank(kind::UInt8)::UInt8
    kind == _COMPACT_POWER && return UInt8(0)
    kind == _COMPACT_CONCAT && return UInt8(1)
    return UInt8(2)
end

@inline function _compact_plan_is_better(
    candidate::_CompactPlan,
    current::_CompactPlan,
    interval_length::Int,
)::Bool
    candidate.bytes != current.bytes && return candidate.bytes < current.bytes
    candidate.factors != current.factors &&
        return candidate.factors < current.factors

    candidate_rank = _compact_kind_rank(candidate.kind)
    current_rank = _compact_kind_rank(current.kind)
    candidate_rank != current_rank && return candidate_rank < current_rank

    if candidate.kind == _COMPACT_POWER
        candidate_period = Int(candidate.argument)
        current_period = Int(current.argument)
        candidate_exponent = interval_length ÷ candidate_period
        current_exponent = interval_length ÷ current_period
        candidate_exponent != current_exponent &&
            return candidate_exponent > current_exponent
        return candidate_period < current_period
    elseif candidate.kind == _COMPACT_CONCAT
        return candidate.argument > current.argument
    end
    return false
end

function _build_compact_plans(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    offset::Int,
    length::Int,
)::Vector{_CompactPlan}
    1 <= length <= _COMPACT_EXACT_WORD_LIMIT || throw(
        ArgumentError(
            "exact compact formatting length must be between 1 and " *
            "$_COMPACT_EXACT_WORD_LIMIT",
        ),
    )

    stride = length
    lcp = zeros(UInt8, stride * stride)
    for first in length:-1:1
        first_index = offset + first
        for second in length:-1:(first + 1)
            second_index = offset + second
            if @inbounds word[first_index] == word[second_index]
                next_value = if first < length && second < length
                    @inbounds lcp[_compact_lcp_index(
                        first + 1,
                        second + 1,
                        stride,
                    )]
                else
                    UInt8(0)
                end
                @inbounds lcp[_compact_lcp_index(first, second, stride)] =
                    next_value + UInt8(1)
            end
        end
    end

    plans = Vector{_CompactPlan}(undef, length * length)
    for local_index in 1:length
        absolute_index = offset + local_index
        bytes = _letter_output_bytes(word, names, absolute_index)
        @inbounds plans[_compact_plan_index(
            local_index,
            local_index,
            length,
        )] = _CompactPlan(bytes, UInt8(1), _COMPACT_LITERAL, UInt8(0))
    end

    for interval_length in 2:length
        for first in 1:(length - interval_length + 1)
            last = first + interval_length - 1
            best = _CompactPlan(
                typemax(Int),
                typemax(UInt8),
                _COMPACT_CONCAT,
                UInt8(1),
            )

            for left_length in 1:(interval_length - 1)
                split = first + left_length - 1
                left = @inbounds plans[_compact_plan_index(first, split, length)]
                right = @inbounds plans[_compact_plan_index(
                    split + 1,
                    last,
                    length,
                )]
                bytes = left.bytes + 1 + right.bytes
                factors = UInt8(Int(left.factors) + Int(right.factors))
                candidate = _CompactPlan(
                    bytes,
                    factors,
                    _COMPACT_CONCAT,
                    UInt8(left_length),
                )
                _compact_plan_is_better(candidate, best, interval_length) &&
                    (best = candidate)
            end

            for period in 1:(interval_length ÷ 2)
                interval_length % period == 0 || continue
                common = @inbounds lcp[_compact_lcp_index(
                    first,
                    first + period,
                    stride,
                )]
                Int(common) >= interval_length - period || continue

                exponent = interval_length ÷ period
                bytes = if period == 1
                    _letter_power_output_bytes(
                        word,
                        names,
                        offset + first,
                        exponent,
                    )
                else
                    base = @inbounds plans[_compact_plan_index(
                        first,
                        first + period - 1,
                        length,
                    )]
                    base.bytes + 3 + _decimal_digit_count(exponent)
                end
                candidate = _CompactPlan(
                    bytes,
                    UInt8(1),
                    _COMPACT_POWER,
                    UInt8(period),
                )
                _compact_plan_is_better(candidate, best, interval_length) &&
                    (best = candidate)
            end

            @inbounds plans[_compact_plan_index(first, last, length)] = best
        end
    end
    return plans
end

function _write_compact_plan!(
    io::IO,
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    offset::Int,
    length::Int,
    plans::Vector{_CompactPlan},
)::Nothing
    stack = _CompactWriteOp[
        _CompactWriteOp(
            _COMPACT_WRITE_INTERVAL,
            UInt8(1),
            UInt8(length),
        ),
    ]
    sizehint!(stack, 3 * length)

    while !isempty(stack)
        operation = pop!(stack)
        if operation.kind == _COMPACT_WRITE_STAR
            print(io, '*')
        elseif operation.kind == _COMPACT_WRITE_OPEN
            print(io, '(')
        elseif operation.kind == _COMPACT_WRITE_POWER_SUFFIX
            print(io, ")^", Int(operation.first))
        else
            first = Int(operation.first)
            last = Int(operation.second)
            interval_length = last - first + 1
            plan = @inbounds plans[_compact_plan_index(first, last, length)]
            if plan.kind == _COMPACT_LITERAL
                _write_letter!(io, word, names, offset + first)
            elseif plan.kind == _COMPACT_CONCAT
                split = first + Int(plan.argument) - 1
                push!(
                    stack,
                    _CompactWriteOp(
                        _COMPACT_WRITE_INTERVAL,
                        UInt8(split + 1),
                        UInt8(last),
                    ),
                )
                push!(stack, _CompactWriteOp(_COMPACT_WRITE_STAR, 0x00, 0x00))
                push!(
                    stack,
                    _CompactWriteOp(
                        _COMPACT_WRITE_INTERVAL,
                        UInt8(first),
                        UInt8(split),
                    ),
                )
            else
                period = Int(plan.argument)
                exponent = interval_length ÷ period
                if period == 1
                    _write_letter_power!(
                        io,
                        word,
                        names,
                        offset + first,
                        exponent,
                    )
                else
                    push!(
                        stack,
                        _CompactWriteOp(
                            _COMPACT_WRITE_POWER_SUFFIX,
                            UInt8(exponent),
                            0x00,
                        ),
                    )
                    push!(
                        stack,
                        _CompactWriteOp(
                            _COMPACT_WRITE_INTERVAL,
                            UInt8(first),
                            UInt8(first + period - 1),
                        ),
                    )
                    push!(stack, _CompactWriteOp(_COMPACT_WRITE_OPEN, 0x00, 0x00))
                end
            end
        end
    end
    return nothing
end

function _exact_compact_word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    expanded_bytes::Int,
)::String
    length = Base.length(word)
    plans = _build_compact_plans(word, names, firstindex(word) - 1, length)
    root = @inbounds plans[_compact_plan_index(1, length, length)]
    root.bytes <= expanded_bytes ||
        return _expanded_word_to_string(word, names, expanded_bytes)

    io = IOBuffer(; sizehint=_bounded_sizehint(root.bytes))
    _write_compact_plan!(
        io,
        word,
        names,
        firstindex(word) - 1,
        length,
        plans,
    )
    return String(take!(io))
end

function _simple_compact_word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    expanded_bytes::Int,
)::String
    first = firstindex(word)
    last = lastindex(word)
    io = IOBuffer(; sizehint=_bounded_sizehint(expanded_bytes))
    wrote_factor = false
    cursor = first

    while cursor <= last
        period, exponent, repeat_last = _first_tandem_repeat(
            word,
            cursor,
            last,
            (last - cursor + 1) ÷ 2,
        )
        if period == 0
            wrote_factor && print(io, '*')
            _write_letter!(io, word, names, cursor)
            wrote_factor = true
            cursor += 1
            continue
        end

        expanded_segment_bytes = _expanded_range_output_bytes(
            word,
            names,
            cursor,
            repeat_last,
        )
        compact_segment_bytes = if period == 1
            _letter_power_output_bytes(word, names, cursor, exponent)
        else
            base_bytes = _expanded_range_output_bytes(
                word,
                names,
                cursor,
                cursor + period - 1,
            )
            _format_length_add(
                _format_length_add(base_bytes, 3),
                _decimal_digit_count(exponent),
            )
        end

        if compact_segment_bytes <= expanded_segment_bytes
            wrote_factor && print(io, '*')
            if period == 1
                _write_letter_power!(io, word, names, cursor, exponent)
            else
                print(io, '(')
                _write_expanded_range!(
                    io,
                    word,
                    names,
                    cursor,
                    cursor + period - 1,
                )
                print(io, ")^", exponent)
            end
            wrote_factor = true
        else
            _write_expanded_range!(
                io,
                word,
                names,
                cursor,
                repeat_last;
                leading_separator=wrote_factor,
            )
            wrote_factor = true
        end
        cursor = repeat_last + 1
    end
    return String(take!(io))
end

function _long_compact_word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
)::String
    first = firstindex(word)
    last = lastindex(word)
    io = _CompactOutputBuffer(typemax(Int))
    expanded_bytes = 0
    wrote_factor = false
    cursor = first

    while cursor <= last
        period, exponent, segment_last = _first_tandem_repeat(
            word,
            cursor,
            last,
            _COMPACT_LONG_PERIOD_LIMIT,
        )
        expanded_segment_bytes = if period == 0
            _letter_output_bytes(word, names, cursor)
        else
            _repeated_range_output_bytes(
                word,
                names,
                cursor,
                period,
                exponent,
            )
        end
        wrote_factor &&
            (expanded_bytes = _format_length_add(expanded_bytes, 1))
        expanded_bytes =
            _format_length_add(expanded_bytes, expanded_segment_bytes)

        if period == 0
            wrote_factor && print(io, '*')
            _write_letter!(io, word, names, cursor)
            wrote_factor = true
            cursor += 1
            continue
        end
        plans = period == 1 ? _CompactPlan[] :
                _build_compact_plans(word, names, cursor - 1, period)
        compact_segment_bytes = if period == 1
            _letter_power_output_bytes(word, names, cursor, exponent)
        else
            base = @inbounds plans[_compact_plan_index(1, period, period)]
            _format_length_add(
                _format_length_add(base.bytes, 3),
                _decimal_digit_count(exponent),
            )
        end

        if compact_segment_bytes <= expanded_segment_bytes
            wrote_factor && print(io, '*')
            if period == 1
                _write_letter_power!(io, word, names, cursor, exponent)
            else
                print(io, '(')
                _write_compact_plan!(
                    io,
                    word,
                    names,
                    cursor - 1,
                    period,
                    plans,
                )
                print(io, ")^", exponent)
            end
            wrote_factor = true
        else
            _write_expanded_range!(
                io,
                word,
                names,
                cursor,
                segment_last;
                leading_separator=wrote_factor,
            )
            wrote_factor = true
        end
        cursor = segment_last + 1
    end
    result = _compact_output_string(io)
    ncodeunits(result) <= expanded_bytes ||
        throw(AssertionError("compact output length exceeded expanded output"))
    return result
end

"""
    word_to_string(word, names; compact=true)::String

Format a word using generator `names`, powers for repeated contiguous
subwords, `^-1` for inverse letters, `*` between factors, and `1` for the
empty word. Set `compact=false` to retain the fully expanded letter-by-letter
format. Letter indices are validated against the number of names.

For words of length at most 64, compact rendering is exact and uses bounded
interval dynamic programming. Longer words use a single left-to-right scan
with candidate periods `1:16`; repeated bases longer than 16 may remain
expanded. Formatting never changes or reduces the input integer word.
"""
function word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
    ;
    compact::Bool=true,
)::String
    validate_word(word, length(names))
    isempty(word) && return "1"
    word_length = Base.length(word)
    if compact && word_length > _COMPACT_EXACT_WORD_LIMIT
        return _long_compact_word_to_string(word, names)
    end
    expanded_bytes = _expanded_range_output_bytes(
        word,
        names,
        firstindex(word),
        lastindex(word),
    )
    compact || return _expanded_word_to_string(word, names, expanded_bytes)

    if word_length <= _COMPACT_EXACT_WORD_LIMIT
        classification = _short_compact_classification(
            word,
            firstindex(word),
            word_length,
        )
        classification == UInt8(0) &&
            return _expanded_word_to_string(word, names, expanded_bytes)
        classification == UInt8(1) &&
            return _simple_compact_word_to_string(
                word,
                names,
                expanded_bytes,
            )
        return _exact_compact_word_to_string(word, names, expanded_bytes)
    end
    throw(AssertionError("unreachable word-formatting dispatch"))
end
