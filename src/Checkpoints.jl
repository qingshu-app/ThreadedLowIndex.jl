const CHECKPOINT_FORMAT_VERSION = 1
const _CHECKPOINT_MAGIC = codeunits("TLIXCP1\n")

"""Stable, implementation-independent metadata for a resumable seed frontier."""
struct CheckpointMetadata
    format_version::Int
    seed_target::Int
    total_seeds::Int
    completed_seeds::Int
end

"""
    SearchCheckpoint

A deterministic prepared-seed frontier plus all prefix and completed-seed
results. Checkpoints advance only at whole-seed boundaries, so every persisted
state is independent and already propagated to a fixpoint.
"""
mutable struct SearchCheckpoint
    metadata::CheckpointMetadata
    problem::SearchProblem
    incremental::Bool
    pending_seeds::Vector{SearchSeed}
    collector::ResultCollector
    stats::SerialSearchStats
    elapsed_seconds::Float64
end

function _checkpoint_integer(value, description::AbstractString; minimum::Int=0)
    value isa Integer && !(value isa Bool) ||
        throw(ArgumentError("$description must be an integer"))
    normalized = _integer_count_as_int(value, description)
    normalized >= minimum ||
        throw(ArgumentError("$description must be at least $minimum"))
    return normalized
end

function create_search_checkpoint(
    problem::SearchProblem;
    seed_target::Integer=32,
    incremental::Bool=true,
)::SearchCheckpoint
    target = _checkpoint_integer(seed_target, "seed_target"; minimum=1)
    target > _MAX_EAGER_SIZEHINT && @warn(
        "large checkpoint seed frontier requested; generation can consume substantial CPU time and memory",
        seed_target=target,
    )
    generation = nothing
    elapsed = @elapsed generation = generate_search_seeds(
        problem,
        target;
        incremental=incremental,
    )
    seed_count = length(generation.seeds)
    metadata = CheckpointMetadata(
        CHECKPOINT_FORMAT_VERSION,
        target,
        seed_count,
        0,
    )
    return SearchCheckpoint(
        metadata,
        problem,
        incremental,
        generation.seeds,
        generation.collector,
        generation.stats,
        elapsed,
    )
end

function create_search_checkpoint(
    presentation::PresentationData,
    max_index::Integer;
    exact_index::Union{Nothing,Integer}=nothing,
    required_words=Word[],
    excluded_words=Word[],
    seed_target::Integer=32,
    incremental::Bool=true,
)::SearchCheckpoint
    problem = SearchProblem(
        presentation,
        max_index;
        exact_index=exact_index,
        required_words=required_words,
        excluded_words=excluded_words,
    )
    return create_search_checkpoint(
        problem;
        seed_target=seed_target,
        incremental=incremental,
    )
end

function advance_search_checkpoint!(
    checkpoint::SearchCheckpoint;
    max_seeds=nothing,
    backend=:trail,
)::SearchCheckpoint
    normalized_backend = _normalize_search_backend(backend)
    count = if max_seeds === nothing
        length(checkpoint.pending_seeds)
    else
        min(
            _checkpoint_integer(max_seeds, "max_seeds"),
            length(checkpoint.pending_seeds),
        )
    end
    count == 0 && return checkpoint

    selected = checkpoint.pending_seeds[1:count]
    kernel = SearchKernel(checkpoint.problem, checkpoint.incremental)
    worker = nothing
    elapsed = @elapsed worker = _run_seed_chunk(
        selected,
        checkpoint.problem,
        normalized_backend,
        kernel,
    )
    _merge_result_collector!(checkpoint.collector, worker.collector)
    _accumulate_serial_stats!(checkpoint.stats, worker.stats)
    deleteat!(checkpoint.pending_seeds, 1:count)
    checkpoint.elapsed_seconds += elapsed

    metadata = checkpoint.metadata
    checkpoint.metadata = CheckpointMetadata(
        metadata.format_version,
        metadata.seed_target,
        metadata.total_seeds,
        _checked_int_add(
            metadata.completed_seeds,
            count,
            "completed checkpoint seed count",
        ),
    )
    checkpoint.stats.duplicates_removed =
        checkpoint.stats.accepted_tables - length(checkpoint.collector.by_key)
    checkpoint.stats.termination_reason =
        isempty(checkpoint.pending_seeds) ? :completed : :checkpointed
    return checkpoint
end

