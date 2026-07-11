using ThreadedLowIndex
using SHA

if !isdefined(Main, :FinitePresentationCase)
    include(
        normpath(
            joinpath(
                @__DIR__,
                "..",
                "test",
                "large_validation",
                "FinitePresentationCorpus.jl",
            ),
        ),
    )
end

const OPTIMIZATION_WORKLOADS = (
    :f2_exact8_trail,
    :f2_exact8_threaded,
    :commutator_square_high,
    :six_generator_excluded8,
    :purejulia_shortgens_200,
)

const _OPT_F2 = PresentationData(2, Word[], ["a", "b"])
const _OPT_COMMUTATOR_SQUARE = PresentationData(
    2,
    [[1, 2, -1, -2, 1, 2, -1, -2]],
    ["a", "b"],
)
const _OPT_SIX_GENERATOR = PresentationData(
    6,
    [
        [1, 1],
        [6, 6],
        [5, 5],
        [-2, -6, -1],
        [-3, -5, 2],
        [-4, -4, 3],
    ],
    ["a", "b", "c", "d", "e", "f"],
)
const _OPT_SIX_EXCLUDED = [[1], [5], [6]]

const _OPT_SHORTGENS_CASES = Ref{Any}(nothing)
const _OPT_SHORTGENS_CLASSES = Ref{Any}(nothing)

optimization_package_path() = pathof(ThreadedLowIndex)

function _optimization_write_integer(io::IO, value::Integer)
    write(io, htol(Int64(value)))
    return nothing
end

function _optimization_search_payload(result)::Vector{UInt8}
    io = IOBuffer()
    _optimization_write_integer(io, length(result.classes))
    for class in result.classes
        key = class.canonical_key
        _optimization_write_integer(io, key.nrows)
        _optimization_write_integer(io, key.ncols)
        _optimization_write_integer(io, length(key.data))
        for entry in key.data
            _optimization_write_integer(io, entry)
        end
        serialized = serialize_table_row_major(class.table)
        _optimization_write_integer(io, length(serialized))
        for entry in serialized
            _optimization_write_integer(io, entry)
        end
    end
    return take!(io)
end

function _optimization_word_payload(outputs)::Vector{UInt8}
    io = IOBuffer()
    _optimization_write_integer(io, length(outputs))
    for words in outputs
        _optimization_write_integer(io, length(words))
        for word in words
            _optimization_write_integer(io, length(word))
            for letter in word
                _optimization_write_integer(io, letter)
            end
        end
    end
    return take!(io)
end

_optimization_search_signature(result) =
    bytes2hex(sha256(_optimization_search_payload(result)))

_optimization_word_signature(outputs) =
    bytes2hex(sha256(_optimization_word_payload(outputs)))

function _optimization_stats_signature(stats)
    names = Tuple(
        name for name in fieldnames(typeof(stats))
        if name !== :elapsed_seconds
    )
    return NamedTuple{names}(Tuple(getfield(stats, name) for name in names))
end

function _optimization_search(workload::Symbol)
    if workload === :f2_exact8_trail
        return low_index_table_classes(
            _OPT_F2,
            8;
            exact_index=8,
            ntasks=1,
            backend=:trail,
            incremental=true,
            verify_results=false,
        )
    elseif workload === :f2_exact8_threaded
        Threads.nthreads(:default) >= 4 || error(
            "f2_exact8_threaded requires at least four Julia threads",
        )
        return low_index_table_classes(
            _OPT_F2,
            8;
            exact_index=8,
            ntasks=4,
            backend=:trail,
            incremental=true,
            verify_results=false,
        )
    elseif workload === :commutator_square_high
        return low_index_table_classes(
            _OPT_COMMUTATOR_SQUARE,
            10;
            ntasks=1,
            backend=:trail,
            incremental=true,
            verify_results=false,
        )
    elseif workload === :six_generator_excluded8
        return low_index_table_classes(
            _OPT_SIX_GENERATOR,
            8;
            excluded_words=_OPT_SIX_EXCLUDED,
            ntasks=1,
            backend=:trail,
            incremental=true,
            verify_results=false,
        )
    end
    throw(ArgumentError("$workload is not a search workload"))
end

function _ensure_optimization_shortgens_classes!()
    _OPT_SHORTGENS_CLASSES[] === nothing || return _OPT_SHORTGENS_CLASSES[]
    cases = finite_presentation_corpus()
    entries = Tuple{PresentationData,LowIndexTableClass}[]
    for case in cases
        result = low_index_table_classes(
            case.presentation,
            case.max_index;
            ntasks=min(4, Threads.nthreads(:default)),
            backend=:trail,
            incremental=true,
            verify_results=false,
        )
        result.status.complete || error("incomplete corpus case $(case.id)")
        for class in result.classes
            push!(entries, (case.presentation, class))
        end
    end
    length(entries) == 139_917 || error(
        "the fixed shortgens corpus produced $(length(entries)) classes",
    )
    _OPT_SHORTGENS_CASES[] = cases
    _OPT_SHORTGENS_CLASSES[] = entries
    return entries
end

function _optimization_shortgens_200()
    entries = _ensure_optimization_shortgens_classes!()
    outputs = Vector{Vector{Word}}(undef, length(entries))
    for index in eachindex(entries)
        presentation, class = entries[index]
        outputs[index] = purejulia_shortgens(presentation, class)
    end
    return outputs
end

function optimization_warmup(workload::Symbol)
    workload in OPTIMIZATION_WORKLOADS || throw(
        ArgumentError("unknown optimization workload $workload"),
    )
    if workload === :purejulia_shortgens_200
        _optimization_shortgens_200()
    else
        _optimization_search(workload)
    end
    return nothing
end

function optimization_measure(workload::Symbol)
    GC.gc()
    if workload === :purejulia_shortgens_200
        measurement = @timed _optimization_shortgens_200()
        outputs = measurement.value
        return (
            workload=workload,
            seconds=measurement.time,
            bytes=measurement.bytes,
            classes=length(outputs),
            signature=_optimization_word_signature(outputs),
            stats=nothing,
        )
    end

    measurement = @timed _optimization_search(workload)
    result = measurement.value
    return (
        workload=workload,
        seconds=measurement.time,
        bytes=measurement.bytes,
        classes=length(result.classes),
        signature=_optimization_search_signature(result),
        stats=_optimization_stats_signature(result.stats),
    )
end

function optimization_exact_payload(workload::Symbol)::Vector{UInt8}
    if workload === :purejulia_shortgens_200
        return _optimization_word_payload(_optimization_shortgens_200())
    end
    return _optimization_search_payload(_optimization_search(workload))
end
