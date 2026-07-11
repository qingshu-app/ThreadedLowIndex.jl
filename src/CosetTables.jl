"""
    Coset

Storage type for coset numbers in partial coset tables. Zero is reserved for
an unknown table entry, so active cosets are represented by positive values.
"""
const Coset = Int32

const _MAX_SEARCH_INDEX = Int(typemax(Coset))
const _MAX_TRAIL_COLUMNS = Int(typemax(Int32))
const _LARGE_SEARCH_INDEX_WARNING = 1_000_000
const _LARGE_TABLE_WARNING_BYTES = 256 * 1024 * 1024

function _normalize_search_max_index(max_index::Integer)::Int
    max_index isa Bool &&
        throw(ArgumentError("maximum index must be an integer count"))
    if max_index > _MAX_SEARCH_INDEX
        @warn "max_index exceeds the compact Int32 coset-number range; the request is rejected before allocation. A search at this scale would likely exhaust CPU or memory resources or run for an impractically long time." requested_max_index=max_index supported_max_index=_MAX_SEARCH_INDEX
        throw(
            ArgumentError(
                "maximum index must not exceed $_MAX_SEARCH_INDEX " *
                "with the compact Int32 coset-table backend",
            ),
        )
    end
    maximum_rows = _integer_count_as_int(max_index, "maximum index")
    maximum_rows >= 1 || throw(ArgumentError("maximum index must be positive"))
    return maximum_rows
end

function _normalize_search_generator_count(ngens::Integer)::Tuple{Int,Int}
    generator_count = _integer_count_as_int(ngens, "number of generators")
    generator_count >= 0 ||
        throw(ArgumentError("number of generators must be nonnegative"))
    column_count = _checked_int_mul(
        2,
        generator_count,
        "coset-table column count",
    )
    column_count <= _MAX_TRAIL_COLUMNS || throw(
        ArgumentError(
            "coset-table column count must fit in Int32 for trail records",
        ),
    )
    return generator_count, column_count
end

function _search_table_layout(maximum_rows::Int, column_count::Int)
    entry_count = _checked_int_mul(
        maximum_rows,
        column_count,
        "coset-table entry count",
    )
    storage_bytes = _checked_int_mul(
        entry_count,
        sizeof(Coset),
        "coset-table storage size",
    )
    return entry_count, storage_bytes
end

function _warn_large_search_state(
    maximum_rows::Int,
    generator_count::Int,
    storage_bytes::Int,
)
    generator_count == 0 && return nothing
    if maximum_rows >= _LARGE_SEARCH_INDEX_WARNING ||
       storage_bytes >= _LARGE_TABLE_WARNING_BYTES
        @warn "large low-index search requested. One base coset table already has the reported estimated size; trail/copy workspaces, seeds, results, and multiple tasks can require substantially more memory, and the search may consume extensive CPU time." max_index=maximum_rows generators=generator_count estimated_table_bytes=storage_bytes
    end
    return nothing
end

struct _InitializedSearchState end

"""
    SearchState(max_index, ngens)

Allocate a zero-filled partial coset table with `max_index` rows and `2ngens`
columns. Exactly row `1` is active initially. Integer inputs are normalized to
the platform `Int` (`Int64` on supported 64-bit systems), while row values use
the compact `Int32` `Coset` representation. Unsupported or impossible
dimensions are rejected before allocation; large supported requests warn.
"""
mutable struct SearchState
    table::Matrix{Coset}
    nrows::Int

    function SearchState(
        table::Matrix{Coset},
        nrows::Int,
        ::_InitializedSearchState,
    )
        return new(table, nrows)
    end
end

function SearchState(max_index::Integer, ngens::Integer)
    maximum_rows = _normalize_search_max_index(max_index)
    generator_count, column_count = _normalize_search_generator_count(ngens)
    _, storage_bytes = _search_table_layout(maximum_rows, column_count)
    _warn_large_search_state(maximum_rows, generator_count, storage_bytes)

    table = zeros(Coset, maximum_rows, column_count)
    return SearchState(table, 1, _InitializedSearchState())
end

"""
    AssignmentStatus

Outcome of a coset-table assignment:

- `AssignmentUnchanged`: both required entries were already present;
- `AssignmentApplied`: at least one entry was written;
- `AssignmentConflict`: an existing entry was incompatible;
- `AssignmentIndexLimit`: a requested new row would exceed the limit.
"""
@enum AssignmentStatus::UInt8 begin
    AssignmentUnchanged
    AssignmentApplied
    AssignmentConflict
    AssignmentIndexLimit
end

"""
    col(letter::Integer)::Int

Map a signed generator letter to the fixed column order
`x₁, x₁⁻¹, x₂, x₂⁻¹, …`.
"""
function col(letter::Integer)::Int
    value = _letter_as_int(letter)
    generator = abs(value)

    if value > 0
        generator <= typemax(Int) ÷ 2 ||
            throw(ArgumentError("letter column does not fit in Int"))
        return 2 * generator - 1
    end

    generator <= typemax(Int) ÷ 2 ||
        throw(ArgumentError("letter column does not fit in Int"))
    return 2 * generator
end