function checkpoint_result(
    checkpoint::SearchCheckpoint;
    verify_results::Bool=true,
)::LowIndexSearchResult
    classes = result_classes(checkpoint.collector)
    verify_results && _verify_result_classes!(classes, checkpoint.problem)
    complete = isempty(checkpoint.pending_seeds)
    reason = complete ? :completed : :checkpointed
    stats = _freeze_low_index_stats(
        checkpoint.stats,
        length(classes),
        checkpoint.elapsed_seconds;
        seed_count=checkpoint.metadata.total_seeds,
        worker_tasks=1,
    )
    return LowIndexSearchResult(classes, stats, SearchStatus(complete, reason))
end

function resume_search(
    checkpoint::SearchCheckpoint;
    max_seeds=nothing,
    backend=:trail,
    verify_results::Bool=true,
)::LowIndexSearchResult
    advance_search_checkpoint!(
        checkpoint;
        max_seeds=max_seeds,
        backend=backend,
    )
    return checkpoint_result(checkpoint; verify_results=verify_results)
end

function _write_u8(io::IO, value::Integer)
    0 <= value <= typemax(UInt8) ||
        throw(ArgumentError("value does not fit in UInt8"))
    write(io, UInt8(value))
    return nothing
end

function _write_u64(io::IO, value::Integer)
    0 <= value <= typemax(UInt64) ||
        throw(ArgumentError("value does not fit in UInt64"))
    encoded = UInt64(value)
    for shift in 0:8:56
        write(io, UInt8((encoded >> shift) & 0xff))
    end
    return nothing
end

function _write_i64(io::IO, value::Integer)
    typemin(Int64) <= value <= typemax(Int64) ||
        throw(ArgumentError("value does not fit in Int64"))
    encoded = reinterpret(UInt64, Int64(value))
    for shift in 0:8:56
        write(io, UInt8((encoded >> shift) & 0xff))
    end
    return nothing
end

function _write_f64(io::IO, value::Float64)
    encoded = reinterpret(UInt64, value)
    for shift in 0:8:56
        write(io, UInt8((encoded >> shift) & 0xff))
    end
    return nothing
end

function _read_u8(io::IO)::UInt8
    eof(io) && throw(EOFError())
    return read(io, UInt8)
end

function _read_u64(io::IO)::UInt64
    result = UInt64(0)
    for shift in 0:8:56
        result |= UInt64(_read_u8(io)) << shift
    end
    return result
end

_read_i64(io::IO)::Int64 = reinterpret(Int64, _read_u64(io))
_read_f64(io::IO)::Float64 = reinterpret(Float64, _read_u64(io))

function _read_int(io::IO, description::AbstractString)::Int
    value = _read_u64(io)
    value <= UInt64(typemax(Int)) ||
        throw(ArgumentError("$description does not fit in Int"))
    return Int(value)
end

function _checkpoint_remaining_bytes(io::IO)::Union{Nothing,Int}
    if io isa IOBuffer || io isa IOStream
        try
            return bytesavailable(io)
        catch
            return nothing
        end
    end
    return nothing
end

function _require_checkpoint_payload(
    io::IO,
    requested_bytes::Int,
    description::AbstractString,
)
    requested_bytes >= 0 ||
        throw(ArgumentError("$description byte count must be nonnegative"))
    remaining = _checkpoint_remaining_bytes(io)
    if remaining !== nothing && requested_bytes > remaining
        throw(
            ArgumentError(
                "$description exceeds the remaining checkpoint payload",
            ),
        )
    end
    return nothing
end

function _require_checkpoint_items(
    io::IO,
    count::Int,
    minimum_bytes_per_item::Int,
    description::AbstractString,
)
    minimum_bytes = _checked_int_mul(
        count,
        minimum_bytes_per_item,
        "$description minimum payload",
    )
    return _require_checkpoint_payload(io, minimum_bytes, description)
end

function _write_string(io::IO, value::String)
    bytes = codeunits(value)
    _write_u64(io, length(bytes))
    write(io, bytes)
    return nothing
end

function _read_string(io::IO)::String
    length_bytes = _read_int(io, "string length")
    _require_checkpoint_payload(io, length_bytes, "checkpoint string")
    bytes = read(io, length_bytes)
    length(bytes) == length_bytes || throw(EOFError())
    isvalid(String, bytes) || throw(ArgumentError("checkpoint contains invalid UTF-8"))
    return String(bytes)
end

function _write_word(io::IO, word::Word)
    _write_u64(io, length(word))
    for letter in word
        _write_i64(io, letter)
    end
    return nothing
end

function _read_word(io::IO)::Word
    count = _read_int(io, "word length")
    _require_checkpoint_items(io, count, sizeof(Int64), "checkpoint word")
    word = Word()
    sizehint!(word, _bounded_sizehint(count))
    for _ in 1:count
        value = _read_i64(io)
        typemin(Int) <= value <= typemax(Int) ||
            throw(ArgumentError("checkpoint letter does not fit in Int"))
        push!(word, Int(value))
    end
    return word
