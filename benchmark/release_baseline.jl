using ThreadedLowIndex
include(joinpath(@__DIR__, "BenchmarkSupport.jl"))
using .BenchmarkSupport

function release_benchmark_search(presentation, degree, configuration)
    first_result_seconds = Ref(NaN)
    started_ns = time_ns()
    callback = configuration.ntasks == 1 ?
               (_ -> begin
                    isnan(first_result_seconds[]) &&
                        (first_result_seconds[] =
                            Float64(time_ns() - started_ns) / 1.0e9)
                end) : nothing
    measurement = @timed low_index_table_classes(
        presentation,
        degree;
        exact_index=degree,
        ntasks=configuration.ntasks,
        backend=configuration.backend,
        incremental=configuration.incremental,
        verify_results=false,
        on_class=callback,
    )
    return (
        seconds=measurement.time,
        bytes=measurement.bytes,
        first_result_seconds=first_result_seconds[],
        result=measurement.value,
    )
end

degree = benchmark_integer_argument(1, 7, "exact degree")
sample_count = benchmark_integer_argument(2, 3, "sample count")
isodd(sample_count) || error("sample count must be odd")
parallel_tasks = benchmark_integer_argument(
    3,
    min(4, Threads.nthreads(:default)),
    "parallel task count",
)
parallel_tasks >= 2 || error("parallel task count must be at least two")

presentation = PresentationData(2, [[1, 1], [2, 2, 2]], ["a", "b"])
configurations = [
    (name=:copy_serial, backend=:copy, incremental=false, ntasks=1),
    (name=:trail_serial, backend=:trail, incremental=false, ntasks=1),
    (name=:incremental_serial, backend=:trail, incremental=true, ntasks=1),
    (
        name=:trail_parallel,
        backend=:trail,
        incremental=true,
        ntasks=parallel_tasks,
    ),
]

warmup_degree = min(degree, 5)
for configuration in configurations
    release_benchmark_search(presentation, warmup_degree, configuration)
end

samples = Dict(
    configuration.name => NamedTuple[] for configuration in configurations
)
last_results = Dict{Symbol,LowIndexSearchResult}()
for sample in 1:sample_count
    offset = mod(sample - 1, length(configurations))
    order = vcat(configurations[(offset + 1):end], configurations[1:offset])
    for configuration in order
        GC.gc()
        measurement = release_benchmark_search(
            presentation,
            degree,
            configuration,
        )
        push!(samples[configuration.name], measurement)
        last_results[configuration.name] = measurement.result
    end
    signatures = [
        benchmark_result_signature(last_results[configuration.name])
        for configuration in configurations
    ]
    all(signature == first(signatures) for signature in signatures) ||
        error("benchmark configurations returned different classes")
end

println("benchmark=correctness_release_baseline_v1")
println("julia_version=$(VERSION)")
println("os=$(Sys.KERNEL) arch=$(Sys.ARCH)")
println("cpu_threads=$(Sys.CPU_THREADS) julia_threads=$(Threads.nthreads())")
println("presentation=C2_free_product_C3 relators=[[1,1],[2,2,2]]")
println("max_index=$degree exact_index=$degree required=[] excluded=[]")
println("samples=$sample_count parallel_tasks=$parallel_tasks")

for configuration in configurations
    measurements = samples[configuration.name]
    seconds = [measurement.seconds for measurement in measurements]
    bytes = [measurement.bytes for measurement in measurements]
    first_seconds = [
        measurement.first_result_seconds for measurement in measurements
        if !isnan(measurement.first_result_seconds)
    ]
    result = last_results[configuration.name]
    stats = result.stats
    println("configuration=$(configuration.name)")
    println("  backend=$(configuration.backend) incremental=$(configuration.incremental) ntasks=$(configuration.ntasks)")
    println("  elapsed_samples=$seconds")
    println("  median_elapsed=$(benchmark_median(seconds))")
    println("  allocated_samples=$bytes")
    println("  median_allocated=$(benchmark_median(bytes))")
    println("  first_result_samples=$first_seconds")
    println("  nodes=$(stats.nodes_visited) branch_attempts=$(stats.branch_attempts)")
    println("  forced_assignments=$(stats.forced_assignments) complete_candidates=$(stats.complete_candidates)")
    println("  valid_rooted_tables=$(stats.valid_rooted_tables) conjugacy_classes=$(stats.conjugacy_classes_found)")
    println("  duplicates=$(stats.duplicates_removed) seed_count=$(stats.seed_count)")
end
