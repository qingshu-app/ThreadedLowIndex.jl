using Statistics
using ThreadedLowIndex

include(joinpath(@__DIR__, "OptimizationWorker.jl"))

const FROZEN_WORD_FORMATTING_SECONDS = 0.561
const FROZEN_WORD_FORMATTING_BYTES = 553_800_912
const EXPECTED_WORD_FORMATTING_CLASSES = 139_917
const EXPECTED_WORD_FORMATTING_WORDS = 1_250_037
const EXPECTED_NO_REPEAT_WORDS = 655_873

struct _ConstantGeneratorNames <: AbstractVector{String}
    count::Int
end

Base.size(names::_ConstantGeneratorNames) = (names.count,)
Base.length(names::_ConstantGeneratorNames) = names.count
Base.IndexStyle(::Type{_ConstantGeneratorNames}) = IndexLinear()
function Base.getindex(names::_ConstantGeneratorNames, index::Int)
    checkbounds(names, index)
    return "x"
end

function _legacy_word_to_string(
    word::AbstractVector{<:Integer},
    names::AbstractVector{<:AbstractString},
)::String
    validate_word(word, length(names))
    isempty(word) && return "1"

    factors = String[]
    sizehint!(factors, length(word))
    for raw_letter in word
        letter = ThreadedLowIndex._letter_as_int(raw_letter)
        name = String(names[abs(letter)])
        push!(factors, letter > 0 ? name : name * "^-1")
    end
    return join(factors, "*")
end

@inline _format_word(::Val{:legacy}, word, names) =
    _legacy_word_to_string(word, names)
@inline _format_word(::Val{:expanded}, word, names) =
    word_to_string(word, names; compact=false)
@inline _format_word(::Val{:compact}, word, names) =
    word_to_string(word, names)

@inline function _consume_formatting_text(
    checksum::UInt64,
    text::String,
)::Tuple{UInt64,Int}
    bytes = ncodeunits(text)
    first_byte = UInt64(codeunit(text, 1))
    last_byte = UInt64(codeunit(text, bytes))
    checksum = checksum * UInt64(0x9e3779b185ebca87)
    checksum ⊻= UInt64(bytes) + (first_byte << 8) + (last_byte << 16)
    return checksum, bytes
end

function _format_corpus(entries, outputs, mode::Val)
    checksum = UInt64(0)
    total_bytes = 0
    word_count = 0
    for index in eachindex(outputs)
        names = entries[index][1].gen_names
        for word in outputs[index]
            text = _format_word(mode, word, names)
            checksum, bytes = _consume_formatting_text(checksum, text)
            total_bytes += bytes
            word_count += 1
        end
    end
    return word_count, total_bytes, checksum
end

function _no_repeat_selectors(outputs)
    selectors = Tuple{Int,Int}[]
    sizehint!(selectors, EXPECTED_NO_REPEAT_WORDS)
    for index in eachindex(outputs)
        for word_index in eachindex(outputs[index])
            word = outputs[index][word_index]
            length(word) <= ThreadedLowIndex._COMPACT_EXACT_WORD_LIMIT ||
                continue
            classification = ThreadedLowIndex._short_compact_classification(
                word,
                firstindex(word),
                length(word),
            )
            classification == UInt8(0) && push!(selectors, (index, word_index))
        end
    end
    return selectors
end

function _format_subset(entries, outputs, selectors, mode::Val)
    checksum = UInt64(0)
    total_bytes = 0
    for (index, word_index) in selectors
        names = entries[index][1].gen_names
        text = _format_word(mode, outputs[index][word_index], names)
        checksum, bytes = _consume_formatting_text(checksum, text)
        total_bytes += bytes
    end
    return length(selectors), total_bytes, checksum
end

function _measure(callable)
    GC.gc()
    measurement = @timed callable()
    return (
        seconds=measurement.time,
        bytes=measurement.bytes,
        result=measurement.value,
    )
end

function _record!(rows, section, case_name, mode, sample, size, measurement)
    count, output_bytes, checksum = measurement.result
    push!(
        rows,
        (
            section=String(section),
            case_name=String(case_name),
            mode=String(mode),
            sample=sample,
            size=size,
            seconds=measurement.seconds,
            bytes=measurement.bytes,
            count=count,
            output_bytes=output_bytes,
            checksum=string(checksum, base=16, pad=16),
        ),
    )
    return nothing
end

function _median_row(rows, section, mode)
    selected = filter(
        row -> row.section == section && row.mode == mode,
        rows,
    )
    return (
        seconds=median(getfield.(selected, :seconds)),
        bytes=median(getfield.(selected, :bytes)),
    )
end