end

function _write_words(io::IO, words::Vector{Word})
    _write_u64(io, length(words))
    for word in words
        _write_word(io, word)
    end
    return nothing
end

function _read_words(io::IO)::Vector{Word}
    count = _read_int(io, "word count")
    _require_checkpoint_items(
        io,
        count,
        sizeof(UInt64),
        "checkpoint word list",
    )
    words = Word[]
    sizehint!(words, _bounded_sizehint(count))
    for _ in 1:count
        push!(words, _read_word(io))
    end
    return words
end

function _write_problem(io::IO, problem::SearchProblem)
    presentation = problem.presentation
    _write_u64(io, presentation.ngens)
    _write_words(io, presentation.relators)
    _write_u64(io, length(presentation.gen_names))
    for name in presentation.gen_names
        _write_string(io, name)
    end
    _write_u64(io, problem.max_index)
    _write_u8(io, problem.exact_index === nothing ? 0 : 1)
    problem.exact_index === nothing || _write_u64(io, problem.exact_index)
    _write_words(io, problem.required_words)
    _write_words(io, problem.excluded_words)
    _write_u8(io, problem.impossible ? 1 : 0)
    return nothing
end

function _read_problem(io::IO)::SearchProblem
    ngens = _read_int(io, "generator count")
    relators = _read_words(io)
    name_count = _read_int(io, "generator-name count")
    name_count == ngens ||
        throw(ArgumentError("checkpoint generator-name count is inconsistent"))
    _require_checkpoint_items(
        io,
        name_count,
        sizeof(UInt64),
        "checkpoint generator-name list",
    )
    names = String[]
    sizehint!(names, _bounded_sizehint(name_count))
    for _ in 1:name_count
        push!(names, _read_string(io))
    end
    presentation = PresentationData(ngens, relators, names)
    max_index = _read_int(io, "maximum index")
    exact_flag = _read_u8(io)
    exact_flag <= 1 || throw(ArgumentError("invalid exact-index flag"))
    exact_index = exact_flag == 0 ? nothing : _read_int(io, "exact index")
    required = _read_words(io)
    excluded = _read_words(io)
    impossible_flag = _read_u8(io)
    impossible_flag <= 1 || throw(ArgumentError("invalid impossible flag"))
    impossible_flag == 1 && push!(excluded, Word())
    return SearchProblem(
        presentation,
        max_index;
        exact_index=exact_index,
        required_words=required,
        excluded_words=excluded,
    )
end

function _write_table(io::IO, table::AbstractMatrix{<:Integer})
    _write_u64(io, size(table, 1))
    _write_u64(io, size(table, 2))
    for row in axes(table, 1), column in axes(table, 2)
        _write_i64(io, table[row, column])
    end
    return nothing
end

function _read_table(
    io::IO;
    max_rows::Int=_MAX_SEARCH_INDEX,
    expected_columns::Union{Nothing,Int}=nothing,
)::Matrix{Coset}
    rows = _read_int(io, "table row count")
    columns = _read_int(io, "table column count")
    rows >= 1 || throw(ArgumentError("checkpoint table must have a row"))
    rows <= max_rows ||
        throw(ArgumentError("checkpoint table exceeds the allowed row count"))
    rows <= _MAX_SEARCH_INDEX || throw(
        ArgumentError("checkpoint table row count does not fit in Coset"),
    )
    iseven(columns) || throw(ArgumentError("checkpoint table columns must be paired"))
    expected_columns === nothing || columns == expected_columns || throw(
        ArgumentError("checkpoint table has the wrong column count"),
    )
    entry_count = _checked_int_mul(rows, columns, "checkpoint table entry count")
    _require_checkpoint_items(
        io,
        entry_count,
        sizeof(Int64),
        "checkpoint table",
    )
    table = Matrix{Coset}(undef, rows, columns)
    for row in 1:rows, column in 1:columns
        value = _read_i64(io)
        typemin(Coset) <= value <= typemax(Coset) ||
            throw(ArgumentError("checkpoint table entry does not fit in Coset"))
        table[row, column] = Coset(value)
    end
    return table
end

function _write_seed(io::IO, seed::SearchSeed)
    _write_u64(io, seed.depth)
    _write_u64(io, seed.state.nrows)
    _write_table(io, active_table_view(seed.state))
    return nothing
end

