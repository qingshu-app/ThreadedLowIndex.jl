using ThreadedLowIndex
include(joinpath(@__DIR__, "BenchmarkSupport.jl"))
using .BenchmarkSupport

degree = benchmark_integer_argument(1, 8, "degree")
sample_count = benchmark_integer_argument(2, 3, "sample count")
isodd(sample_count) || error("sample count must be odd")
task_count = benchmark_integer_argument(
    3,
    Threads.nthreads(:default),
    "task count",
)
task_count >= 2 || error("task count must be at least two")

function measured_search(presentation, degree, task_count)
    result = nothing
    seconds = @elapsed result = low_index_table_classes(
        presentation,
        degree;
        exact_index=degree,
        ntasks=task_count,
        verify_results=false,
    )
    return seconds, result
end

function run_parallel_benchmark(degree, sample_count, task_count)
    presentation = PresentationData(2, [], ["a", "b"])
    warmup_degree = min(degree, 6)
    measured_search(presentation, warmup_degree, 1)
    measured_search(presentation, warmup_degree, task_count)

    serial_seconds = Float64[]
    parallel_seconds = Float64[]
    serial_result = nothing
    parallel_result = nothing

    for sample in 1:sample_count
        if isodd(sample)
            seconds, serial_result = measured_search(presentation, degree, 1)
            push!(serial_seconds, seconds)
            seconds, parallel_result =
                measured_search(presentation, degree, task_count)
            push!(parallel_seconds, seconds)
        else
            seconds, parallel_result =
                measured_search(presentation, degree, task_count)
            push!(parallel_seconds, seconds)
            seconds, serial_result = measured_search(presentation, degree, 1)
            push!(serial_seconds, seconds)
        end

        benchmark_result_signature(serial_result) ==
        benchmark_result_signature(parallel_result) ||
            error("serial and parallel benchmark results differ")
    end
    return serial_seconds, parallel_seconds, serial_result
end

serial_seconds, parallel_seconds, serial_result = run_parallel_benchmark(
    degree,
    sample_count,
    task_count,
)
serial_median = benchmark_median(serial_seconds)
parallel_median = benchmark_median(parallel_seconds)
println("problem=F2 exact_index=$degree")
println("julia_threads=$(Threads.nthreads(:default)) ntasks=$task_count")
println(
    "nodes=$(serial_result.stats.nodes_visited) " *
    "classes=$(length(serial_result.classes))",
)
println("serial_seconds=$serial_seconds")
println("parallel_seconds=$parallel_seconds")
println("serial_median_seconds=$serial_median")
println("parallel_median_seconds=$parallel_median")
println("speedup=$(serial_median / parallel_median)")
