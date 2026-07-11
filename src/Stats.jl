"""
    SearchLimits(; max_nodes=nothing, max_classes=nothing, max_time=nothing)

Limits for a low-index search. `max_nodes` is the maximum number of serial
depth-first-search nodes that may be visited; zero is permitted and returns an
immediately incomplete result. `max_classes` stops after collecting the given
number of distinct classes, and `max_time` is a nonnegative wall-clock budget
in seconds checked at node boundaries. Stage-17 limits require `ntasks=1` so
partial results remain deterministic.
"""
struct SearchLimits
    max_nodes::Union{Nothing,Int}
    max_classes::Union{Nothing,Int}
    max_time::Union{Nothing,Float64}

    function SearchLimits(
        max_nodes::Union{Nothing,Int},
        max_classes::Union{Nothing,Int},
        max_time::Union{Nothing,Float64},
    )
        max_nodes === nothing || max_nodes >= 0 ||
            throw(ArgumentError("max_nodes must be nonnegative or nothing"))
        max_classes === nothing || max_classes >= 0 ||
            throw(ArgumentError("max_classes must be nonnegative or nothing"))
        max_time === nothing || (isfinite(max_time) && max_time >= 0.0) ||
            throw(ArgumentError("max_time must be finite, nonnegative, or nothing"))
        return new(max_nodes, max_classes, max_time)
    end
end

SearchLimits(max_nodes::Union{Nothing,Int}, max_classes::Union{Nothing,Int}) =
    SearchLimits(max_nodes, max_classes, nothing)

SearchLimits(max_nodes, max_classes) = SearchLimits(
    ;
    max_nodes=max_nodes,
    max_classes=max_classes,
)

SearchLimits(max_nodes, max_classes, max_time) = SearchLimits(
    ;
    max_nodes=max_nodes,
    max_classes=max_classes,
    max_time=max_time,
)

function _normalize_optional_search_limit(value, description::AbstractString)
    value === nothing && return nothing
    value isa Integer && !(value isa Bool) ||
        throw(ArgumentError("$description must be an integer count or nothing"))
    normalized = _integer_count_as_int(value, description)
    normalized >= 0 ||
        throw(ArgumentError("$description must be nonnegative or nothing"))
    return normalized
end

function SearchLimits(; max_nodes=nothing, max_classes=nothing, max_time=nothing)
    normalized_nodes = _normalize_optional_search_limit(max_nodes, "max_nodes")
    normalized_classes =
        _normalize_optional_search_limit(max_classes, "max_classes")
    normalized_time = if max_time === nothing
        nothing
    elseif max_time isa Real && !(max_time isa Bool)
        Float64(max_time)
    else
        throw(ArgumentError("max_time must be a real number or nothing"))
    end
    return SearchLimits(normalized_nodes, normalized_classes, normalized_time)
end

"""Thread-safe cooperative cancellation flag for a low-index search."""
struct SearchCancellationToken
    cancelled::Threads.Atomic{Bool}
end

SearchCancellationToken() = SearchCancellationToken(Threads.Atomic{Bool}(false))

function cancel!(token::SearchCancellationToken)
    token.cancelled[] = true
    return token
end

is_cancelled(token::SearchCancellationToken)::Bool = token.cancelled[]

