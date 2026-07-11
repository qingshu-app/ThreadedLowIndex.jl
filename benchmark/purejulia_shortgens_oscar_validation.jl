using ThreadedLowIndex
using Oscar
using Statistics

free = free_group(:a, :b, :c, :d, :e, :f)
a, b, c, d, e, f = gens(free)
group, _ = quo(
    free,
    [
        a^2,
        f^2,
        e^2,
        b^-1 * f^-1 * a^-1,
        c^-1 * e^-1 * b,
        d^-1 * d^-1 * c,
    ],
)
ga, _, _, _, ge, gf = gens(group)
presentation = presentation_data(group)
result = threaded_low_index_subgroup_classes(
    group,
    8;
    excluded=[ga, ge, gf],
    ntasks=10,
    backend=:trail,
)
classes = result.classes[1:min(67, length(result.classes))]

foreach(class -> purejulia_shortgens(presentation, class), classes)
GC.gc()
shortening_times = Float64[]
validation_times = Float64[]
all_equal = Ref(true)
for class in classes
    started = time_ns()
    words = purejulia_shortgens(presentation, class)
    push!(shortening_times, (time_ns() - started) / 1.0e9)

    started = time_ns()
    expected, _ = to_oscar_subgroup(group, class)
    elements = word_to_oscar_element.(Ref(group), words)
    reconstructed, _ = sub(group, elements; check=false)
    all_equal[] &= reconstructed == expected
    push!(validation_times, (time_ns() - started) / 1.0e9)
end

println("threads=", Threads.nthreads())
println("search_classes=", length(result.classes))
println("validated_classes=", length(classes))
println("shortening_total_seconds=", sum(shortening_times))
println("shortening_median_seconds=", median(shortening_times))
println("shortening_maximum_seconds=", maximum(shortening_times))
println("oscar_validation_total_seconds=", sum(validation_times))
println("all_equal=", all_equal[])
all_equal[] || error("a pure Julia generating set reconstructed the wrong subgroup")
