using ThreadedLowIndex
include(joinpath(@__DIR__, "BenchmarkSupport.jl"))
using .BenchmarkSupport

function stage16_measured_search(presentation, bound, incremental)
    measurement = @timed low_index_table_classes(
        presentation,
        bound;
        excluded_words=[[1]],
        ntasks=1,
        backend=:trail,
        incremental=incremental,
        verify_results=false,
    )
    return measurement.time, measurement.bytes, measurement.value
end

bound = benchmark_integer_argument(1, 5, "index bound")
sample_count = benchmark_integer_argument(2, 3, "sample count")
isodd(sample_count) || error("sample count must be odd")
presentation = PresentationData(2, [], ["a", "b"])

warmup_bound = min(bound, 4)
stage16_measured_search(presentation, warmup_bound, false)
stage16_measured_search(presentation, warmup_bound, true)

function run_stage16_benchmark(presentation, bound, sample_count)
    reference_seconds = Float64[]
    optimized_seconds = Float64[]
    reference_bytes = Int[]
    optimized_bytes = Int[]
    reference_result = nothing
    optimized_result = nothing

    for sample in 1:sample_count
        order = isodd(sample) ? (false, true) : (true, false)
        for incremental in order
            GC.gc()
            seconds, bytes, result =
                stage16_measured_search(presentation, bound, incremental)
            if incremental
                push!(optimized_seconds, seconds)
                push!(optimized_bytes, bytes)
                optimized_result = result
            else
                push!(reference_seconds, seconds)
                push!(reference_bytes, bytes)
                reference_result = result
            end
        end
        benchmark_result_signature(reference_result) ==
        benchmark_result_signature(optimized_result) ||
            error("reference and incremental benchmark results differ")
    end
    return (
        reference_seconds,
        optimized_seconds,
        reference_bytes,
        optimized_bytes,
        reference_result,
        optimized_result,
    )
end

reference_seconds,
optimized_seconds,
reference_bytes,
optimized_bytes,
reference_result,
optimized_result = run_stage16_benchmark(presentation, bound, sample_count)

reference_time = benchmark_median(reference_seconds)
optimized_time = benchmark_median(optimized_seconds)
reference_allocation = benchmark_median(reference_bytes)
optimized_allocation = benchmark_median(optimized_bytes)

println("presentation=F2")
println("max_index=$bound exact_index=nothing required=[] excluded=[[1]]")
println("backend=trail ntasks=1 julia_threads=$(Threads.nthreads(:default))")
println("reference_nodes=$(reference_result.stats.nodes_visited) optimized_nodes=$(optimized_result.stats.nodes_visited)")
println("reference_branches=$(reference_result.stats.branch_attempts) optimized_branches=$(optimized_result.stats.branch_attempts)")
println("classes=$(length(optimized_result.classes))")
println("reference_seconds=$reference_seconds")
println("optimized_seconds=$optimized_seconds")
println("reference_median_seconds=$reference_time")
println("optimized_median_seconds=$optimized_time")
println("time_speedup=$(reference_time / optimized_time)")
println("reference_allocated_bytes=$reference_bytes")
println("optimized_allocated_bytes=$optimized_bytes")
println("reference_median_bytes=$reference_allocation")
println("optimized_median_bytes=$optimized_allocation")
println("allocation_reduction_fraction=$(1.0 - optimized_allocation / reference_allocation)")
