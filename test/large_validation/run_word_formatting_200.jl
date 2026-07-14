using SHA
using ThreadedLowIndex

include(joinpath(@__DIR__, "..", "support", "CompactWordParser.jl"))
include(joinpath(@__DIR__, "..", "..", "benchmark", "OptimizationWorker.jl"))

using .CompactWordParser: expand_compact_expression

const EXPECTED_FORMATTING_CLASSES = 139_917
const EXPECTED_FORMATTING_WORDS = 1_250_037
const EXPECTED_RAW_SHORTGENS_SIGNATURE =
    "588515d95ea5b4f4c354f8014b36a925bd7fbb63f93da7d3705fa20a6b6d75ca"

@inline function _formatting_fnv1a(text::String)::UInt64
    value = UInt64(0xcbf29ce484222325)
    for byte in codeunits(text)
        value = (value ⊻ UInt64(byte)) * UInt64(0x00000100000001b3)
    end
    return value
end

function _formatting_offsets(outputs)
    offsets = Vector{Int}(undef, length(outputs) + 1)
    offsets[1] = 0
    for index in eachindex(outputs)
        offsets[index + 1] = offsets[index] + length(outputs[index])
    end
    return offsets
end

function _formatting_checksum(hashes::Vector{UInt64})::String
    io = IOBuffer(; sizehint=8 * length(hashes))
    for value in hashes
        write(io, htol(value))
    end
    return bytes2hex(sha256(take!(io)))
end

function _serial_formatting_validation(entries, outputs, offsets)
    hashes = Vector{UInt64}(undef, offsets[end])
    roundtrip_failures = 0
    size_failures = 0
    expanded_compatibility_failures = 0

    for index in eachindex(outputs)
        names = entries[index][1].gen_names
        for word_index in eachindex(outputs[index])
            word = outputs[index][word_index]
            compact = word_to_string(word, names)
            expanded = word_to_string(word, names; compact=false)
            expand_compact_expression(compact, names) == word ||
                (roundtrip_failures += 1)
            ncodeunits(compact) <= ncodeunits(expanded) ||
                (size_failures += 1)

            expected_expanded = isempty(word) ? "1" : join(
                (
                    letter > 0 ? String(names[letter]) :
                    String(names[-letter]) * "^-1"
                    for letter in word
                ),
                "*",
            )
            expanded == expected_expanded ||
                (expanded_compatibility_failures += 1)
            hashes[offsets[index] + word_index] = _formatting_fnv1a(compact)
        end
    end
    return (
        hashes=hashes,
        roundtrip_failures=roundtrip_failures,
        size_failures=size_failures,
        expanded_compatibility_failures=expanded_compatibility_failures,
    )
end

function _threaded_formatting_hashes(entries, outputs, offsets)
    hashes = Vector{UInt64}(undef, offsets[end])
    Threads.@threads :static for index in eachindex(outputs)
        names = entries[index][1].gen_names
        for word_index in eachindex(outputs[index])
            compact = word_to_string(outputs[index][word_index], names)
            hashes[offsets[index] + word_index] = _formatting_fnv1a(compact)
        end
    end
    return hashes
end

function run_word_formatting_200(output_path::AbstractString)
    entries = _ensure_optimization_shortgens_classes!()
    outputs = _optimization_shortgens_200()
    offsets = _formatting_offsets(outputs)
    raw_signature = _optimization_word_signature(outputs)

    length(entries) == EXPECTED_FORMATTING_CLASSES || error(
        "expected $EXPECTED_FORMATTING_CLASSES classes, got $(length(entries))",
    )
    offsets[end] == EXPECTED_FORMATTING_WORDS || error(
        "expected $EXPECTED_FORMATTING_WORDS words, got $(offsets[end])",
    )
    raw_signature == EXPECTED_RAW_SHORTGENS_SIGNATURE || error(
        "raw shortgens signature changed: $raw_signature",
    )

    serial = _serial_formatting_validation(entries, outputs, offsets)
    threaded_hashes = _threaded_formatting_hashes(entries, outputs, offsets)
    threaded_mismatches = count(
        index -> serial.hashes[index] != threaded_hashes[index],
        eachindex(serial.hashes),
    )
    checksum = _formatting_checksum(serial.hashes)

    mkpath(dirname(output_path))
    open(output_path, "w") do io
        println(
            io,
            "threads\tclasses\twords\traw_signature\tformat_checksum\t" *
            "roundtrip_failures\tsize_failures\t" *
            "expanded_compatibility_failures\tthreaded_mismatches",
        )
        println(
            io,
            join(
                (
                    Threads.nthreads(:default),
                    length(entries),
                    offsets[end],
                    raw_signature,
                    checksum,
                    serial.roundtrip_failures,
                    serial.size_failures,
                    serial.expanded_compatibility_failures,
                    threaded_mismatches,
                ),
                '\t',
            ),
        )
    end

    serial.roundtrip_failures == 0 || error(
        "$(serial.roundtrip_failures) compact strings failed exact expansion",
    )
    serial.size_failures == 0 || error(
        "$(serial.size_failures) compact strings were longer than expanded output",
    )
    serial.expanded_compatibility_failures == 0 || error(
        "compact=false changed $(serial.expanded_compatibility_failures) outputs",
    )
    threaded_mismatches == 0 || error(
        "$threaded_mismatches threaded formatting hashes differed",
    )

    println("classes=", length(entries))
    println("words=", offsets[end])
    println("raw_signature=", raw_signature)
    println("format_checksum=", checksum)
    println("threads=", Threads.nthreads(:default))
    println("output=", abspath(output_path))
    return nothing
end

output_path = isempty(ARGS) ? joinpath(
    @__DIR__,
    "word_formatting_200_threads$(Threads.nthreads(:default)).tsv",
) : ARGS[1]

run_word_formatting_200(output_path)
