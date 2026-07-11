"""
    PropagationStats()

Mutable counters for full-rescan propagation. The equation-kind counters allow
the final immutable search statistics to distinguish relator and required-word
contradictions.
"""
mutable struct PropagationStats
    passes::Int
    equation_scans::Int
    forced_assignments::Int
    assignment_conflicts::Int
    contradictions::Int
    relator_contradictions::Int
    required_contradictions::Int
end

PropagationStats() = PropagationStats(0, 0, 0, 0, 0, 0, 0)

function _propagate_equation_columns!(
    state::SearchState,
    start::Int,
    columns::Vector{Int},
    target::Int,
    stats::PropagationStats,
    trail::Union{Nothing,Trail},
)
    stats.equation_scans += 1
    result = _scan_equation_columns(state, start, columns, target)

    if result.status == EquationContradiction
        stats.contradictions += 1
        return false, false
    elseif result.status == EquationForced
        letter = result.letter
        column = letter > 0 ? 2 * letter - 1 : -2 * letter
        assignment = if trail === nothing
            _assign_existing_column_unchecked!(
                state,
                Int(result.row),
                column,
                Int(result.target),
            )
        else
            _assign_existing_column_unchecked!(
                state,
                trail,
                Int(result.row),
                column,
                Int(result.target),
            )
        end
        if assignment == AssignmentConflict
            stats.assignment_conflicts += 1
            stats.contradictions += 1
            return false, false
        elseif assignment == AssignmentApplied
            stats.forced_assignments += 1
            return true, true
        elseif assignment != AssignmentUnchanged
            error("existing-row propagation returned unexpected status $assignment")
        end
    end
    return true, false
end

function _validate_propagation_boundary(
    state::SearchState,
    problem::SearchProblem,
)
    expected_columns = 2 * problem.presentation.ngens
    size(state.table, 2) == expected_columns || throw(
        DimensionMismatch(
            "state has $(size(state.table, 2)) columns; expected $expected_columns",
        ),
    )
    state.nrows <= problem.max_index ||
        throw(ArgumentError("active row count exceeds the problem maximum index"))
    return nothing
end

function _propagate_compiled!(
    state::SearchState,
    problem::SearchProblem,
    stats::PropagationStats,
    words::CompiledSearchWords,
    trail::Union{Nothing,Trail}=nothing,
)::Bool
    if problem.impossible
        stats.contradictions += 1
        return false
    end

    while true
        stats.passes += 1
        changed = false

        for row in 1:state.nrows
            for columns in words.relators
                consistent, assigned = _propagate_equation_columns!(
                    state,
                    row,
                    columns,
                    row,
                    stats,
                    trail,
                )
                if !consistent
                    stats.relator_contradictions += 1
                    return false
                end
                changed |= assigned
            end
        end

        for columns in words.required
            consistent, assigned = _propagate_equation_columns!(
                state,
                1,
                columns,
                1,
                stats,
                trail,
            )
            if !consistent
                stats.required_contradictions += 1
                return false
            end
            changed |= assigned
        end

        changed || return true
    end
end

"""
    propagate!(state, problem, stats, trail=nothing)::Bool

Repeatedly scan every relator at every active row and every required word at
row `1` until no assignment is added. Return `false` on contradiction. This
stage-3 implementation performs full rescans and only calls
[`assign_existing!`](@ref), so it never creates rows.
When a `Trail` is supplied, every forced assignment is rollback-recorded.
"""
function propagate!(
    state::SearchState,
    problem::SearchProblem,
    stats::PropagationStats,
    trail::Union{Nothing,Trail}=nothing,
)::Bool
    _validate_propagation_boundary(state, problem)
    return _propagate_compiled!(
        state,
        problem,
        stats,
        CompiledSearchWords(problem),
        trail,
    )
end
