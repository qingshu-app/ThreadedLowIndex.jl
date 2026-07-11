"""
Internal stage-5 collector for complete rooted tables. Tables are intentionally
not deduplicated by conjugacy at this stage.
"""
mutable struct RawTableCollector
    tables::Vector{Matrix{Coset}}
end

RawTableCollector() = RawTableCollector(Matrix{Coset}[])

function _collect_complete_table!(collector::RawTableCollector, table)
    push!(collector.tables, copy(table))
    return :inserted
end

function _collect_validated_complete_table!(
    collector::RawTableCollector,
    table::AbstractMatrix{Coset},
)
    push!(collector.tables, copy(table))
    return :inserted
end

_effective_index_limit(problem::SearchProblem) =
    problem.exact_index === nothing ? problem.max_index : problem.exact_index

function _record_branch_conflict!(stats::SerialSearchStats)
    stats.branch_conflicts += 1
    stats.contradictions += 1
    return nothing
end

function _record_validation_rejection!(
    stats::SerialSearchStats,
    report::ValidationReport,
)
    if report.reason === :relator_failure
        stats.validation_relator_contradictions += 1
    elseif report.reason === :required_failure
        stats.validation_required_contradictions += 1
    elseif report.reason === :excluded_fixed_point ||
           report.reason === :impossible_problem
        stats.excluded_rejections += 1
    elseif report.reason === :max_index_exceeded ||
           report.reason === :exact_index_mismatch
        stats.index_rejections += 1
    end
    return nothing
end

function _admit_serial_node!(
    stats::SerialSearchStats,
    control::SerialSearchControl,
)::Bool
    control.stopped && return false
    if control.cancellation_token !== nothing &&
       is_cancelled(control.cancellation_token)
        control.stopped = true
        control.reason = :cancelled
        return false
    end
    if control.deadline_ns !== nothing && time_ns() >= control.deadline_ns
        control.stopped = true
        control.reason = :time_limit
        return false
    end
    if control.max_classes !== nothing &&
       control.classes_found >= control.max_classes
        control.stopped = true
        control.reason = :class_limit
        return false
    end
    if control.max_nodes !== nothing && stats.nodes_visited >= control.max_nodes
        control.stopped = true
        control.reason = :node_limit
        return false
    end
    return true
end

@enum SearchNodePreparation::UInt8 begin
    SearchNodeStopped
    SearchNodeFinished
    SearchNodeBranching
end

function _prepare_search_node!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    control::SerialSearchControl,
    depth::Int,
    trail::Union{Nothing,Trail},
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)::SearchNodePreparation
    _admit_serial_node!(stats, control) || return SearchNodeStopped
    stats.nodes_visited += 1
    stats.max_depth = max(stats.max_depth, depth)
    stats.peak_nrows = max(stats.peak_nrows, state.nrows)
    if kernel.audit_invariants
        rooted_standard_invariant(state) ||
            error("search received a non-standard rooted partial table")
    end

    propagation_ok = if kernel.incremental
        _propagate_incremental_compiled!(
            state,
            problem,
            stats.propagation,
            kernel.plan::IncrementalPropagationPlan,
            kernel.words,
            workspace.propagation::IncrementalPropagationWorkspace,
            trail,
        )
    else
        _propagate_compiled!(
            state,
            problem,
            stats.propagation,
            kernel.words,
            trail,
        )
    end
    if !propagation_ok
        stats.contradictions += 1
        problem.impossible && (stats.excluded_rejections += 1)
        return SearchNodeFinished
    end
    if kernel.audit_invariants
        rooted_standard_invariant(state) ||
            error("propagation violated rooted standard numbering")
    end

    if kernel.incremental &&
       _partial_excluded_violation_columns(state, kernel.words.excluded)
        stats.contradictions += 1
        stats.excluded_rejections += 1
        return SearchNodeFinished
    end

    branch_cell = first_undefined(state)
    if branch_cell === nothing
        stats.complete_candidates += 1
        if kernel.incremental &&
           problem.exact_index !== nothing &&
           state.nrows != problem.exact_index
            stats.invalid_candidates += 1
            stats.index_rejections += 1
            return SearchNodeFinished
        end
        table = active_table_view(state)
        report = _validate_complete_table(
            table,
            problem,
            workspace.validation;
            compiled_words=kernel.words,
            require_standard=true,
        )
        if report.valid
            collection_status = _collect_validated_complete_table!(collector, table)
            stats.accepted_tables += 1
            if collector isa ResultCollector
                stats.canonicalizations += 1
                collection_status === :inserted ||
                    (stats.duplicates_removed += 1)
                if collection_status === :inserted
                    control.classes_found += 1
                    if control.max_classes !== nothing &&
                       control.classes_found >= control.max_classes
                        control.stopped = true
                        control.reason = :class_limit
                    end
                end
            end
        else
            stats.invalid_candidates += 1
            _record_validation_rejection!(stats, report)
        end
        return SearchNodeFinished
    end
    return SearchNodeBranching
