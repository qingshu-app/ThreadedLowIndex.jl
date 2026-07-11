function _validate_complete_action_structure(table::AbstractMatrix{<:Integer})
    row_count, column_count = size(table)
    row_count >= 1 || throw(ArgumentError("a complete action must have at least one row"))
    iseven(column_count) ||
        throw(DimensionMismatch("an action table must have paired columns"))

    for row in 1:row_count
        for column in 1:column_count
            target = table[row, column]
            target != 0 || throw(ArgumentError("action table is incomplete"))
            1 <= target <= row_count ||
                throw(ArgumentError("action table entry is outside the row range"))
        end
    end

    seen_targets = falses(row_count)
    for column in 1:2:column_count
        fill!(seen_targets, false)
        for row in 1:row_count
            target = Int(table[row, column])
            seen_targets[target] &&
                throw(ArgumentError("positive-generator column is not a permutation"))
            seen_targets[target] = true
        end
    end

    for row in 1:row_count
        for column in 1:column_count
            target = Int(table[row, column])
            table[target, invcol(column)] == row ||
                throw(ArgumentError("action table has inconsistent inverse columns"))
        end
    end
    return row_count, column_count
end

function _standardize_from_base_unchecked(
    table::AbstractMatrix{<:Integer},
    base::Int,
)::Matrix{Coset}
    row_count, column_count = size(table)
    old_to_new = zeros(Int, row_count)
    new_to_old = zeros(Int, row_count)
    old_to_new[base] = 1
    new_to_old[1] = base
    assigned_rows = 1

    scan_row = 1
    while scan_row <= assigned_rows
        old_row = new_to_old[scan_row]
        for column in 1:column_count
            old_target = Int(table[old_row, column])
            if old_to_new[old_target] == 0
                assigned_rows += 1
                old_to_new[old_target] = assigned_rows
                new_to_old[assigned_rows] = old_target
            end
        end
        scan_row += 1
    end
    assigned_rows == row_count ||
        throw(ArgumentError("action table is not transitive from the selected base"))

    standardized = Matrix{Coset}(undef, row_count, column_count)
    for new_row in 1:row_count
        old_row = new_to_old[new_row]
        for column in 1:column_count
            old_target = Int(table[old_row, column])
            standardized[new_row, column] = Coset(old_to_new[old_target])
        end
    end
    return standardized
end

"""
    standardize_from_base(table, base)::Matrix{Int32}

Relabel a complete transitive action so `base` becomes row `1`, assigning all
other row numbers by fixed row-major and column-order discovery.
"""
function standardize_from_base(
    table::AbstractMatrix{<:Integer},
    base::Integer,
)::Matrix{Coset}
    row_count, _ = _validate_complete_action_structure(table)
    base_row = _integer_count_as_int(base, "base row")
    1 <= base_row <= row_count ||
        throw(ArgumentError("base row $base_row is outside the action table"))
    return _standardize_from_base_unchecked(table, base_row)
end

"""
    serialize_table_row_major(table)::Vector{Int32}

Copy a matrix into an explicit row-major `Int32` sequence. Julia's
column-major `vec(table)` is deliberately not used.
"""
function serialize_table_row_major(
    table::AbstractMatrix{<:Integer},
)::Vector{Coset}
    serialized = Coset[]
    sizehint!(serialized, length(table))
    for row in axes(table, 1)
        for column in axes(table, 2)
            value = _integer_as_int(table[row, column], "table entry")
            typemin(Coset) <= value <= typemax(Coset) ||
                throw(ArgumentError("table entry must fit in Int32"))
            push!(serialized, Coset(value))
        end
    end
    return serialized
end

"""
    lexless(left, right)::Bool

Return whether `left` precedes `right` in explicit lexicographic order, using
length only when one sequence is a prefix of the other.
"""
function lexless(left::AbstractVector, right::AbstractVector)::Bool
    shared_length = min(length(left), length(right))
    for index in 1:shared_length
        left_value = left[index]
        right_value = right[index]
        left_value == right_value || return isless(left_value, right_value)
    end
    return length(left) < length(right)
end

struct _CopiedCanonicalKey end

"""
    CanonicalKey(nrows, ncols, data)

Content-based canonical conjugacy key. Construction copies `data`; equality,
hashing, and ordering compare complete dimensions and serialized content.
"""
struct CanonicalKey
    nrows::Int
    ncols::Int
    data::Vector{Coset}

    function CanonicalKey(
        nrows::Int,
        ncols::Int,
        data::Vector{Coset},
        ::_CopiedCanonicalKey,
    )
        return new(nrows, ncols, data)
    end
end


function CanonicalKey(
    nrows::Integer,
    ncols::Integer,
    data::AbstractVector{<:Integer},
)
    row_count = _integer_count_as_int(nrows, "key row count")
    column_count = _integer_count_as_int(ncols, "key column count")
    row_count >= 1 || throw(ArgumentError("key row count must be positive"))
    column_count >= 0 || throw(ArgumentError("key column count must be nonnegative"))
    iseven(column_count) || throw(ArgumentError("key column count must be even"))
    row_count <= typemax(Int) ÷ max(column_count, 1) ||
        throw(ArgumentError("key dimensions are too large"))
    length(data) == row_count * column_count ||
        throw(DimensionMismatch("key data length does not match its dimensions"))

    copied_data = Coset[]
    sizehint!(copied_data, length(data))
    for entry in data
        value = _integer_as_int(entry, "key entry")
        typemin(Coset) <= value <= typemax(Coset) ||
            throw(ArgumentError("key entry must fit in Int32"))
        push!(copied_data, Coset(value))
    end
    return CanonicalKey(row_count, column_count, copied_data, _CopiedCanonicalKey())
