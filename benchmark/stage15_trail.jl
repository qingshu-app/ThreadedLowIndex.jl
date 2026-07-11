using ThreadedLowIndex
include(joinpath(@__DIR__, "BenchmarkSupport.jl"))
using .BenchmarkSupport

function stage15_allocated_search(presentation, degree, backend)
    result = nothing
    bytes = @allocated result = low_index_table_classes(
        presentation,
        degree;
        exact_index=degree,
        ntasks=1,
        backend=backend,
        verify_results=false,
    )
    return bytes, result
end

function run_stage15_benchmark(degree, sample_count)
    presentation = PresentationData(2, [], ["a", "b"])
    warmup_degree = min(degree, 6)
    stage15_allocated_search(presentation, warmup_degree, :copy)
    stage15_allocated_search(presentation, warmup_degree, :trail)

    copy_bytes = Int[]
    trail_bytes = Int[]
    copy_result = nothing
    trail_result = nothing
    for sample in 1:sample_count
        if isodd(sample)
            GC.gc()
            bytes, copy_result =
                stage15_allocated_search(presentation, degree, :copy)
            push!(copy_bytes, bytes)
            GC.gc()
            bytes, trail_result =
                stage15_allocated_search(presentation, degree, :trail)
            push!(trail_bytes, bytes)
        else
            GC.gc()
            bytes, trail_result =
                stage15_allocated_search(presentation, degree, :trail)
            push!(trail_bytes, bytes)
            GC.gc()
            bytes, copy_result =
                stage15_allocated_search(presentation, degree, :copy)
            push!(copy_bytes, bytes)
        end

        benchmark_result_signature(copy_result) ==
        benchmark_result_signature(trail_result) ||
            error("copy and trail benchmark results differ")
    end
    return copy_bytes, trail_bytes, copy_result
end

degree = benchmark_integer_argument(1, 7, "degree")
sample_count = benchmark_integer_argument(2, 3, "sample count")
isodd(sample_count) || error("sample count must be odd")

copy_bytes, trail_bytes, result = run_stage15_benchmark(degree, sample_count)
copy_median = benchmark_median(copy_bytes)
trail_median = benchmark_median(trail_bytes)
reduction = 1.0 - trail_median / copy_median
println("problem=F2 exact_index=$degree")
println("nodes=$(result.stats.nodes_visited) classes=$(length(result.classes))")
println("copy_allocated_bytes=$copy_bytes")
println("trail_allocated_bytes=$trail_bytes")
println("copy_median_bytes=$copy_median")
println("trail_median_bytes=$trail_median")
println("allocation_reduction_fraction=$reduction")
