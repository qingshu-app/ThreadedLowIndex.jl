"""
    EquationScanStatus

Classification returned by [`scan_equation`](@ref): satisfied, forced by one
remaining gap, unresolved with at least two gaps, or contradictory.
"""
@enum EquationScanStatus::UInt8 begin
    EquationSatisfied
    EquationForced
    EquationUnresolved
    EquationContradiction
end

struct _ValidatedEquationScanResult end

"""
    EquationScanResult

Result of scanning `start^word = target`. For `EquationForced`, `row`,
`letter`, and `target` describe the required existing-row assignment. For all
other statuses those fields are the invalid sentinel values `(0, 0, 0)`.
"""
struct EquationScanResult
    status::EquationScanStatus
    row::Int32
    letter::Int
    target::Int32

    function EquationScanResult(
        status::EquationScanStatus,
        row::Int32,
        letter::Int,
        target::Int32,
        ::_ValidatedEquationScanResult,
    )
        return new(status, row, letter, target)
    end
end

function _equation_scan_result(status::EquationScanStatus)::EquationScanResult
    status == EquationForced &&
        throw(ArgumentError("forced equation results require assignment fields"))
    return EquationScanResult(status, Int32(0), 0, Int32(0), _ValidatedEquationScanResult())
end

function _forced_equation_result(
    row::Int,
    letter::Int,
    target::Int,
)::EquationScanResult
    return EquationScanResult(
        EquationForced,
        Coset(row),
        letter,
        Coset(target),
        _ValidatedEquationScanResult(),
    )
end

"""
    scan_equation(state, start, word, target)::EquationScanResult

Scan the equation `start^word = target` from the known prefix and backward from
the known suffix. A single remaining gap yields an assignment connecting
existing rows; this function never mutates the table or creates a row.
"""
function scan_equation(
    state::SearchState,
    start::Integer,
    word::AbstractVector{<:Integer},
    target::Integer,
)::EquationScanResult
    start_row = _active_row(state, start, "start row")
    target_row = _active_row(state, target, "target row")
    validate_word(word, size(state.table, 2) ÷ 2)
    columns = Vector{Int}(undef, length(word))
    for index in eachindex(word)
        columns[index] = col(word[index])
    end
    return _scan_equation_columns(state, start_row, columns, target_row)
end

@inline function _scan_equation_columns(
    state::SearchState,
    start_row::Int,
    columns::Vector{Int},
    target_row::Int,
)::EquationScanResult
    isempty(columns) && return _equation_scan_result(
        start_row == target_row ? EquationSatisfied : EquationContradiction,
    )

    prefix_row = start_row
    unknown_position = 0
    @inbounds for position in eachindex(columns)
        next_row = state.table[prefix_row, columns[position]]
        if next_row == 0
            unknown_position = position
            break
        end
        prefix_row = Int(next_row)
    end

    if unknown_position == 0
        return _equation_scan_result(
            prefix_row == target_row ? EquationSatisfied : EquationContradiction,
        )
    end

    suffix_row = target_row
    suffix_position = lastindex(columns)
    while suffix_position > unknown_position
        @inbounds column = columns[suffix_position]
        previous_row = _lookup_column_unchecked(
            state,
            suffix_row,
            _invcol_unchecked(column),
        )
        previous_row == 0 && break
        suffix_row = Int(previous_row)
        suffix_position -= 1
    end

    if suffix_position == unknown_position
        @inbounds unknown_column = columns[unknown_position]
        return _forced_equation_result(
            prefix_row,
            _letter_from_col_unchecked(unknown_column),
            suffix_row,
        )
    end
    return _equation_scan_result(EquationUnresolved)
end