end

function _search_prepared_node_trail!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    trail::Trail,
    problem::SearchProblem,
    stats::SerialSearchStats,
    index_limit::Int,
    control::SerialSearchControl,
    depth::Int,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    if kernel.audit_invariants
        rooted_standard_invariant(state) ||
            error("prepared trail node is not rooted standard")
    end
    branch_cell = first_undefined(state)
    branch_cell === nothing && error("prepared trail node is already complete")

    row, column = branch_cell
    active_rows = state.nrows

    for target in 1:active_rows
        _admit_serial_node!(stats, control) || return nothing
        stats.branch_attempts += 1
        marker = mark_trail(state, trail)
        try
            assignment = _assign_existing_column_unchecked!(
                state,
                trail,
                row,
                column,
                target,
            )
            if assignment == AssignmentApplied ||
               assignment == AssignmentUnchanged
                assignment == AssignmentApplied &&
                    (stats.branch_assignments += 1)
                _search_trail_node!(
                    collector,
                    state,
                    trail,
                    problem,
                    stats,
                    index_limit,
                    control,
                    depth + 1,
                    kernel,
                    workspace,
                )
            elseif assignment == AssignmentConflict
                _record_branch_conflict!(stats)
            else
                error("trail existing-target branch returned status $assignment")
            end
        finally
            rollback!(state, trail, marker)
        end
        control.stopped && return nothing
    end

    if state.nrows < index_limit
        _admit_serial_node!(stats, control) || return nothing
        stats.branch_attempts += 1
        marker = mark_trail(state, trail)
        try
            assignment = _create_and_assign_column_unchecked!(
                state,
                trail,
                row,
                column,
                index_limit,
            )
            if assignment == AssignmentApplied
                stats.branch_assignments += 1
                _search_trail_node!(
                    collector,
                    state,
                    trail,
                    problem,
                    stats,
                    index_limit,
                    control,
                    depth + 1,
                    kernel,
                    workspace,
                )
            elseif assignment == AssignmentConflict
                _record_branch_conflict!(stats)
            elseif assignment != AssignmentIndexLimit
                error("trail new-target branch returned status $assignment")
            end
        finally
            rollback!(state, trail, marker)
        end
    end
    return nothing
end

function _search_trail_node!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    trail::Trail,
    problem::SearchProblem,
    stats::SerialSearchStats,
    index_limit::Int,
    control::SerialSearchControl,
    depth::Int,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    preparation = _prepare_search_node!(
        collector,
        state,
        problem,
        stats,
        control,
        depth,
        trail,
        kernel,
        workspace,
    )
    preparation === SearchNodeBranching || return nothing
    _search_prepared_node_trail!(
        collector,
        state,
        trail,
        problem,
        stats,
        index_limit,
        control,
        depth,
        kernel,
        workspace,
    )
    return nothing
end

function _search_prepared_node!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    index_limit::Int,
    control::SerialSearchControl,
    depth::Int,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    if kernel.audit_invariants
        rooted_standard_invariant(state) ||
            error("prepared search node is not rooted standard")
    end
    branch_cell = first_undefined(state)
    branch_cell === nothing && error("prepared search node is already complete")

    row, column = branch_cell
    active_rows = state.nrows

    for target in 1:active_rows
        _admit_serial_node!(stats, control) || return nothing
        stats.branch_attempts += 1
        child = copy_state(state)
        assignment = _assign_existing_column_unchecked!(
            child,
            row,
            column,
            target,
        )
        if assignment == AssignmentApplied || assignment == AssignmentUnchanged
            assignment == AssignmentApplied && (stats.branch_assignments += 1)
            _search_serial_node!(
                collector,
                child,
                problem,
                stats,
                index_limit,
                control,
                depth + 1,
                kernel,
                workspace,
            )
            control.stopped && return nothing
        elseif assignment == AssignmentConflict
            _record_branch_conflict!(stats)
        else
            error("existing-target branch returned unexpected status $assignment")
        end
    end

    if state.nrows < index_limit
        _admit_serial_node!(stats, control) || return nothing
        stats.branch_attempts += 1
        child = copy_state(state)
        assignment = _create_and_assign_column_unchecked!(
            child,
            row,
            column,
            index_limit,
        )
        if assignment == AssignmentApplied
            stats.branch_assignments += 1
            _search_serial_node!(
                collector,
                child,
                problem,
                stats,
                index_limit,
                control,
                depth + 1,
                kernel,
                workspace,
            )
        elseif assignment == AssignmentConflict
            _record_branch_conflict!(stats)
        elseif assignment != AssignmentIndexLimit
            error("new-target branch returned unexpected status $assignment")
        end
    end
    return nothing