"""
    LowIndexStats

Immutable statistics for one public search call.

- `nodes_visited`: admitted serial DFS nodes, including the root when visited.
- `branch_attempts`: existing-target and new-target assignments attempted.
- `assignments`: successful branch plus forced propagation assignments.
- `forced_assignments`: assignments forced by equation propagation.
- `complete_candidates`: complete rooted tables sent to validation.
- `valid_rooted_tables`: complete candidates accepted by validation.
- `conjugacy_classes_found`: distinct canonical classes returned.
- `duplicates_removed`: valid rooted tables merged into an existing class.
- `assignment_conflicts`: branch or propagation assignment conflicts.
- `relator_contradictions`: branches rejected by a relator equation or check.
- `required_contradictions`: branches rejected by a required-word equation or
  check.
- `excluded_rejections`: complete candidates, or an impossible problem,
  rejected by excluded-word semantics.
- `index_rejections`: complete candidates rejected by index constraints.
- `canonicalizations`: valid rooted tables canonicalized by the collector.
- `max_depth`: greatest visited DFS depth, with the root at depth zero.
- `peak_nrows`: greatest active coset count at a visited node.
- `seed_count`: independent prepared subtrees handed to workers; it is one on
  the direct serial path.
- `worker_tasks`: task-owned search workers; it is one on the direct serial
  path and equals the validated `ntasks` request on the parallel path.
- `julia_threads_available`: Julia threads visible to the process. This is
  execution metadata, not a claim that every thread was occupied.
- `elapsed_seconds`: wall-clock assembly and search time in seconds.
"""
struct LowIndexStats
    nodes_visited::Int
    branch_attempts::Int
    assignments::Int
    forced_assignments::Int

    complete_candidates::Int
    valid_rooted_tables::Int
    conjugacy_classes_found::Int
    duplicates_removed::Int

    assignment_conflicts::Int
    relator_contradictions::Int
    required_contradictions::Int
    excluded_rejections::Int
    index_rejections::Int

    canonicalizations::Int
    max_depth::Int
    peak_nrows::Int

    seed_count::Int
    worker_tasks::Int
    julia_threads_available::Int

    elapsed_seconds::Float64
end

const _SEARCH_STATUS_REASONS = (
    :completed,
    :node_limit,
    :class_limit,
    :time_limit,
    :cancelled,
    :checkpointed,
)

"""
    SearchStatus(complete, reason)

Completion status for a low-index search. The implemented paths produce
`:completed` and the explicit limit, cancellation, or checkpoint reason.
`complete` is true exactly when `reason == :completed`.
"""
struct SearchStatus
    complete::Bool
    reason::Symbol

    function SearchStatus(complete::Bool, reason::Symbol)
        reason in _SEARCH_STATUS_REASONS ||
            throw(ArgumentError("unsupported search status reason $reason"))
        complete == (reason === :completed) || throw(
            ArgumentError("complete must be true exactly for reason :completed"),
        )
        return new(complete, reason)
    end
end

"""
Mutable counters owned by one serial search or one parallel worker/prefix.
This internal type retains the stage-5 field names used by low-level regression
tests; public callers receive an immutable aggregated `LowIndexStats` snapshot
instead.
"""
mutable struct SerialSearchStats
    nodes_visited::Int
    branch_attempts::Int
    branch_conflicts::Int
    contradictions::Int
    complete_candidates::Int
    invalid_candidates::Int
    accepted_tables::Int
    propagation::PropagationStats

    branch_assignments::Int
    validation_relator_contradictions::Int
    validation_required_contradictions::Int
    excluded_rejections::Int
    index_rejections::Int
    canonicalizations::Int
    duplicates_removed::Int
    max_depth::Int
    peak_nrows::Int
    termination_reason::Symbol
end

SerialSearchStats() = SerialSearchStats(
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    PropagationStats(),
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    :completed,
)

mutable struct SerialSearchControl
    max_nodes::Union{Nothing,Int}
    max_classes::Union{Nothing,Int}
    deadline_ns::Union{Nothing,UInt64}
    cancellation_token::Union{Nothing,SearchCancellationToken}
    classes_found::Int
    stopped::Bool
    reason::Symbol
end

function SerialSearchControl(
    limits::SearchLimits,
    cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
    classes_found::Int=0,
)
    classes_found >= 0 || throw(ArgumentError("classes_found must be nonnegative"))
    deadline_ns = if limits.max_time === nothing
        nothing
    else
        raw_budget_ns = limits.max_time * 1.0e9
        isfinite(raw_budget_ns) || throw(ArgumentError("max_time is too large"))
        budget_ns = try
            UInt64(floor(raw_budget_ns))
        catch exception
            if exception isa InexactError ||
               exception isa OverflowError ||
               exception isa DomainError
                throw(ArgumentError("max_time is too large"))
            end
            rethrow()
        end
        now = time_ns()
        typemax(UInt64) - now >= budget_ns ||
            throw(ArgumentError("max_time is too large"))
        now + budget_ns
    end
    return SerialSearchControl(
        limits.max_nodes,
        limits.max_classes,
        deadline_ns,
        cancellation_token,
        classes_found,
        false,
        :completed,
    )