function _adversarial_input(family::Symbol, size::Int)
    if family === :same_letter
        return fill(1, size), ["a"]
    elseif family === :period_2
        return [isodd(index) ? 1 : 2 for index in 1:size], ["a", "b"]
    elseif family === :period_16
        return [mod1(index, 16) for index in 1:size], ["x$i" for i in 1:16]
    elseif family === :period_17
        return [mod1(index, 17) for index in 1:size], ["x$i" for i in 1:17]
    elseif family === :near_repeat
        block = vcat(collect(1:16), collect(1:15), [17])
        return [block[mod1(index, length(block))] for index in 1:size],
               ["x$i" for i in 1:17]
    elseif family === :no_repeat
        return collect(1:size), _ConstantGeneratorNames(size)
    end
    error("unknown adversarial family $family")
end

function _measure_adversarial_case(word, names, repetitions::Int)
    batch = _measure() do
        checksum = UInt64(0)
        output_bytes = 0
        for _ in 1:repetitions
            text = word_to_string(word, names)
            checksum, output_bytes =
                _consume_formatting_text(checksum, text)
        end
        return repetitions, output_bytes, checksum
    end
    return (
        seconds=batch.seconds / repetitions,
        bytes=round(Int, batch.bytes / repetitions),
        result=(1, batch.result[2], batch.result[3]),
    )
end

function _measure_adversarial!(rows)
    families = (
        :same_letter,
        :period_2,
        :period_16,
        :period_17,
        :near_repeat,
        :no_repeat,
    )
    sizes = (1_000, 10_000, 100_000, 1_000_000)
    medians = Dict{Tuple{Symbol,Int},NamedTuple}()
    growths = Dict{Tuple{Symbol,Int},NamedTuple}()

    for family in families
        inputs = Dict(size => _adversarial_input(family, size) for size in sizes)
        measurements = Dict(size => NamedTuple[] for size in sizes)
        repetitions = Dict{Int,Int}()
        for size in sizes
            word, names = inputs[size]
            compact = word_to_string(word, names)
            expanded = word_to_string(word, names; compact=false)
            ncodeunits(compact) <= ncodeunits(expanded) || error(
                "$family size $size produced a longer compact string",
            )

            pilot_times = [@elapsed(word_to_string(word, names)) for _ in 1:3]
            pilot = max(median(pilot_times), 1.0e-7)
            repetitions[size] = max(
                cld(2_000_000, size),
                ceil(Int, 0.2 / pilot),
            )
        end

        # Every timed batch processes at least two million letters, and odd
        # samples run small-to-large while even samples run large-to-small.
        # This keeps scheduler and CPU-frequency drift from correlating with
        # input size without changing the 12x acceptance threshold.
        for sample in 1:5
            ordered_sizes = isodd(sample) ? sizes : reverse(sizes)
            for size in ordered_sizes
                word, names = inputs[size]
                measurement =
                    _measure_adversarial_case(word, names, repetitions[size])
                push!(measurements[size], measurement)
                _record!(
                    rows,
                    "adversarial",
                    String(family),
                    "compact",
                    sample,
                    size,
                    measurement,
                )
            end
        end

        for size in sizes
            medians[(family, size)] = (
                seconds=median(getfield.(measurements[size], :seconds)),
                bytes=median(getfield.(measurements[size], :bytes)),
            )
        end
        for index in 2:length(sizes)
            previous = measurements[sizes[index - 1]]
            current = measurements[sizes[index]]
            growths[(family, index)] = (
                seconds=median(
                    [
                        current[sample].seconds / previous[sample].seconds
                        for sample in eachindex(current)
                    ],
                ),
                bytes=median(
                    [
                        current[sample].bytes / previous[sample].bytes
                        for sample in eachindex(current)
                    ],
                ),
            )
        end
    end

    violations = String[]
    for family in families
        for index in 2:length(sizes)
            growth = growths[(family, index)]
            growth.seconds <= 12 || push!(
                violations,
                "$family paired-median time grew by more than 12x from " *
                "$(sizes[index - 1]) to $(sizes[index]): " *
                "$(growth.seconds)x",
            )
            growth.bytes <= 12 || push!(
                violations,
                "$family paired-median allocation grew by more than 12x from " *
                "$(sizes[index - 1]) to $(sizes[index]): " *
                "$(growth.bytes)x",
            )
        end
    end
    return violations
end

