using ThreadedLowIndex
using Statistics

const P = PresentationData(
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
const TORSION = [[1], [5], [6]]

bound = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 8
batch_size = length(ARGS) >= 2 ? parse(Int, ARGS[2]) : 67
ntasks = length(ARGS) >= 3 ? parse(Int, ARGS[3]) : 10

result = low_index_table_classes(
    P,
    bound;
    excluded_words=TORSION,
    ntasks=ntasks,
    backend=:trail,
)
count = min(batch_size, length(result.classes))
classes = result.classes[1:count]

# Warm up all data-dependent paths before measuring steady-state batch use.
foreach(class -> purejulia_shortgens(P, class), classes)
GC.gc()
times = Float64[]
outputs = Vector{Vector{Word}}(undef, count)
for index in eachindex(classes)
    started = time_ns()
    outputs[index] = purejulia_shortgens(P, classes[index])
    push!(times, (time_ns() - started) / 1.0e9)
end

println("threads=", Threads.nthreads())
println("classes=", length(result.classes))
println("batch_size=", count)
println("total_seconds=", sum(times))
println("median_seconds=", median(times))
println("maximum_seconds=", maximum(times))
println("generator_counts=", length.(outputs))
println("aggregate_word_length=", sum(sum(length, words) for words in outputs))
println(
    "all_words_fix_base=",
    all(
        trace_complete_word(classes[index].table, 1, word) == 1
        for index in eachindex(classes) for word in outputs[index]
    ),
)
