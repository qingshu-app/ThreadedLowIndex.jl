using Distributed
using SHA

length(ARGS) == 2 || error(
    "usage: julia checkpoint_compatibility.jl OLD_PROJECT NEW_PROJECT",
)
old_project = abspath(ARGS[1])
new_project = abspath(ARGS[2])
worker_source = joinpath(@__DIR__, "CheckpointCompatibilityWorker.jl")
executable = Base.julia_cmd().exec[1]

old_pid = only(addprocs(
    1;
    exename=executable,
    exeflags=Cmd(["--project=$(old_project)"]),
))
new_pid = only(addprocs(
    1;
    exename=executable,
    exeflags=Cmd(["--project=$(new_project)"]),
))

try
    remotecall_wait(include, old_pid, worker_source)
    remotecall_wait(include, new_pid, worker_source)
    old_bytes = remotecall_fetch(
        () -> Main.optimization_checkpoint_bytes(),
        old_pid,
    )
    new_bytes = remotecall_fetch(
        () -> Main.optimization_checkpoint_bytes(),
        new_pid,
    )
    old_bytes == new_bytes || error(
        "old and new versions wrote different TLIXCP1 bytes",
    )
    new_roundtrip = remotecall_fetch(new_pid, old_bytes) do bytes
        Main.optimization_checkpoint_roundtrip(bytes)
    end
    new_roundtrip == old_bytes || error(
        "the new version did not preserve old TLIXCP1 bytes on round-trip",
    )
    println("format=TLIXCP1")
    println("bytes=$(length(old_bytes))")
    println("sha256=$(bytes2hex(sha256(old_bytes)))")
    println("old_new_bytes_equal=true")
    println("new_reads_old_roundtrip_equal=true")
finally
    rmprocs(old_pid, new_pid)
end