end

function _search_serial_node!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    index_limit::Int,
    control::SerialSearchControl,
    depth::Int,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    preparation = _prepare_search_node!(
        collector,
        state,
        problem,
        stats,
        control,
        depth,
        nothing,
        kernel,
        workspace,
    )
    preparation === SearchNodeBranching || return nothing
    _search_prepared_node!(
        collector,
        state,
        problem,
        stats,
        index_limit,
        control,
        depth,
        kernel,
        workspace,
    )
    return nothing
end

"""
    search_serial!(collector, state, problem, stats, limits=nothing)

Run the deterministic copy-state depth-first search and append validated
rooted-standard complete tables to either the stage-5 raw collector or the
stage-6 conjugacy-class collector. Existing targets are tried in ascending
order before the sole new target `nrows + 1`. `limits` may be `nothing` or
`SearchLimits`; node, class, time, and cancellation controls are checked at
node boundaries for the public class collector.
"""
function _normalize_search_limits(limits)::SearchLimits
    return if limits === nothing
        SearchLimits()
    elseif limits isa SearchLimits
        limits
    else
        throw(ArgumentError("limits must be nothing or SearchLimits"))
    end
end

function _normalize_search_backend(backend)::Symbol
    backend isa Symbol ||
        throw(ArgumentError("backend must be :copy or :trail"))
    backend === :copy || backend === :trail ||
        throw(ArgumentError("backend must be :copy or :trail"))
    return backend
end

function _validate_search_boundary(
    state::SearchState,
    problem::SearchProblem,
)::Int
    expected_columns = 2 * problem.presentation.ngens
    size(state.table, 2) == expected_columns || throw(
        DimensionMismatch(
            "state has $(size(state.table, 2)) columns; expected $expected_columns",
        ),
    )
    index_limit = _effective_index_limit(problem)
    index_limit <= size(state.table, 1) || throw(
        DimensionMismatch(
            "effective index limit $index_limit exceeds state capacity " *
            "$(size(state.table, 1))",
        ),
    )
    state.nrows <= index_limit ||
        throw(ArgumentError("active rows already exceed the effective index limit"))
    rooted_standard_invariant(state) ||
        throw(ArgumentError("initial state is not rooted standard"))
    return index_limit
end

function search_serial!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    limits=nothing,
    ;
    incremental::Bool=true,
    cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
)
    search_limits = _normalize_search_limits(limits)
    index_limit = _validate_search_boundary(state, problem)

    stats.termination_reason = :completed
    initial_classes = collector isa ResultCollector ? length(collector.by_key) : 0
    control = SerialSearchControl(
        search_limits,
        cancellation_token,
        initial_classes,
    )
    kernel = SearchKernel(problem, incremental)
    workspace = SearchExecutionWorkspace(problem, kernel)
    _search_serial_node!(
        collector,
        state,
        problem,
        stats,
        index_limit,
        control,
        0,
        kernel,
        workspace,
    )
    stats.termination_reason = control.reason
    return collector
end

"""
    search_trail!(collector, state, problem, stats, trail=Trail(), limits=nothing)

Run the same deterministic depth-first search as [`search_serial!`](@ref), but
reuse one mutable state and restore every branch through a task-owned `Trail`.
The supplied trail must be empty on entry and is empty again after every
completed child subtree.
"""
function search_trail!(
    collector::Union{RawTableCollector,ResultCollector},
    state::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    trail::Trail=Trail(),
    limits=nothing,
    ;
    incremental::Bool=true,
    cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
)
    isempty(trail) || throw(ArgumentError("trail must be empty on search entry"))
    search_limits = _normalize_search_limits(limits)
    index_limit = _validate_search_boundary(state, problem)

    stats.termination_reason = :completed
    initial_classes = collector isa ResultCollector ? length(collector.by_key) : 0
    control = SerialSearchControl(
        search_limits,
        cancellation_token,
        initial_classes,
    )
    kernel = SearchKernel(problem, incremental)
    workspace = SearchExecutionWorkspace(problem, kernel)
    _sizehint_trail!(trail, state)
    root_marker = mark_trail(state, trail)
    try
        _search_trail_node!(
            collector,
            state,
            trail,
            problem,
            stats,
            index_limit,
            control,
            0,
            kernel,
            workspace,
        )
    finally
        rollback!(state, trail, root_marker)
    end
    stats.termination_reason = control.reason
    isempty(trail) || error("trail search returned with pending undo records")
    return collector
end
