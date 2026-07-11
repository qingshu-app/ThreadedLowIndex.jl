"""
    ValidationReport

Diagnostic result from [`validate_complete_table`](@ref). A valid table has
reason `:valid` and zero diagnostic indices. Invalid reports use a stable
reason symbol together with the relevant row, column, or word index when one
is available.
"""
struct ValidationReport
    valid::Bool
    reason::Symbol
    row::Int
    column::Int
    word_index::Int
end

_valid_report() = ValidationReport(true, :valid, 0, 0, 0)

function _invalid_report(
    reason::Symbol;
    row::Int=0,
    column::Int=0,
    word_index::Int=0,
)::ValidationReport
    return ValidationReport(false, reason, row, column, word_index)
end

function _validate_complete_trace_inputs(
    table::AbstractMatrix{<:Integer},
    start::Integer,
    word::AbstractVector{<:Integer},
)
    row_count, column_count = size(table)
    row_count >= 1 || throw(ArgumentError("a complete table must have at least one row"))
    iseven(column_count) ||
        throw(DimensionMismatch("a coset table must have an even number of columns"))

    start_row = _integer_count_as_int(start, "start row")
    1 <= start_row <= row_count ||
        throw(ArgumentError("start row $start_row is outside the table"))
    validate_word(word, column_count ÷ 2)
    return start_row
end

function _trace_complete_word_unchecked(
    table::AbstractMatrix{<:Integer},
    start::Int,
    word::AbstractVector{<:Integer},
)::Int
    current_row = start
    for letter in word
        current_row = Int(table[current_row, col(letter)])
    end
    return current_row
end

@inline function _trace_complete_columns_unchecked(
    table::AbstractMatrix{<:Integer},
    start::Int,
    columns::Vector{Int},
)::Int
    current_row = start
    @inbounds for column in columns
        current_row = Int(table[current_row, column])
    end
    return current_row
end

"""
    trace_complete_word(table, start, word)::Int

Evaluate `word` from `start` from left to right in a complete coset table.
The table must have paired generator columns, and every traversed entry must be
nonzero and within the table row range. This evaluator reads the matrix
directly and is independent of partial-equation scanning.
"""
function trace_complete_word(
    table::AbstractMatrix{<:Integer},
    start::Integer,
    word::AbstractVector{<:Integer},
)::Int
    start_row = _validate_complete_trace_inputs(table, start, word)
    row_count = size(table, 1)
    current_row = start_row

    for letter in word
        column = col(letter)
        target = table[current_row, column]
        target != 0 || throw(ArgumentError("complete table contains a zero entry"))
        1 <= target <= row_count ||
            throw(ArgumentError("complete table entry is outside the row range"))
        current_row = Int(target)
    end
    return current_row
end

function _check_rooted_standard_numbering(
    table::AbstractMatrix{<:Integer},
)::ValidationReport
    row_count, column_count = size(table)
    next_expected = 2

    for row in 1:row_count
        for column in 1:column_count
            target = Int(table[row, column])
            if target >= next_expected
                target == next_expected || return _invalid_report(
                    :nonstandard_numbering;
                    row=row,
                    column=column,
                )
                next_expected += 1
            end
        end
    end
    return _valid_report()
end

"""Task-owned reusable buffers for independent complete-table validation."""
mutable struct ValidationWorkspace
    seen_targets::BitVector
    reachable::BitVector
    queue::Vector{Int}
end

ValidationWorkspace() = ValidationWorkspace(BitVector(), BitVector(), Int[])

function _prepare_validation_workspace!(
    workspace::ValidationWorkspace,
    row_count::Int,
)
    resize!(workspace.seen_targets, row_count)
    resize!(workspace.reachable, row_count)
    sizehint!(workspace.queue, row_count)
    return workspace
end

