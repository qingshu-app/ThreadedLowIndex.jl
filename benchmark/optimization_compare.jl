using Distributed
using Statistics: median

length(ARGS) >= 2 || error(
    "usage: julia optimization_compare.jl OLD_PROJECT NEW_PROJECT " *
    "[OUTPUT_TSV] [SERIAL_SAMPLES] [PARALLEL_SAMPLES] [THREADS] " *
    "[WORKLOADS]",
)

old_project = abspath(ARGS[1])
new_project = abspath(ARGS[2])
output_path = length(ARGS) >= 3 ? abspath(ARGS[3]) :
              joinpath(@__DIR__, "optimization_comparison.tsv")
serial_samples = length(ARGS) >= 4 ? parse(Int, ARGS[4]) : 7
parallel_samples = length(ARGS) >= 5 ? parse(Int, ARGS[5]) : 5
thread_count = length(ARGS) >= 6 ? parse(Int, ARGS[6]) : 4
selected_workloads = length(ARGS) >= 7 ?
                     Set(Symbol.(split(ARGS[7], ','))) : nothing
isodd(serial_samples) || error("serial sample count must be odd")
isodd(parallel_samples) || error("parallel sample count must be odd")
serial_samples >= 1 || error("serial sample count must be positive")
parallel_samples >= 1 || error("parallel sample count must be positive")
thread_count >= 4 || error("the unified benchmark requires at least four threads")

worker_source = joinpath(@__DIR__, "OptimizationWorker.jl")
executable = Base.julia_cmd().exec[1]
old_pid = only(addprocs(
    1;
    exename=executable,
    exeflags=Cmd([
        "--project=$(old_project)",
        "--threads=$(thread_count)",
    ]),
))
new_pid = only(addprocs(
    1;
    exename=executable,
    exeflags=Cmd([
        "--project=$(new_project)",
        "--threads=$(thread_count)",
    ]),
))

try
    for pid in (old_pid, new_pid)
        remotecall_wait(include, pid, worker_source)
    end
    old_package_path = remotecall_fetch(
        () -> Main.optimization_package_path(),
        old_pid,
    )
    new_package_path = remotecall_fetch(
        () -> Main.optimization_package_path(),
        new_pid,
    )
    startswith(realpath(old_package_path), realpath(old_project)) || error(
        "old worker loaded $old_package_path instead of $old_project",
    )
    startswith(realpath(new_package_path), realpath(new_project)) || error(
        "new worker loaded $new_package_path instead of $new_project",
    )
    println("old_package=$old_package_path")
    println("new_package=$new_package_path")
    workloads = remotecall_fetch(() -> Main.OPTIMIZATION_WORKLOADS, old_pid)
    workloads == remotecall_fetch(() -> Main.OPTIMIZATION_WORKLOADS, new_pid) ||
        error("old and new benchmark workers disagree on workloads")
    if selected_workloads !== nothing
        unknown = setdiff(selected_workloads, Set(workloads))
        isempty(unknown) || error("unknown workloads: $(collect(unknown))")
        workloads = Tuple(
            workload for workload in workloads if workload in selected_workloads
        )
    end

    open(output_path, "w") do io
        println(
            io,
            "workload\timplementation\tsample\tseconds\tbytes\tclasses\tsignature",
        )
        println(
            "workload\told_median_s\tnew_median_s\tspeedup\t" *
            "old_median_bytes\tnew_median_bytes\tallocation_ratio",
        )
        for workload in workloads
            remotecall_fetch(old_pid, workload) do selected_workload
                Main.optimization_warmup(selected_workload)
            end
            remotecall_fetch(new_pid, workload) do selected_workload
                Main.optimization_warmup(selected_workload)
            end
            old_payload = remotecall_fetch(old_pid, workload) do selected_workload
                Main.optimization_exact_payload(selected_workload)
            end
            new_payload = remotecall_fetch(new_pid, workload) do selected_workload
                Main.optimization_exact_payload(selected_workload)
            end
            old_payload == new_payload || error(
                "exact deterministic payload changed for $workload",
            )
            println("exact_payload workload=$workload bytes=$(length(old_payload)) equal=true")
            old_payload = nothing
            new_payload = nothing

            sample_count = workload === :f2_exact8_threaded ?
                           parallel_samples : serial_samples
            measurements = Dict(:old => Any[], :new => Any[])
            for sample in 1:sample_count
                order = isodd(sample) ? ((:old, old_pid), (:new, new_pid)) :
                        ((:new, new_pid), (:old, old_pid))
                for (label, pid) in order
                    result = remotecall_fetch(pid, workload) do selected_workload
                        Main.optimization_measure(selected_workload)
                    end
                    push!(measurements[label], result)
                    println(
                        io,
                        join(
                            (
                                workload,
                                label,
                                sample,
                                result.seconds,
                                result.bytes,
                                result.classes,
                                result.signature,
                            ),
                            '\t',
                        ),
                    )
                    flush(io)
                end
                old_result = measurements[:old][end]
                new_result = measurements[:new][end]
                old_result.classes == new_result.classes ||
                    error("class count changed for $workload")
                old_result.signature == new_result.signature ||
                    error("deterministic signature changed for $workload")
                old_result.stats == new_result.stats ||
                    error("structural statistics changed for $workload")
            end

            old_seconds = getproperty.(measurements[:old], :seconds)
            new_seconds = getproperty.(measurements[:new], :seconds)
            old_bytes = getproperty.(measurements[:old], :bytes)
            new_bytes = getproperty.(measurements[:new], :bytes)
            old_time = median(old_seconds)
            new_time = median(new_seconds)
            old_allocation = median(old_bytes)
            new_allocation = median(new_bytes)
            println(
                join(
                    (
                        workload,
                        old_time,
                        new_time,
                        old_time / new_time,
                        old_allocation,
                        new_allocation,
                        new_allocation / old_allocation,
                    ),
                    '\t',
                ),
            )
        end
    end
    println("RESULTS=$output_path")
finally
    rmprocs(old_pid, new_pid)
end
