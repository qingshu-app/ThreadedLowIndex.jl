struct IncrementalPropagationPlan
    relators_by_generator::Vector{Vector{Int}}
    required_by_generator::Vector{Vector{Int}}
end

function IncrementalPropagationPlan(problem::SearchProblem)
    ngens = problem.presentation.ngens
    relators_by_generator = [Int[] for _ in 1:ngens]
    required_by_generator = [Int[] for _ in 1:ngens]

    for (word_index, word) in enumerate(problem.presentation.relators)
        seen = falses(ngens)
        for letter in word
            generator = abs(letter)
            if !seen[generator]
                push!(relators_by_generator[generator], word_index)
                seen[generator] = true
            end
        end
    end
    for (word_index, word) in enumerate(problem.required_words)
        seen = falses(ngens)
        for letter in word
            generator = abs(letter)
            if !seen[generator]
                push!(required_by_generator[generator], word_index)
                seen[generator] = true
            end
        end
    end
    return IncrementalPropagationPlan(
        relators_by_generator,
        required_by_generator,
    )
end

struct EquationWorkItem
    row::Int
    word_index::Int
    required::Bool
end

struct ForcedAssignment
    row::Int
    column::Int
    target::Int
    required::Bool
end

mutable struct IncrementalPropagationWorkspace
    equations::Vector{EquationWorkItem}
    equation_head::Int
    forced::Vector{ForcedAssignment}
    forced_head::Int
    relator_queued::BitMatrix
    required_queued::BitVector
end

function IncrementalPropagationWorkspace(problem::SearchProblem)
    equations = EquationWorkItem[]
    forced = ForcedAssignment[]
    initial_equations = _checked_int_add(
        _checked_int_mul(
            problem.max_index,
            length(problem.presentation.relators),
            "initial propagation equation count",
        ),
        length(problem.required_words),
        "initial propagation equation count",
    )
    table_entries = _checked_int_mul(
        problem.max_index,
        2 * problem.presentation.ngens,
        "propagation table-entry count",
    )
    sizehint!(equations, _bounded_sizehint(initial_equations))
    sizehint!(forced, _bounded_sizehint(table_entries))
    return IncrementalPropagationWorkspace(
        equations,
        1,
        forced,
        1,
        falses(problem.max_index, length(problem.presentation.relators)),
        falses(length(problem.required_words)),
    )
end

struct SearchKernel
    incremental::Bool
    plan::Union{Nothing,IncrementalPropagationPlan}
    words::CompiledSearchWords
    audit_invariants::Bool
end

const _SEARCH_AUDIT_TLS_KEY = :ThreadedLowIndexSearchInvariantAudits

function _search_invariant_audits_enabled()::Bool
    return get(task_local_storage(), _SEARCH_AUDIT_TLS_KEY, false)::Bool
end

function _with_search_invariant_audits(function_to_run::Function)
    storage = task_local_storage()
    had_value = haskey(storage, _SEARCH_AUDIT_TLS_KEY)
    previous = get(storage, _SEARCH_AUDIT_TLS_KEY, false)
    storage[_SEARCH_AUDIT_TLS_KEY] = true
    try
        return function_to_run()
    finally
        if had_value
            storage[_SEARCH_AUDIT_TLS_KEY] = previous
        else
            delete!(storage, _SEARCH_AUDIT_TLS_KEY)
        end
    end
end

function SearchKernel(
    problem::SearchProblem,
    incremental::Bool=true;
    audit_invariants::Bool=_search_invariant_audits_enabled(),
)
    return SearchKernel(
        incremental,
        incremental ? IncrementalPropagationPlan(problem) : nothing,
        CompiledSearchWords(problem),
        audit_invariants,
    )
end

struct SearchExecutionWorkspace
    propagation::Union{Nothing,IncrementalPropagationWorkspace}
    validation::ValidationWorkspace
end

function SearchExecutionWorkspace(
    problem::SearchProblem,
    kernel::SearchKernel,
)
    return SearchExecutionWorkspace(
        kernel.incremental ? IncrementalPropagationWorkspace(problem) : nothing,
        ValidationWorkspace(),
    )
end

function _reset_incremental_workspace!(workspace::IncrementalPropagationWorkspace)
    empty!(workspace.equations)
    workspace.equation_head = 1
    empty!(workspace.forced)
    workspace.forced_head = 1
    fill!(workspace.relator_queued, false)
    fill!(workspace.required_queued, false)
    return workspace
end

function _enqueue_relator!(
    workspace::IncrementalPropagationWorkspace,
    row::Int,
    word_index::Int,
)
    workspace.relator_queued[row, word_index] && return nothing
    workspace.relator_queued[row, word_index] = true
    push!(workspace.equations, EquationWorkItem(row, word_index, false))
    return nothing
end

function _enqueue_required!(
    workspace::IncrementalPropagationWorkspace,
    word_index::Int,
)
    workspace.required_queued[word_index] && return nothing
    workspace.required_queued[word_index] = true
    push!(workspace.equations, EquationWorkItem(1, word_index, true))
    return nothing
end

function _enqueue_initial_equations!(
    workspace::IncrementalPropagationWorkspace,
    state::SearchState,
    problem::SearchProblem,
)
    for row in 1:state.nrows
        for word_index in eachindex(problem.presentation.relators)
            _enqueue_relator!(workspace, row, word_index)
        end
    end
    for word_index in eachindex(problem.required_words)
        _enqueue_required!(workspace, word_index)
    end
    return nothing
end

