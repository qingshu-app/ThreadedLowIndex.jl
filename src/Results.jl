struct _CopiedLowIndexTableClass end

function _copy_table_as_cosets(
    table::AbstractMatrix{<:Integer},
)::Matrix{Coset}
    copied = Matrix{Coset}(undef, size(table)...)
    for row in axes(table, 1)
        for column in axes(table, 2)
            value = _integer_as_int(table[row, column], "table entry")
            typemin(Coset) <= value <= typemax(Coset) ||
                throw(ArgumentError("table entry must fit in Int32"))
            copied[row, column] = Coset(value)
        end
    end
    return copied
end

"""
    LowIndexTableClass(table, canonical_key)

A conjugacy-class result containing a copied rooted-standard witness table and
its content-based canonical conjugacy key. The witness is not replaced by the
rerooted table that produced the key.
"""
struct LowIndexTableClass
    table::Matrix{Coset}
    canonical_key::CanonicalKey

    function LowIndexTableClass(
        table::Matrix{Coset},
        canonical_key::CanonicalKey,
        ::_CopiedLowIndexTableClass,
    )
        return new(table, canonical_key)
    end
end

"""
    LowIndexSearchResult

Final result of a public low-index search. `classes` are deterministic pure
Julia table-class representatives, `stats` is an immutable snapshot, and
`status.complete` states whether the returned classes are a complete
classification for the requested bounds.
"""
struct LowIndexSearchResult
    classes::Vector{LowIndexTableClass}
    stats::LowIndexStats
    status::SearchStatus

    function LowIndexSearchResult(
        classes::Vector{LowIndexTableClass},
        stats::LowIndexStats,
        status::SearchStatus,
    )
        length(classes) == stats.conjugacy_classes_found || throw(
            ArgumentError(
                "class vector length does not match conjugacy_classes_found",
            ),
        )
        return new(copy(classes), stats, status)
    end
end

Base.length(result::LowIndexSearchResult) = length(result.classes)
Base.eltype(::Type{LowIndexSearchResult}) = LowIndexTableClass
Base.iterate(result::LowIndexSearchResult) = iterate(result.classes)
Base.iterate(result::LowIndexSearchResult, state) = iterate(result.classes, state)

function _new_table_class(
    table::AbstractMatrix{<:Integer},
    canonical_key::CanonicalKey,
)::LowIndexTableClass
    copied_table = _copy_table_as_cosets(table)
    copied_key = CanonicalKey(
        canonical_key.nrows,
        canonical_key.ncols,
        canonical_key.data,
    )
    return LowIndexTableClass(copied_table, copied_key, _CopiedLowIndexTableClass())
end

function _new_table_class_with_owned_key(
    table::AbstractMatrix{<:Integer},
    canonical_key::CanonicalKey,
)::LowIndexTableClass
    copied_table = _copy_table_as_cosets(table)
    return LowIndexTableClass(
        copied_table,
        canonical_key,
        _CopiedLowIndexTableClass(),
    )
end

function LowIndexTableClass(
    table::AbstractMatrix{<:Integer},
    canonical_key::CanonicalKey,
)
    size(table) == (canonical_key.nrows, canonical_key.ncols) ||
        throw(DimensionMismatch("table dimensions do not match the canonical key"))
    rooted_standard_invariant(table) ||
        throw(ArgumentError("result witness must use rooted standard numbering"))
    computed_key = canonical_conjugacy_key(table)
    computed_key == canonical_key ||
        throw(ArgumentError("canonical key does not describe the supplied table"))
    return _new_table_class(table, canonical_key)
end

"""
    subgroup_index(result)::Int

Return the index represented by a table-class witness.
"""
subgroup_index(result::LowIndexTableClass)::Int = size(result.table, 1)

"""
    number_of_generators(result)::Int

Return the number of ordered presentation generators represented by the table.
"""
number_of_generators(result::LowIndexTableClass)::Int = size(result.table, 2) ÷ 2

"""
Internal conjugacy-class collector keyed by complete canonical content.
"""
mutable struct ResultCollector
    by_key::Dict{CanonicalKey,LowIndexTableClass}
    canonical_workspace::CanonicalWorkspace
    on_class::Union{Nothing,Function}
end

function ResultCollector(on_class=nothing)
    on_class === nothing || on_class isa Function ||
        throw(ArgumentError("on_class must be a function or nothing"))
    return ResultCollector(
        Dict{CanonicalKey,LowIndexTableClass}(),
        CanonicalWorkspace(),
        on_class,
    )
end

function _table_row_major_less(
    left::AbstractMatrix{<:Integer},
    right::AbstractMatrix{<:Integer},
)::Bool
    size(left) == size(right) ||
        throw(DimensionMismatch("row-major table comparison requires equal sizes"))
    for row in axes(left, 1)
        for column in axes(left, 2)
            left_value = left[row, column]
            right_value = right[row, column]
            left_value == right_value || return isless(left_value, right_value)
        end
    end
    return false
end