end

function Base.:(==)(left::CanonicalKey, right::CanonicalKey)
    return left.nrows == right.nrows &&
           left.ncols == right.ncols &&
           left.data == right.data
end

function Base.isequal(left::CanonicalKey, right::CanonicalKey)
    return left.nrows == right.nrows &&
           left.ncols == right.ncols &&
           isequal(left.data, right.data)
end

function Base.hash(key::CanonicalKey, seed::UInt)
    result = hash(:ThreadedLowIndexCanonicalKey, seed)
    result = hash(key.nrows, result)
    result = hash(key.ncols, result)
    for entry in key.data
        result = hash(entry, result)
    end
    return result
end

function Base.isless(left::CanonicalKey, right::CanonicalKey)
    left.nrows != right.nrows && return left.nrows < right.nrows
    left.ncols != right.ncols && return left.ncols < right.ncols
    return lexless(left.data, right.data)
end

"""Task-owned reusable storage for complete-table canonicalization."""
mutable struct CanonicalWorkspace
    old_to_new::Vector{Int}
    new_to_old::Vector{Int}
    candidate::Vector{Coset}
    best::Vector{Coset}
end

CanonicalWorkspace() =
    CanonicalWorkspace(Int[], Int[], Coset[], Coset[])

function _prepare_canonical_workspace!(
    workspace::CanonicalWorkspace,
    row_count::Int,
    entry_count::Int,
)
    resize!(workspace.old_to_new, row_count)
    resize!(workspace.new_to_old, row_count)
    resize!(workspace.candidate, entry_count)
    resize!(workspace.best, entry_count)
    return workspace
end

function _serialize_standardization!(
    workspace::CanonicalWorkspace,
    table::AbstractMatrix{<:Integer},
    base::Int,
)::Vector{Coset}
    row_count, column_count = size(table)
    fill!(workspace.old_to_new, 0)
    fill!(workspace.new_to_old, 0)
    workspace.old_to_new[base] = 1
    workspace.new_to_old[1] = base
    assigned_rows = 1

    scan_row = 1
    while scan_row <= assigned_rows
        old_row = workspace.new_to_old[scan_row]
        for column in 1:column_count
            old_target = Int(table[old_row, column])
            if workspace.old_to_new[old_target] == 0
                assigned_rows += 1
                workspace.old_to_new[old_target] = assigned_rows
                workspace.new_to_old[assigned_rows] = old_target
            end
        end
        scan_row += 1
    end
    assigned_rows == row_count ||
        throw(ArgumentError("action table is not transitive from the selected base"))

    position = 1
    for new_row in 1:row_count
        old_row = workspace.new_to_old[new_row]
        for column in 1:column_count
            old_target = Int(table[old_row, column])
            workspace.candidate[position] =
                Coset(workspace.old_to_new[old_target])
            position += 1
        end
    end
    return workspace.candidate
end

function _canonical_conjugacy_data_validated!(
    table::AbstractMatrix{<:Integer},
    workspace::CanonicalWorkspace,
    row_count::Int,
    column_count::Int,
)::Vector{Coset}
    entry_count = row_count * column_count
    _prepare_canonical_workspace!(workspace, row_count, entry_count)

    _serialize_standardization!(workspace, table, 1)
    copyto!(workspace.best, workspace.candidate)
    for base in 2:row_count
        _serialize_standardization!(workspace, table, base)
        if lexless(workspace.candidate, workspace.best)
            copyto!(workspace.best, workspace.candidate)
        end
    end
    return workspace.best
end

function canonical_conjugacy_key(
    table::AbstractMatrix{<:Integer},
    workspace::CanonicalWorkspace,
)::CanonicalKey
    row_count, column_count = _validate_complete_action_structure(table)
    data = _canonical_conjugacy_data_validated!(
        table,
        workspace,
        row_count,
        column_count,
    )
    return CanonicalKey(row_count, column_count, data)
end

"""
    canonical_conjugacy_key(table)::CanonicalKey

Return the lexicographically least row-major standardization over every choice
of base row in a complete transitive action.
"""
function canonical_conjugacy_key(
    table::AbstractMatrix{<:Integer},
)::CanonicalKey
    return canonical_conjugacy_key(table, CanonicalWorkspace())
end

"""
    rooted_standard_invariant(table_or_state)::Bool

Check discovery-order numbering on a partial active table or complete table.
Zeros are permitted for partial states, but every active row must already have
been discovered in order from row `1`.
"""
function rooted_standard_invariant(table::AbstractMatrix{<:Integer})::Bool
    row_count = size(table, 1)
    row_count >= 1 || return false

    next_expected = 2
    for row in 1:row_count
        row < next_expected || return false
        for column in axes(table, 2)
            target = table[row, column]
            target == 0 && continue
            1 <= target <= row_count || return false
            target_row = Int(target)
            if target_row >= next_expected
                target_row == next_expected || return false
                next_expected += 1
            end
        end
    end
    return next_expected == row_count + 1
end

function rooted_standard_invariant(state::SearchState)::Bool
    return rooted_standard_invariant(active_table_view(state))
end
