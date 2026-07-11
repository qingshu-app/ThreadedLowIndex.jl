using Profile
using Profile.Allocs

include(joinpath(@__DIR__, "OptimizationWorker.jl"))

workload = length(ARGS) >= 1 ? Symbol(ARGS[1]) : :commutator_square_high
mode = length(ARGS) >= 2 ? Symbol(ARGS[2]) : :cpu
optimization_warmup(workload)
optimization_measure(workload)

if mode === :cpu
    Profile.clear()
    @profile optimization_measure(workload)
    Profile.print(; mincount=2, format=:flat)
elseif mode === :allocs
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=0.001 optimization_measure(workload)
    Profile.Allocs.print(stdout, Profile.Allocs.fetch())
else
    error("profile mode must be cpu or allocs")
end