"""
    add_table_class!(collector, table)::Symbol

Insert a complete rooted-standard witness. Return `:inserted` for a new
conjugacy class, `:replaced` when the same class receives a lexicographically
smaller rooted witness, and `:duplicate` otherwise.
"""
function add_table_class!(
    collector::ResultCollector,
    table::AbstractMatrix{<:Integer},
)::Symbol
    rooted_standard_invariant(table) ||
        throw(ArgumentError("collector input must be a rooted-standard table"))
    key = canonical_conjugacy_key(table, collector.canonical_workspace)
    existing = get(collector.by_key, key, nothing)

    if existing === nothing
        candidate = _new_table_class_with_owned_key(table, key)
        collector.by_key[key] = candidate
        if collector.on_class !== nothing
            collector.on_class(_new_table_class(candidate.table, candidate.canonical_key))
        end
        return :inserted
    end

    if _table_row_major_less(table, existing.table)
        candidate = _new_table_class_with_owned_key(table, key)
        collector.by_key[key] = candidate
        return :replaced
    end
    return :duplicate
end

function _add_validated_table_class!(
    collector::ResultCollector,
    table::AbstractMatrix{Coset},
)::Symbol
    row_count, column_count = size(table)
    data = _canonical_conjugacy_data_validated!(
        table,
        collector.canonical_workspace,
        row_count,
        column_count,
    )
    key = CanonicalKey(row_count, column_count, data)
    existing = get(collector.by_key, key, nothing)

    if existing === nothing
        candidate = _new_table_class_with_owned_key(table, key)
        collector.by_key[key] = candidate
        if collector.on_class !== nothing
            collector.on_class(_new_table_class(candidate.table, key))
        end
        return :inserted
    end

    if _table_row_major_less(table, existing.table)
        candidate = _new_table_class_with_owned_key(table, key)
        collector.by_key[key] = candidate
        return :replaced
    end
    return :duplicate
end


function _merge_owned_table_class!(
    collector::ResultCollector,
    result::LowIndexTableClass,
)::Symbol
    key = result.canonical_key
    existing = get(collector.by_key, key, nothing)
    if existing === nothing
        collector.by_key[key] = result
        return :inserted
    end
    if _table_row_major_less(result.table, existing.table)
        collector.by_key[key] = result
        return :replaced
    end
    return :duplicate
end

function _drain_result_collector!(
    destination::ResultCollector,
    source::ResultCollector,
)
    destination === source &&
        throw(ArgumentError("cannot destructively merge a collector into itself"))
    destination.on_class === nothing || error(
        "destructive collector merge does not support callbacks",
    )
    source.on_class === nothing || error(
        "a callback-owned collector cannot be destructively merged",
    )
    for result in values(source.by_key)
        _merge_owned_table_class!(destination, result)
    end
    empty!(source.by_key)
    return destination
end

function _merge_table_class!(
    collector::ResultCollector,
    result::LowIndexTableClass,
)::Symbol
    key = result.canonical_key
    existing = get(collector.by_key, key, nothing)
    candidate = _new_table_class(result.table, key)

    if existing === nothing
        collector.by_key[candidate.canonical_key] = candidate
        return :inserted
    end

    if _table_row_major_less(candidate.table, existing.table)
        collector.by_key[candidate.canonical_key] = candidate
        return :replaced
    end
    return :duplicate
end

function _merge_result_collector!(
    destination::ResultCollector,
    source::ResultCollector,
)
    for result in result_classes(source)
        _merge_table_class!(destination, result)
    end
    return destination
end

_collect_complete_table!(collector::ResultCollector, table) =
    add_table_class!(collector, table)

_collect_validated_complete_table!(
    collector::ResultCollector,
    table::AbstractMatrix{Coset},
) = _add_validated_table_class!(collector, table)

function _class_result_less(
    left::LowIndexTableClass,
    right::LowIndexTableClass,
)::Bool
    left_index = subgroup_index(left)
    right_index = subgroup_index(right)
    left_index != right_index && return left_index < right_index
    return isless(left.canonical_key, right.canonical_key)
end

"""
    result_classes(collector)::Vector{LowIndexTableClass}

Return collected classes deterministically sorted by `(index, canonical_key)`.
"""
function result_classes(collector::ResultCollector)::Vector{LowIndexTableClass}
    classes = collect(values(collector.by_key))
    sort!(classes; lt=_class_result_less)
    return classes
end

function _verify_result_classes!(
    classes::Vector{LowIndexTableClass},
    problem::SearchProblem,
)
    for (index, result) in enumerate(classes)
        report = validate_complete_table(
            result.table,
            problem;
            require_standard=true,
        )
        report.valid || error(
            "result class $index failed final verification: $(report.reason)",
        )
        canonical_conjugacy_key(result.table) == result.canonical_key || error(
            "result class $index has a stale canonical key",
        )
    end
    return nothing
end

const _SEARCH_TASK_WARNING_THRESHOLD = 4096