function _validate_checkpoint_seed!(
    seed::SearchSeed,
    problem::SearchProblem,
    incremental::Bool,
)
    state = seed.state
    size(state.table, 2) == 2 * problem.presentation.ngens ||
        throw(ArgumentError("checkpoint seed has the wrong generator rank"))
    state.nrows <= _effective_index_limit(problem) ||
        throw(ArgumentError("checkpoint seed exceeds the effective index limit"))
    rooted_standard_invariant(state) ||
        throw(ArgumentError("checkpoint seed is not rooted standard"))
    first_undefined(state) === nothing &&
        throw(ArgumentError("checkpoint seed must be incomplete"))
    for row in 1:state.nrows, column in axes(state.table, 2)
        target = Int(state.table[row, column])
        target == 0 && continue
        1 <= target <= state.nrows ||
            throw(ArgumentError("checkpoint seed target is outside active rows"))
        state.table[target, invcol(column)] == row ||
            throw(ArgumentError("checkpoint seed violates inverse consistency"))
    end
    probe = copy_state(state)
    snapshot = copy(probe.table)
    propagate!(probe, problem, PropagationStats()) ||
        throw(ArgumentError("checkpoint seed is contradictory"))
    probe.table == snapshot ||
        throw(ArgumentError("checkpoint seed is not at a propagation fixpoint"))
    incremental && partial_excluded_violation(probe, problem.excluded_words) &&
        throw(ArgumentError("checkpoint seed violates partial excluded semantics"))
    return seed
end

function _read_seed(
    io::IO,
    problem::SearchProblem,
    incremental::Bool,
)::SearchSeed
    depth = _read_int(io, "seed depth")
    nrows = _read_int(io, "seed active row count")
    active = _read_table(
        io;
        max_rows=problem.max_index,
        expected_columns=2 * problem.presentation.ngens,
    )
    size(active, 1) == nrows ||
        throw(ArgumentError("checkpoint seed row count is inconsistent"))
    size(active, 2) == 2 * problem.presentation.ngens ||
        throw(ArgumentError("checkpoint seed column count is inconsistent"))
    state = SearchState(problem.max_index, problem.presentation.ngens)
    nrows <= problem.max_index ||
        throw(ArgumentError("checkpoint seed exceeds table capacity"))
    state.nrows = nrows
    state.table[1:nrows, :] .= active
    return _validate_checkpoint_seed!(SearchSeed(state, depth), problem, incremental)
end

function _serial_stat_values(stats::SerialSearchStats)::NTuple{17,Int}
    return (
        stats.nodes_visited,
        stats.branch_attempts,
        stats.branch_conflicts,
        stats.contradictions,
        stats.complete_candidates,
        stats.invalid_candidates,
        stats.accepted_tables,
        stats.branch_assignments,
        stats.validation_relator_contradictions,
        stats.validation_required_contradictions,
        stats.excluded_rejections,
        stats.index_rejections,
        stats.canonicalizations,
        stats.duplicates_removed,
        stats.max_depth,
        stats.peak_nrows,
        stats.termination_reason === :completed ? 0 : 1,
    )
end

function _write_stats(io::IO, stats::SerialSearchStats)
    for value in _serial_stat_values(stats)
        _write_u64(io, value)
    end
    propagation = stats.propagation
    for value in (
        propagation.passes,
        propagation.equation_scans,
        propagation.forced_assignments,
        propagation.assignment_conflicts,
        propagation.contradictions,
        propagation.relator_contradictions,
        propagation.required_contradictions,
    )
        _write_u64(io, value)
    end
    return nothing
end

function _read_stats(io::IO)::SerialSearchStats
    values = ntuple(_ -> _read_int(io, "search statistic"), 17)
    propagation_values = ntuple(_ -> _read_int(io, "propagation statistic"), 7)
    values[17] <= 1 || throw(ArgumentError("invalid checkpoint status marker"))
    stats = SerialSearchStats()
    stats.nodes_visited = values[1]
    stats.branch_attempts = values[2]
    stats.branch_conflicts = values[3]
    stats.contradictions = values[4]
    stats.complete_candidates = values[5]
    stats.invalid_candidates = values[6]
    stats.accepted_tables = values[7]
    stats.branch_assignments = values[8]
    stats.validation_relator_contradictions = values[9]
    stats.validation_required_contradictions = values[10]
    stats.excluded_rejections = values[11]
    stats.index_rejections = values[12]
    stats.canonicalizations = values[13]
    stats.duplicates_removed = values[14]
    stats.max_depth = values[15]
    stats.peak_nrows = values[16]
    stats.termination_reason = values[17] == 0 ? :completed : :checkpointed
    stats.propagation = PropagationStats(propagation_values...)
    return stats
end