function _enqueue_affected_equations!(
    workspace::IncrementalPropagationWorkspace,
    state::SearchState,
    plan::IncrementalPropagationPlan,
    generator::Int,
)
    for word_index in plan.relators_by_generator[generator]
        for row in 1:state.nrows
            _enqueue_relator!(workspace, row, word_index)
        end
    end
    for word_index in plan.required_by_generator[generator]
        _enqueue_required!(workspace, word_index)
    end
    return nothing
end

function _record_incremental_contradiction!(
    stats::PropagationStats,
    required::Bool,
)
    stats.contradictions += 1
    if required
        stats.required_contradictions += 1
    else
        stats.relator_contradictions += 1
    end
    return false
end

function _apply_forced_assignment!(
    workspace::IncrementalPropagationWorkspace,
    state::SearchState,
    plan::IncrementalPropagationPlan,
    assignment::ForcedAssignment,
    stats::PropagationStats,
    trail::Union{Nothing,Trail},
)::Bool
    status = if trail === nothing
        _assign_existing_column_unchecked!(
            state,
            assignment.row,
            assignment.column,
            assignment.target,
        )
    else
        _assign_existing_column_unchecked!(
            state,
            trail,
            assignment.row,
            assignment.column,
            assignment.target,
        )
    end

    if status == AssignmentConflict
        stats.assignment_conflicts += 1
        return _record_incremental_contradiction!(stats, assignment.required)
    elseif status == AssignmentApplied
        stats.forced_assignments += 1
        _enqueue_affected_equations!(
            workspace,
            state,
            plan,
            (assignment.column + 1) ÷ 2,
        )
    elseif status != AssignmentUnchanged
        error("incremental propagation returned unexpected status $status")
    end
    return true
end

"""
    propagate_incremental!(state, problem, stats, plan, workspace, trail=nothing)

Reach the same equation fixpoint as [`propagate!`](@ref) with a task-owned
forced-assignment queue. A generator-occurrence index limits rescans after an
assignment to equations containing that generator. The workspace owns and
reuses all queue storage and is reset after both success and contradiction.
"""
function _propagate_incremental_compiled!(
    state::SearchState,
    problem::SearchProblem,
    stats::PropagationStats,
    plan::IncrementalPropagationPlan,
    words::CompiledSearchWords,
    workspace::IncrementalPropagationWorkspace,
    trail::Union{Nothing,Trail}=nothing,
)::Bool
    _reset_incremental_workspace!(workspace)
    if problem.impossible
        stats.contradictions += 1
        return false
    end

    stats.passes += 1
    _enqueue_initial_equations!(workspace, state, problem)
    consistent = true
    try
        while workspace.forced_head <= length(workspace.forced) ||
              workspace.equation_head <= length(workspace.equations)
            if workspace.forced_head <= length(workspace.forced)
                assignment = workspace.forced[workspace.forced_head]
                workspace.forced_head += 1
                consistent = _apply_forced_assignment!(
                    workspace,
                    state,
                    plan,
                    assignment,
                    stats,
                    trail,
                )
                consistent || return false
                continue
            end

            equation = workspace.equations[workspace.equation_head]
            workspace.equation_head += 1
            if equation.required
                workspace.required_queued[equation.word_index] = false
                columns = words.required[equation.word_index]
            else
                workspace.relator_queued[equation.row, equation.word_index] = false
                columns = words.relators[equation.word_index]
            end

            stats.equation_scans += 1
            result = _scan_equation_columns(
                state,
                equation.row,
                columns,
                equation.row,
            )
            if result.status == EquationContradiction
                consistent = _record_incremental_contradiction!(
                    stats,
                    equation.required,
                )
                return false
            elseif result.status == EquationForced
                push!(
                    workspace.forced,
                    ForcedAssignment(
                        Int(result.row),
                        result.letter > 0 ?
                        2 * result.letter - 1 : -2 * result.letter,
                        Int(result.target),
                        equation.required,
                    ),
                )
            end
        end
        return true
    finally
        _reset_incremental_workspace!(workspace)
    end
end

function propagate_incremental!(
    state::SearchState,
    problem::SearchProblem,
    stats::PropagationStats,
    plan::IncrementalPropagationPlan,
    workspace::IncrementalPropagationWorkspace,
    trail::Union{Nothing,Trail}=nothing,
)::Bool
    _validate_propagation_boundary(state, problem)
    return _propagate_incremental_compiled!(
        state,
        problem,
        stats,
        plan,
        CompiledSearchWords(problem),
        workspace,
        trail,
    )
end

function propagate_incremental!(
    state::SearchState,
    problem::SearchProblem,
    stats::PropagationStats,
    trail::Union{Nothing,Trail}=nothing,
)::Bool
    return propagate_incremental!(
        state,
        problem,
        stats,
        IncrementalPropagationPlan(problem),
        IncrementalPropagationWorkspace(problem),
        trail,
    )
end

function partial_excluded_violation(
    state::SearchState,
    excluded_words::Vector{Word},
)::Bool
    for word in excluded_words
        for start in 1:state.nrows
            row = start
            complete = true
            for letter in word
                target = lookup(state, row, letter)
                if target == 0
                    complete = false
                    break
                end
                row = Int(target)
            end
            complete && row == start && return true
        end
    end
    return false
end

function _partial_excluded_violation_columns(
    state::SearchState,
    excluded_words::Vector{Vector{Int}},
)::Bool
    for columns in excluded_words
        for start in 1:state.nrows
            row = start
            complete = true
            @inbounds for column in columns
                target = state.table[row, column]
                if target == 0
                    complete = false
                    break
                end
                row = Int(target)
            end
            complete && row == start && return true
        end
    end
    return false
end