function _write_rows(path, rows)
    mkpath(dirname(path))
    open(path, "w") do io
        println(
            io,
            "section\tcase\tmode\tsample\tsize\tseconds\tbytes\t" *
            "count\toutput_bytes\tchecksum",
        )
        for row in rows
            println(
                io,
                join(
                    (
                        row.section,
                        row.case_name,
                        row.mode,
                        row.sample,
                        row.size,
                        row.seconds,
                        row.bytes,
                        row.count,
                        row.output_bytes,
                        row.checksum,
                    ),
                    '\t',
                ),
            )
        end
    end
    return nothing
end

function run_word_formatting_benchmark(output_path::AbstractString)
    entries = _ensure_optimization_shortgens_classes!()
    outputs = _optimization_shortgens_200()
    length(entries) == EXPECTED_WORD_FORMATTING_CLASSES || error(
        "unexpected corpus class count $(length(entries))",
    )
    word_count = sum(length, outputs)
    word_count == EXPECTED_WORD_FORMATTING_WORDS || error(
        "unexpected corpus word count $word_count",
    )

    selectors = _no_repeat_selectors(outputs)
    length(selectors) == EXPECTED_NO_REPEAT_WORDS || error(
        "unexpected no-repeat subset size $(length(selectors))",
    )

    _format_corpus(entries, outputs, Val(:legacy))
    _format_corpus(entries, outputs, Val(:expanded))
    _format_corpus(entries, outputs, Val(:compact))
    _format_subset(entries, outputs, selectors, Val(:legacy))
    _format_subset(entries, outputs, selectors, Val(:compact))

    for index in eachindex(outputs)
        names = entries[index][1].gen_names
        for word in outputs[index]
            _legacy_word_to_string(word, names) ==
                word_to_string(word, names; compact=false) ||
                error("compact=false output differs from 0.1.0")
        end
    end

    rows = NamedTuple[]
    orders = (
        (:legacy, :compact, :expanded),
        (:compact, :expanded, :legacy),
        (:expanded, :legacy, :compact),
    )
    for sample in 1:7
        for mode in orders[mod1(sample, length(orders))]
            measurement = _measure() do
                _format_corpus(entries, outputs, Val(mode))
            end
            _record!(
                rows,
                "full_corpus",
                "finite_200",
                String(mode),
                sample,
                word_count,
                measurement,
            )
        end
    end

    for sample in 1:7
        modes = isodd(sample) ? (:legacy, :compact) : (:compact, :legacy)
        for mode in modes
            measurement = _measure() do
                _format_subset(entries, outputs, selectors, Val(mode))
            end
            _record!(
                rows,
                "no_repeat",
                "finite_200_no_repeat",
                String(mode),
                sample,
                length(selectors),
                measurement,
            )
        end
    end

    adversarial_violations = _measure_adversarial!(rows)
    _write_rows(output_path, rows)
    isempty(adversarial_violations) || error(
        join(adversarial_violations, "\n"),
    )

    legacy = _median_row(rows, "full_corpus", "legacy")
    expanded = _median_row(rows, "full_corpus", "expanded")
    compact = _median_row(rows, "full_corpus", "compact")
    no_repeat_legacy = _median_row(rows, "no_repeat", "legacy")
    no_repeat_compact = _median_row(rows, "no_repeat", "compact")

    compact.seconds <= 2 * FROZEN_WORD_FORMATTING_SECONDS || error(
        "compact formatting exceeded 2x the frozen baseline",
    )
    compact.seconds - FROZEN_WORD_FORMATTING_SECONDS <= 0.75 || error(
        "compact formatting added more than 0.75 seconds",
    )
    compact.bytes <= 1.5 * FROZEN_WORD_FORMATTING_BYTES || error(
        "compact formatting exceeded 1.5x frozen allocations",
    )
    compact.seconds <= 2 * legacy.seconds || error(
        "compact formatting exceeded 2x the alternating local baseline",
    )
    expanded.seconds <= 1.05 * legacy.seconds || error(
        "compact=false exceeded the 1.05x time gate",
    )
    expanded.bytes <= legacy.bytes || error(
        "compact=false allocated more than the legacy implementation",
    )
    no_repeat_compact.seconds <= 1.25 * no_repeat_legacy.seconds || error(
        "no-repeat compact formatting exceeded the 1.25x gate",
    )

    println("full legacy median seconds=", legacy.seconds)
    println("full expanded median seconds=", expanded.seconds)
    println("full compact median seconds=", compact.seconds)
    println("full compact median bytes=", compact.bytes)
    println("no-repeat legacy median seconds=", no_repeat_legacy.seconds)
    println("no-repeat compact median seconds=", no_repeat_compact.seconds)
    println("output=", abspath(output_path))
    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    output_path = isempty(ARGS) ?
        joinpath(@__DIR__, "word_formatting_results.tsv") : ARGS[1]
    run_word_formatting_benchmark(output_path)
end