"""
    write_search_checkpoint(io, checkpoint)

Write the versioned `TLIXCP1` little-endian checkpoint format. The format uses
only fixed-width integers, UTF-8 strings, and row-major tables; it does not use
Julia's implementation-specific `Serialization` stdlib.
"""
function write_search_checkpoint(io::IO, checkpoint::SearchCheckpoint)
    write(io, _CHECKPOINT_MAGIC)
    _write_u64(io, checkpoint.metadata.format_version)
    _write_u64(io, checkpoint.metadata.seed_target)
    _write_u64(io, checkpoint.metadata.total_seeds)
    _write_u64(io, checkpoint.metadata.completed_seeds)
    _write_u8(io, checkpoint.incremental ? 1 : 0)
    _write_f64(io, checkpoint.elapsed_seconds)
    _write_problem(io, checkpoint.problem)

    classes = result_classes(checkpoint.collector)
    _write_u64(io, length(classes))
    for result in classes
        _write_table(io, result.table)
    end
    _write_stats(io, checkpoint.stats)
    _write_u64(io, length(checkpoint.pending_seeds))
    for seed in checkpoint.pending_seeds
        _write_seed(io, seed)
    end
    return io
end

function write_search_checkpoint(
    path::AbstractString,
    checkpoint::SearchCheckpoint,
)
    open(path, "w") do io
        write_search_checkpoint(io, checkpoint)
    end
    return path
end

function read_search_checkpoint(io::IO)::SearchCheckpoint
    magic = read(io, length(_CHECKPOINT_MAGIC))
    magic == collect(_CHECKPOINT_MAGIC) ||
        throw(ArgumentError("not a ThreadedLowIndex checkpoint"))
    version = _read_int(io, "checkpoint format version")
    version == CHECKPOINT_FORMAT_VERSION ||
        throw(ArgumentError("unsupported checkpoint format version $version"))
    seed_target = _read_int(io, "seed target")
    total_seeds = _read_int(io, "total seed count")
    completed_seeds = _read_int(io, "completed seed count")
    completed_seeds <= total_seeds ||
        throw(ArgumentError("completed seed count exceeds total seed count"))
    incremental_flag = _read_u8(io)
    incremental_flag <= 1 || throw(ArgumentError("invalid incremental flag"))
    incremental = incremental_flag == 1
    elapsed_seconds = _read_f64(io)
    isfinite(elapsed_seconds) && elapsed_seconds >= 0.0 ||
        throw(ArgumentError("invalid checkpoint elapsed time"))
    problem = _read_problem(io)

    collector = ResultCollector()
    class_count = _read_int(io, "checkpoint class count")
    _require_checkpoint_items(
        io,
        class_count,
        2 * sizeof(UInt64),
        "checkpoint class list",
    )
    for _ in 1:class_count
        table = _read_table(
            io;
            max_rows=problem.max_index,
            expected_columns=2 * problem.presentation.ngens,
        )
        report = validate_complete_table(table, problem; require_standard=true)
        report.valid ||
            throw(ArgumentError("checkpoint contains an invalid result table"))
        add_table_class!(collector, table) === :inserted ||
            throw(ArgumentError("checkpoint contains duplicate result classes"))
    end
    stats = _read_stats(io)
    pending_count = _read_int(io, "pending seed count")
    _checked_int_add(
        completed_seeds,
        pending_count,
        "checkpoint total seed count",
    ) == total_seeds ||
        throw(ArgumentError("checkpoint seed counts are inconsistent"))
    _require_checkpoint_items(
        io,
        pending_count,
        4 * sizeof(UInt64),
        "checkpoint pending-seed list",
    )
    pending = SearchSeed[]
    sizehint!(pending, _bounded_sizehint(pending_count))
    for _ in 1:pending_count
        push!(pending, _read_seed(io, problem, incremental))
    end
    eof(io) || throw(ArgumentError("checkpoint has trailing data"))

    stats.accepted_tables >= length(collector.by_key) ||
        throw(ArgumentError("checkpoint statistics undercount result classes"))
    stats.canonicalizations == stats.accepted_tables ||
        throw(ArgumentError("checkpoint canonicalization statistics are inconsistent"))
    stats.duplicates_removed == stats.accepted_tables - length(collector.by_key) ||
        throw(ArgumentError("checkpoint duplicate statistics are inconsistent"))
    metadata = CheckpointMetadata(
        version,
        seed_target,
        total_seeds,
        completed_seeds,
    )
    return SearchCheckpoint(
        metadata,
        problem,
        incremental,
        pending,
        collector,
        stats,
        elapsed_seconds,
    )
end

function read_search_checkpoint(path::AbstractString)::SearchCheckpoint
    return open(read_search_checkpoint, path, "r")
end
