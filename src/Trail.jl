"""
    UndoRecord

One table cell mutation recorded by the rollback backend. Rows, columns, and
stored coset values use the package's compact `Int32` representation.
"""
struct UndoRecord
    row::Int32
    col::Int32
    old_value::Int32
end

"""
    TrailMarker

Snapshot of a trail length and active row count. Rolling back to a marker
restores every later table write and then restores `state.nrows`.
"""
struct TrailMarker
    trail_length::Int
    nrows::Int
end

"""
    Trail()

Task-owned stack of table mutations for depth-first rollback search.
"""
mutable struct Trail
    records::Vector{UndoRecord}
end

Trail() = Trail(UndoRecord[])

function _sizehint_trail!(trail::Trail, state::SearchState)
    sizehint!(trail.records, _bounded_sizehint(length(state.table)))
    return trail
end

Base.length(trail::Trail) = length(trail.records)
Base.isempty(trail::Trail) = isempty(trail.records)

"""
    mark_trail(state, trail)::TrailMarker

Return a rollback marker for the current state and trail position.
"""
function mark_trail(state::SearchState, trail::Trail)::TrailMarker
    return TrailMarker(length(trail.records), state.nrows)
end

function _trail_index(value::Int, description::AbstractString)::Int32
    1 <= value <= typemax(Int32) ||
        throw(ArgumentError("$description must fit in Int32 for trail search"))
    return Int32(value)
end

function _trail_write!(
    state::SearchState,
    trail::Trail,
    row::Int,
    column::Int,
    value::Coset,
)
    old_value = state.table[row, column]
    old_value == value && return false
    push!(
        trail.records,
        UndoRecord(
            _trail_index(row, "trail row"),
            _trail_index(column, "trail column"),
            old_value,
        ),
    )
    state.table[row, column] = value
    return true
end

"""
    rollback!(state, trail, marker)

Undo all mutations after `marker` in reverse order, restore the active row
count, and verify that every newly inactive row is clean. Markers must refer to
an earlier position of the same logical depth-first trail.
"""
function rollback!(
    state::SearchState,
    trail::Trail,
    marker::TrailMarker,
)
    0 <= marker.trail_length <= length(trail.records) ||
        throw(ArgumentError("trail marker length is outside the current trail"))
    1 <= marker.nrows <= state.nrows ||
        throw(ArgumentError("trail marker row count is outside the current state"))

    old_nrows = state.nrows
    for index in length(trail.records):-1:(marker.trail_length + 1)
        record = trail.records[index]
        state.table[Int(record.row), Int(record.col)] = record.old_value
    end
    resize!(trail.records, marker.trail_length)

    for row in (marker.nrows + 1):old_nrows
        all(iszero, @view state.table[row, :]) ||
            error("rollback left a newly inactive row dirty")
    end
    state.nrows = marker.nrows
    return state
end

"""
    assign_existing!(state, trail, row, letter, target)

Trail-recording form of [`assign_existing!`](@ref). It has identical conflict
and inverse-consistency semantics but records each actual table write.
"""
function assign_existing!(
    state::SearchState,
    trail::Trail,
    row::Integer,
    letter::Integer,
    target::Integer,
)::AssignmentStatus
    source_row = _active_row(state, row, "row")
    target_row = _active_row(state, target, "target")
    column = _state_column(state, letter)
    return _assign_existing_column_unchecked!(
        state,
        trail,
        source_row,
        column,
        target_row,
    )
end

@inline function _assign_existing_column_unchecked!(
    state::SearchState,
    trail::Trail,
    source_row::Int,
    column::Int,
    target_row::Int,
)::AssignmentStatus
    inverse_column = _invcol_unchecked(column)
    source_coset = Coset(source_row)
    target_coset = Coset(target_row)
    @inbounds forward = state.table[source_row, column]
    @inbounds reverse = state.table[target_row, inverse_column]

    if (forward != 0 && forward != target_coset) ||
       (reverse != 0 && reverse != source_coset)
        return AssignmentConflict
    end

    changed = false
    forward == 0 &&
        (changed |= _trail_write!(state, trail, source_row, column, target_coset))
    reverse == 0 && (changed |= _trail_write!(
        state,
        trail,
        target_row,
        inverse_column,
        source_coset,
    ))
    return changed ? AssignmentApplied : AssignmentUnchanged
end

"""
    create_and_assign!(state, trail, row, letter, max_index)

Trail-recording form of [`create_and_assign!`](@ref). The new row must be clean
before activation; all writes and the previous `nrows` are recoverable through
the surrounding marker.
"""
function create_and_assign!(
    state::SearchState,
    trail::Trail,
    row::Integer,
    letter::Integer,
    max_index::Integer,
)::AssignmentStatus
    source_row = _active_row(state, row, "row")
    column = _state_column(state, letter)
    state.table[source_row, column] == 0 || return AssignmentConflict

    limit = _integer_count_as_int(max_index, "maximum index")
    limit >= 1 || throw(ArgumentError("maximum index must be positive"))
    limit <= size(state.table, 1) || throw(
        DimensionMismatch(
            "maximum index $limit exceeds the table capacity " *
            "$(size(state.table, 1))",
        ),
    )
    return _create_and_assign_column_unchecked!(
        state,
        trail,
        source_row,
        column,
        limit,
    )
end

@inline function _create_and_assign_column_unchecked!(
    state::SearchState,
    trail::Trail,
    source_row::Int,
    column::Int,
    limit::Int,
)::AssignmentStatus
    @inbounds state.table[source_row, column] == 0 ||
        return AssignmentConflict
    state.nrows < limit || return AssignmentIndexLimit

    new_row = state.nrows + 1
    all(iszero, @view state.table[new_row, :]) ||
        error("trail search cannot activate a dirty inactive row")
    inverse_column = _invcol_unchecked(column)
    _trail_write!(state, trail, source_row, column, Coset(new_row))
    _trail_write!(state, trail, new_row, inverse_column, Coset(source_row))
    state.nrows = new_row
    return AssignmentApplied
end
