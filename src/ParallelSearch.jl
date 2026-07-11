"""
One deterministic parallel-search seed. `state` has already been counted,
propagated to a fixpoint, checked for contradictions, and found incomplete.
Its remaining branch subtree is owned by exactly one worker task.
"""
struct SearchSeed
    state::SearchState
    depth::Int
end

struct SeedGenerationResult
    seeds::Vector{SearchSeed}
    collector::ResultCollector
    stats::SerialSearchStats
end

struct WorkerSearchResult
    collector::ResultCollector
    stats::SerialSearchStats
end

struct ParallelSearchOutcome
    collector::ResultCollector
    stats::SerialSearchStats
    seed_count::Int
    worker_tasks::Int
end

function _parallel_seed_target(ntasks::Int)::Int
    ntasks <= typemax(Int) ÷ 8 ||
        throw(ArgumentError("ntasks is too large to size the seed frontier"))
    return max(32, 8 * ntasks)
end

function _prepare_seed_child!(
    frontier::Vector{SearchSeed},
    collector::ResultCollector,
    child::SearchState,
    problem::SearchProblem,
    stats::SerialSearchStats,
    control::SerialSearchControl,
    depth::Int,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    preparation = _prepare_search_node!(
        collector,
        child,
        problem,
        stats,
        control,
        depth,
        nothing,
        kernel,
        workspace,
    )
    preparation === SearchNodeStopped &&
        error("unlimited seed generation stopped unexpectedly")
    preparation === SearchNodeBranching &&
        push!(frontier, SearchSeed(child, depth))
    return nothing
end

function _expand_prepared_seed!(
    frontier::Vector{SearchSeed},
    seed::SearchSeed,
    collector::ResultCollector,
    problem::SearchProblem,
    stats::SerialSearchStats,
    index_limit::Int,
    control::SerialSearchControl,
    kernel::SearchKernel,
    workspace::SearchExecutionWorkspace,
)
    state = seed.state
    rooted_standard_invariant(state) ||
        error("seed expansion received a non-standard state")
    branch_cell = first_undefined(state)
    branch_cell === nothing && error("seed expansion received a complete state")

    row, column = branch_cell
    active_rows = state.nrows
    child_depth = seed.depth + 1

    for target in 1:active_rows
        _admit_serial_node!(stats, control) ||
            error("unlimited seed generation reached a node limit")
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
            _prepare_seed_child!(
                frontier,
                collector,
                child,
                problem,
                stats,
                control,
                child_depth,
                kernel,
                workspace,
            )
        elseif assignment == AssignmentConflict
            _record_branch_conflict!(stats)
        else
            error("seed existing-target branch returned status $assignment")
        end
    end

    if state.nrows < index_limit
        _admit_serial_node!(stats, control) ||
            error("unlimited seed generation reached a node limit")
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
            _prepare_seed_child!(
                frontier,
                collector,
                child,
                problem,
                stats,
                control,
                child_depth,
                kernel,
                workspace,
            )
        elseif assignment == AssignmentConflict
            _record_branch_conflict!(stats)
        elseif assignment != AssignmentIndexLimit
            error("seed new-target branch returned status $assignment")
        end
    end
    return nothing
end

"""
    generate_search_seeds(problem, seed_target)::SeedGenerationResult

Build a deterministic breadth-first frontier. Every returned seed is a
consistent, propagated, incomplete state. Terminal candidates encountered
while building the frontier are retained in the returned prefix collector;
contradictory states are counted but never enqueued.
"""
function generate_search_seeds(
    problem::SearchProblem,
    seed_target::Integer,
    ;
    incremental::Bool=true,
)::SeedGenerationResult
    seed_target isa Bool &&
        throw(ArgumentError("seed_target must be an integer count"))
    target = _integer_count_as_int(seed_target, "seed target")
    target >= 1 || throw(ArgumentError("seed_target must be positive"))

    collector = ResultCollector()
    stats = SerialSearchStats()
    control = SerialSearchControl(SearchLimits())
    state = SearchState(problem.max_index, problem.presentation.ngens)
    index_limit = _effective_index_limit(problem)
    kernel = SearchKernel(problem, incremental)
    workspace = SearchExecutionWorkspace(problem, kernel)

    frontier = SearchSeed[]
    sizehint!(frontier, _bounded_sizehint(target))
    preparation = _prepare_search_node!(
        collector,
        state,
        problem,
        stats,
        control,
        0,
        nothing,
        kernel,
        workspace,
    )
    preparation === SearchNodeStopped &&
        error("unlimited seed generation stopped at the root")
    preparation === SearchNodeBranching && push!(frontier, SearchSeed(state, 0))

    head = 1
    while head <= length(frontier) && length(frontier) - head + 1 < target
        seed = frontier[head]
        head += 1
        _expand_prepared_seed!(
            frontier,
            seed,
            collector,
            problem,
            stats,
            index_limit,
            control,
            kernel,
            workspace,
        )
    end

    seeds = head <= length(frontier) ? frontier[head:end] : SearchSeed[]
    for seed in seeds
        rooted_standard_invariant(seed.state) ||
            error("seed generation produced a non-standard boundary state")
    end
    stats.termination_reason = :completed
    return SeedGenerationResult(seeds, collector, stats)
end

function _partition_search_seeds(
    seeds::Vector{SearchSeed},
    ntasks::Int,
)::Vector{Vector{SearchSeed}}
    ntasks >= 1 || throw(ArgumentError("ntasks must be positive"))
    chunks = [SearchSeed[] for _ in 1:ntasks]
    chunk_capacity = cld(length(seeds), ntasks)
    foreach(chunk -> sizehint!(chunk, chunk_capacity), chunks)
    for (index, seed) in enumerate(seeds)
        push!(chunks[mod1(index, ntasks)], seed)
    end
    return chunks
end

function _run_seed_chunk(
    seeds::Vector{SearchSeed},
    problem::SearchProblem,
    backend::Symbol=:trail,
    kernel::SearchKernel=SearchKernel(problem),
)::WorkerSearchResult
    normalized_backend = _normalize_search_backend(backend)
    collector = ResultCollector()
    stats = SerialSearchStats()
    control = SerialSearchControl(SearchLimits())
    index_limit = _effective_index_limit(problem)
    trail = Trail()
    trail_capacity = _checked_int_mul(
        problem.max_index,
        2 * problem.presentation.ngens,
        "parallel trail capacity",
    )
    sizehint!(trail.records, _bounded_sizehint(trail_capacity))
    workspace = SearchExecutionWorkspace(problem, kernel)

    for seed in seeds
        rooted_standard_invariant(seed.state) ||
            error("worker received a non-standard seed boundary state")
        if normalized_backend === :copy
            _search_prepared_node!(
                collector,
                seed.state,
                problem,
                stats,
                index_limit,
                control,
                seed.depth,
                kernel,
                workspace,
            )
        else
            _search_prepared_node_trail!(
                collector,
                seed.state,
                trail,
                problem,
                stats,
                index_limit,
                control,
                seed.depth,
                kernel,
                workspace,
            )
            isempty(trail) ||
                error("worker seed returned with pending undo records")
        end
        control.stopped && error("unlimited worker search stopped unexpectedly")
    end
    stats.termination_reason = :completed
    return WorkerSearchResult(collector, stats)
end

function _search_parallel(
    problem::SearchProblem,
    ntasks::Int,
    backend::Symbol,
    incremental::Bool,
)::ParallelSearchOutcome
    ntasks >= 2 || throw(ArgumentError("parallel search requires ntasks >= 2"))
    normalized_backend = _normalize_search_backend(backend)
    kernel = SearchKernel(problem, incremental)
    seed_generation = generate_search_seeds(
        problem,
        _parallel_seed_target(ntasks),
        incremental=incremental,
    )
    chunks = _partition_search_seeds(seed_generation.seeds, ntasks)

    tasks = Task[]
    sizehint!(tasks, ntasks)
    for chunk in chunks
        task = let owned_chunk = chunk
            Threads.@spawn _run_seed_chunk(
                owned_chunk,
                problem,
                normalized_backend,
                kernel,
            )
        end
        push!(tasks, task)
    end

    worker_results = WorkerSearchResult[]
    sizehint!(worker_results, ntasks)
    for task in tasks
        push!(worker_results, fetch(task))
    end

    collector = ResultCollector()
    stats = SerialSearchStats()
    _drain_result_collector!(collector, seed_generation.collector)
    _accumulate_serial_stats!(stats, seed_generation.stats)
    for worker in worker_results
        _drain_result_collector!(collector, worker.collector)
        _accumulate_serial_stats!(stats, worker.stats)
    end

    stats.duplicates_removed = stats.accepted_tables - length(collector.by_key)
    stats.termination_reason = :completed
    return ParallelSearchOutcome(
        collector,
        stats,
        length(seed_generation.seeds),
        ntasks,
    )
end