function _normalize_search_task_count(ntasks::Integer)::Int
    ntasks isa Bool &&
        throw(ArgumentError("ntasks must be an integer task count"))
    requested_tasks = _integer_count_as_int(ntasks, "ntasks")
    requested_tasks >= 1 || throw(ArgumentError("ntasks must be positive"))
    if requested_tasks > _SEARCH_TASK_WARNING_THRESHOLD
        @warn "large ntasks request accepted. Creating and scheduling this many task-owned workers, seed chunks, and collectors can consume substantial CPU time and memory." requested_ntasks=requested_tasks warning_threshold=_SEARCH_TASK_WARNING_THRESHOLD julia_threads=Threads.nthreads(:default)
    end
    return requested_tasks
end

"""
    low_index_table_classes(presentation, max_index; kwargs...)

Run the deterministic low-index search and return a `LowIndexSearchResult`.
Constraint words use the package's signed-integer convention. `ntasks=1`
selects the serial reference path; larger values use task-owned, seed-based
workers and a deterministic serial merge. Node, class, time, cancellation, and
class-callback controls require `ntasks=1` and return a partial result with
`status.complete == false` when stopped. `on_class` is invoked synchronously
once for each newly discovered conjugacy key, with an owned valid witness copy.
A later duplicate can replace the final stored witness with a smaller rooted
representative, but the streamed key remains the same. The final
`LowIndexSearchResult` is itself iterable in deterministic class order.
When `verify_results` is true, every returned class is independently
revalidated after final assembly.
`backend=:trail` reuses one rollback state per serial search or worker;
`backend=:copy` retains the copy-state correctness reference. The default
`incremental=true` selects the stage-16 worklist propagation and low-risk
partial pruning; `incremental=false` retains full-rescan propagation for
result-set regression comparisons.
"""
function low_index_table_classes(
    presentation::PresentationData,
    max_index::Integer;
    exact_index::Union{Nothing,Integer}=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks::Integer=Threads.nthreads(:default),
    backend=:trail,
    incremental::Bool=true,
    verify_results::Bool=true,
    limits::SearchLimits=SearchLimits(),
    cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
    on_class=nothing,
)::LowIndexSearchResult
    requested_tasks = _normalize_search_task_count(ntasks)
    normalized_backend = _normalize_search_backend(backend)
    on_class === nothing || on_class isa Function ||
        throw(ArgumentError("on_class must be a function or nothing"))
    serial_control_requested = limits.max_nodes !== nothing ||
                               limits.max_classes !== nothing ||
                               limits.max_time !== nothing ||
                               cancellation_token !== nothing ||
                               on_class !== nothing
    requested_tasks == 1 || !serial_control_requested || throw(
        ArgumentError(
            "limits, cancellation, and on_class currently require ntasks=1",
        ),
    )

    started_ns = time_ns()
    problem = SearchProblem(
        presentation,
        max_index;
        exact_index=exact_index,
        required_words=required_words,
        excluded_words=excluded_words,
    )
    collector, stats, seed_count, worker_tasks = if requested_tasks == 1
        serial_collector = ResultCollector(on_class)
        serial_stats = SerialSearchStats()
        state = SearchState(problem.max_index, presentation.ngens)
        if normalized_backend === :copy
            search_serial!(
                serial_collector,
                state,
                problem,
                serial_stats,
                limits;
                incremental=incremental,
                cancellation_token=cancellation_token,
            )
        else
            search_trail!(
                serial_collector,
                state,
                problem,
                serial_stats,
                Trail(),
                limits;
                incremental=incremental,
                cancellation_token=cancellation_token,
            )
        end
        (serial_collector, serial_stats, 1, 1)
    else
        parallel = _search_parallel(
            problem,
            requested_tasks,
            normalized_backend,
            incremental,
        )
        (
            parallel.collector,
            parallel.stats,
            parallel.seed_count,
            parallel.worker_tasks,
        )
    end
    classes = result_classes(collector)
    verify_results && _verify_result_classes!(classes, problem)

    elapsed_seconds = Float64(time_ns() - started_ns) / 1.0e9
    final_stats = _freeze_low_index_stats(
        stats,
        length(classes),
        elapsed_seconds;
        seed_count=seed_count,
        worker_tasks=worker_tasks,
    )
    reason = stats.termination_reason
    status = SearchStatus(reason === :completed, reason)
    return LowIndexSearchResult(classes, final_stats, status)
end

function Base.summary(io::IO, result::LowIndexSearchResult)
    print(io, length(result.classes), "-class LowIndexSearchResult")
end

function Base.show(io::IO, result::LowIndexSearchResult)
    print(
        io,
        "LowIndexSearchResult(classes=",
        length(result.classes),
        ", complete=",
        result.status.complete,
        ", reason=:",
        result.status.reason,
        ", nodes_visited=",
        result.stats.nodes_visited,
        ")",
    )
end

function Base.show(
    io::IO,
    ::MIME"text/plain",
    result::LowIndexSearchResult,
)
    summary(io, result)
    print(
        io,
        "\n  status: ",
        result.status,
        "\n  stats: ",
        result.stats,
    )
end
