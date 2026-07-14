using Test
using ThreadedLowIndex

function _gap_public_word_strings(; gap_executable::AbstractString="gap")
    executable = Sys.which(gap_executable)
    executable === nothing &&
        throw(ArgumentError("GAP executable '$gap_executable' was not found"))
    script = joinpath(@__DIR__, "word_formatting_public.g")
    output = read(Cmd([executable, "-q", script]), String)
    lines = split(replace(output, "\r\n" => "\n", '\r' => '\n'), '\n')
    marker = findfirst(==("TLI_GAP_WORD_FORMAT_V1"), strip.(lines))
    marker === nothing && error("GAP word-format protocol marker was not found")

    records = String[]
    for line in @view lines[(marker + 1):end]
        record = strip(line)
        isempty(record) && continue
        record == "DONE" && return records
        push!(records, record)
    end
    error("GAP word-format protocol omitted DONE")
end

@testset "GAP public word-printing oracle" begin
    words = [
        [1, 1],
        [-1, -1],
        [1, 2, 1, 2],
        [1, 2, 1, 2, 1, 2],
        [1, 2, 1, 2, 1],
        [1, 2, 3, 1, 2, 3],
        [1, 1, 2, 1, 1, 2],
        [1, 2, 3, 2, 3],
        [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3],
    ]
    julia_strings = word_to_string.(words, Ref(["a", "b", "c"]))
    gap_strings = _gap_public_word_strings()
    @test length(gap_strings) == length(words)
    @test julia_strings == gap_strings
end