"""
    invcol(column::Integer)::Int

Return the column paired with `column` by generator inversion. Columns are
one-based positive integers.
"""
function invcol(column::Integer)::Int
    value = _integer_count_as_int(column, "column")
    value >= 1 || throw(ArgumentError("column must be positive"))

    if isodd(value)
        value < typemax(Int) ||
            throw(ArgumentError("inverse column does not fit in Int"))
        return value + 1
    end
    return value - 1
end

"""
    letter_from_col(column::Integer)::Int

Return the signed generator letter represented by a one-based table column.
This is the inverse mapping of [`col`](@ref).
"""
function letter_from_col(column::Integer)::Int
    value = _integer_count_as_int(column, "column")
    value >= 1 || throw(ArgumentError("column must be positive"))
    value < typemax(Int) ||
        throw(ArgumentError("column has no representable inverse pair"))
    return isodd(value) ? value ÷ 2 + 1 : -(value ÷ 2)
end

function _active_row(state::SearchState, row::Integer, description::AbstractString)::Int
    value = _integer_count_as_int(row, description)
    1 <= value <= state.nrows ||
        throw(ArgumentError("$description $value is not an active row"))
    return value
end

function _state_column(state::SearchState, letter::Integer)::Int
    column = col(letter)
    column <= size(state.table, 2) ||
        throw(ArgumentError("letter $letter is not valid for this table"))
    return column
end

"""
    lookup(state, row, letter)::Int32

Return the image stored at an active `row` under `letter`. Zero denotes an
unknown entry. Inactive rows and letters outside the table rank are rejected.
"""
function lookup(state::SearchState, row::Integer, letter::Integer)::Coset
    active_row = _active_row(state, row, "row")
    column = _state_column(state, letter)
    return state.table[active_row, column]
end

@inline _invcol_unchecked(column::Int) = isodd(column) ? column + 1 : column - 1

@inline function _letter_from_col_unchecked(column::Int)::Int
    return isodd(column) ? column ÷ 2 + 1 : -(column ÷ 2)
end

@inline function _lookup_column_unchecked(
    state::SearchState,
    row::Int,
    column::Int,
)::Coset
    @inbounds return state.table[row, column]
end

@inline function _assign_existing_column_unchecked!(
    state::SearchState,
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

    changed = forward == 0 || reverse == 0
    forward == 0 && (@inbounds state.table[source_row, column] = target_coset)
    reverse == 0 &&
        (@inbounds state.table[target_row, inverse_column] = source_coset)
    return changed ? AssignmentApplied : AssignmentUnchanged
end

"""
    assign_existing!(state, row, letter, target)::AssignmentStatus

Assign `row^letter = target` between active rows and simultaneously enforce
`target^(-letter) = row`. The operation checks both sides before writing and
never creates a row.
"""
function assign_existing!(
    state::SearchState,
    row::Integer,
    letter::Integer,
    target::Integer,
)::AssignmentStatus
    source_row = _active_row(state, row, "row")
    target_row = _active_row(state, target, "target")
    column = _state_column(state, letter)
    return _assign_existing_column_unchecked!(
        state,
        source_row,
        column,
        target_row,
    )
end

"""
    create_and_assign!(state, row, letter, max_index)::AssignmentStatus

Create exactly row `state.nrows + 1` and assign it as `row^letter`, including
the inverse table entry. The branch cell must be unknown. No row is created if
the branch cell conflicts or the supplied index limit has been reached.
"""
function create_and_assign!(
    state::SearchState,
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
            "maximum index $limit exceeds the table capacity $(size(state.table, 1))",
        ),
    )
    return _create_and_assign_column_unchecked!(
        state,
        source_row,
        column,
        limit,
    )
end

@inline function _create_and_assign_column_unchecked!(
    state::SearchState,
    source_row::Int,
    column::Int,
    limit::Int,
)::AssignmentStatus
    @inbounds state.table[source_row, column] == 0 ||
        return AssignmentConflict
    state.nrows < limit || return AssignmentIndexLimit

    new_row = state.nrows + 1
    all(iszero, @view state.table[new_row, :]) ||
        error("cannot activate a dirty inactive row")
    inverse_column = _invcol_unchecked(column)
    @inbounds state.table[source_row, column] = Coset(new_row)
    @inbounds state.table[new_row, inverse_column] = Coset(source_row)
    state.nrows = new_row
    return AssignmentApplied
end

"""
    copy_state(state)::SearchState

Return an independent copy of a search state, including the inactive table
capacity. Mutating either state's table does not affect the other.
"""
function copy_state(state::SearchState)::SearchState
    return SearchState(copy(state.table), state.nrows, _InitializedSearchState())
end

"""
    first_undefined(state)::Union{Nothing, Tuple{Int,Int}}

Return the first zero entry among active rows in row-major order as
`(row, column)`, or `nothing` if the active table is complete.
"""
function first_undefined(state::SearchState)::Union{Nothing,Tuple{Int,Int}}
    for row in 1:state.nrows
        for column in axes(state.table, 2)
            state.table[row, column] == 0 && return (row, column)
        end
    end
    return nothing
end

"""
    active_table_view(state)

Return a mutable view of exactly the active rows of `state.table`.
"""
function active_table_view(state::SearchState)
    return @view state.table[1:state.nrows, :]
end

"""
    active_table_copy(state)::Matrix{Coset}

Return an independent matrix containing exactly the active rows of the table.
"""
function active_table_copy(state::SearchState)::Matrix{Coset}
    return copy(active_table_view(state))
end