end

function _accumulate_propagation_stats!(
    destination::PropagationStats,
    source::PropagationStats,
)
    destination.passes += source.passes
    destination.equation_scans += source.equation_scans
    destination.forced_assignments += source.forced_assignments
    destination.assignment_conflicts += source.assignment_conflicts
    destination.contradictions += source.contradictions
    destination.relator_contradictions += source.relator_contradictions
    destination.required_contradictions += source.required_contradictions
    return destination
end

function _accumulate_serial_stats!(
    destination::SerialSearchStats,
    source::SerialSearchStats,
)
    destination.nodes_visited += source.nodes_visited
    destination.branch_attempts += source.branch_attempts
    destination.branch_conflicts += source.branch_conflicts
    destination.contradictions += source.contradictions
    destination.complete_candidates += source.complete_candidates
    destination.invalid_candidates += source.invalid_candidates
    destination.accepted_tables += source.accepted_tables
    _accumulate_propagation_stats!(destination.propagation, source.propagation)
    destination.branch_assignments += source.branch_assignments
    destination.validation_relator_contradictions +=
        source.validation_relator_contradictions
    destination.validation_required_contradictions +=
        source.validation_required_contradictions
    destination.excluded_rejections += source.excluded_rejections
    destination.index_rejections += source.index_rejections
    destination.canonicalizations += source.canonicalizations
    destination.duplicates_removed += source.duplicates_removed
    destination.max_depth = max(destination.max_depth, source.max_depth)
    destination.peak_nrows = max(destination.peak_nrows, source.peak_nrows)
    source.termination_reason === :completed ||
        (destination.termination_reason = source.termination_reason)
    return destination
end

function _freeze_low_index_stats(
    stats::SerialSearchStats,
    class_count::Int,
    elapsed_seconds::Float64,
    ;
    seed_count::Int=1,
    worker_tasks::Int=1,
)::LowIndexStats
    seed_count >= 0 || throw(ArgumentError("seed_count must be nonnegative"))
    worker_tasks >= 1 || throw(ArgumentError("worker_tasks must be positive"))
    stats.canonicalizations == stats.accepted_tables || error(
        "result collection statistics disagree: " *
        "$(stats.canonicalizations) canonicalizations for " *
        "$(stats.accepted_tables) valid tables",
    )
    stats.duplicates_removed == stats.accepted_tables - class_count || error(
        "result deduplication statistics disagree with the final class count",
    )

    return LowIndexStats(
        stats.nodes_visited,
        stats.branch_attempts,
        stats.branch_assignments + stats.propagation.forced_assignments,
        stats.propagation.forced_assignments,
        stats.complete_candidates,
        stats.accepted_tables,
        class_count,
        stats.duplicates_removed,
        stats.branch_conflicts + stats.propagation.assignment_conflicts,
        stats.propagation.relator_contradictions +
        stats.validation_relator_contradictions,
        stats.propagation.required_contradictions +
        stats.validation_required_contradictions,
        stats.excluded_rejections,
        stats.index_rejections,
        stats.canonicalizations,
        stats.max_depth,
        stats.peak_nrows,
        seed_count,
        worker_tasks,
        Threads.nthreads(),
        elapsed_seconds,
    )
end

function Base.show(io::IO, limits::SearchLimits)
    print(
        io,
        "SearchLimits(max_nodes=",
        repr(limits.max_nodes),
        ", max_classes=",
        repr(limits.max_classes),
        ", max_time=",
        repr(limits.max_time),
        ")",
    )
end

function Base.show(io::IO, status::SearchStatus)
    print(
        io,
        "SearchStatus(complete=",
        status.complete,
        ", reason=:",
        status.reason,
        ")",
    )
end

function Base.show(io::IO, stats::LowIndexStats)
    print(
        io,
        "LowIndexStats(nodes_visited=",
        stats.nodes_visited,
        ", classes=",
        stats.conjugacy_classes_found,
        ", elapsed_seconds=",
        stats.elapsed_seconds,
        ")",
    )
end