"""Workspace-aware internal complete-table validator."""
function _validate_complete_table(
    table::AbstractMatrix{<:Integer},
    problem::SearchProblem;
    workspace::ValidationWorkspace,
    compiled_words::Union{Nothing,CompiledSearchWords}=nothing,
    require_standard::Bool=false,
)::ValidationReport
    row_count, column_count = size(table)
    expected_columns = 2 * problem.presentation.ngens
    if row_count < 1 || column_count != expected_columns
        return _invalid_report(:dimension_mismatch)
    end

    for row in 1:row_count
        for column in 1:column_count
            table[row, column] == 0 &&
                return _invalid_report(:zero_entry; row=row, column=column)
        end
    end

    for row in 1:row_count
        for column in 1:column_count
            target = table[row, column]
            if target < 1 || target > row_count
                return _invalid_report(:entry_out_of_range; row=row, column=column)
            end
        end
    end

    # A duplicate in a positive-generator column is the most useful direct
    # diagnostic; inverse consistency is checked immediately afterward.
    _prepare_validation_workspace!(workspace, row_count)
    seen_targets = workspace.seen_targets
    for generator in 1:problem.presentation.ngens
        fill!(seen_targets, false)
        column = 2 * generator - 1
        for row in 1:row_count
            @inbounds target = Int(table[row, column])
            seen_targets[target] &&
                return _invalid_report(:non_permutation; row=row, column=column)
            seen_targets[target] = true
        end
    end

    for row in 1:row_count
        for column in 1:column_count
            @inbounds target = Int(table[row, column])
            @inbounds inverse_target =
                table[target, _invcol_unchecked(column)]
            if inverse_target != row
                return _invalid_report(:inverse_mismatch; row=row, column=column)
            end
        end
    end

    if compiled_words === nothing
        for (word_index, relator) in enumerate(problem.presentation.relators)
            for row in 1:row_count
                if _trace_complete_word_unchecked(table, row, relator) != row
                    return _invalid_report(
                        :relator_failure;
                        row=row,
                        word_index=word_index,
                    )
                end
            end
        end
    else
        for (word_index, columns) in enumerate(compiled_words.relators)
            for row in 1:row_count
                if _trace_complete_columns_unchecked(table, row, columns) != row
                    return _invalid_report(
                        :relator_failure;
                        row=row,
                        word_index=word_index,
                    )
                end
            end
        end
    end

    reachable = workspace.reachable
    fill!(reachable, false)
    queue = workspace.queue
    empty!(queue)
    push!(queue, 1)
    reachable[1] = true
    queue_position = 1
    while queue_position <= length(queue)
        row = queue[queue_position]
        queue_position += 1
        for column in 1:column_count
            target = Int(table[row, column])
            if !reachable[target]
                reachable[target] = true
                push!(queue, target)
            end
        end
    end
    for row in 1:row_count
        reachable[row] || return _invalid_report(:disconnected; row=row)
    end

    if compiled_words === nothing
        for (word_index, required_word) in enumerate(problem.required_words)
            if _trace_complete_word_unchecked(table, 1, required_word) != 1
                return _invalid_report(
                    :required_failure;
                    row=1,
                    word_index=word_index,
                )
            end
        end
    else
        for (word_index, columns) in enumerate(compiled_words.required)
            if _trace_complete_columns_unchecked(table, 1, columns) != 1
                return _invalid_report(
                    :required_failure;
                    row=1,
                    word_index=word_index,
                )
            end
        end
    end

    problem.impossible && return _invalid_report(:impossible_problem)

    if compiled_words === nothing
        for (word_index, excluded_word) in enumerate(problem.excluded_words)
            for row in 1:row_count
                if _trace_complete_word_unchecked(table, row, excluded_word) == row
                    return _invalid_report(
                        :excluded_fixed_point;
                        row=row,
                        word_index=word_index,
                    )
                end
            end
        end
    else
        for (word_index, columns) in enumerate(compiled_words.excluded)
            for row in 1:row_count
                if _trace_complete_columns_unchecked(table, row, columns) == row
                    return _invalid_report(
                        :excluded_fixed_point;
                        row=row,
                        word_index=word_index,
                    )
                end
            end
        end
    end

    row_count <= problem.max_index || return _invalid_report(:max_index_exceeded)
    if problem.exact_index !== nothing && row_count != problem.exact_index
        return _invalid_report(:exact_index_mismatch)
    end

    if require_standard
        standard_report = _check_rooted_standard_numbering(table)
        standard_report.valid || return standard_report
    end

    return _valid_report()
end

function _validate_complete_table(
    table::AbstractMatrix{<:Integer},
    problem::SearchProblem,
    workspace::ValidationWorkspace;
    compiled_words::Union{Nothing,CompiledSearchWords}=nothing,
    require_standard::Bool=false,
)::ValidationReport
    return _validate_complete_table(
        table,
        problem;
        workspace=workspace,
        compiled_words=compiled_words,
        require_standard=require_standard,
    )
end

"""
    validate_complete_table(table, problem; require_standard=false)

Independently validate a completed right-coset action. Checks cover dimensions,
completeness, entry range, generator permutations, inverse consistency,
relators, transitivity, required and excluded constraints, index bounds, and
optionally rooted standard numbering.

Stable invalid reason symbols are `:dimension_mismatch`, `:zero_entry`,
`:entry_out_of_range`, `:non_permutation`, `:inverse_mismatch`,
`:relator_failure`, `:disconnected`, `:required_failure`,
`:impossible_problem`, `:excluded_fixed_point`, `:max_index_exceeded`,
`:exact_index_mismatch`, and `:nonstandard_numbering`.
"""
function validate_complete_table(
    table::AbstractMatrix{<:Integer},
    problem::SearchProblem;
    require_standard::Bool=false,
)::ValidationReport
    return _validate_complete_table(
        table,
        problem,
        ValidationWorkspace();
        require_standard=require_standard,
    )
end
