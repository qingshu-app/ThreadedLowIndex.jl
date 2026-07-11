using Oscar
using Statistics
using Test
using ThreadedLowIndex

const BATCH_SIZE = 67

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

result = nothing
search_seconds = @elapsed result = threaded_low_index_subgroup_classes(
    group,
    8;
    excluded=[ga, ge, gf],
    ntasks=10,
)
result.status.complete || error("index-8 search was incomplete")
length(result.classes) >= BATCH_SIZE ||
    error("search returned fewer than $BATCH_SIZE classes")

warmup_subgroup, _ = to_oscar_subgroup(group, first(result.classes))
shortgens(warmup_subgroup)

shortgens_seconds = Float64[]
validation_seconds = Float64[]
equalities = Bool[]
clean_displays = Bool[]
aggregate_word_length = Ref(0)

GC.gc()
for class in result.classes[1:BATCH_SIZE]
    subgroup, _ = to_oscar_subgroup(group, class)
    generators = nothing
    generator_seconds = @elapsed generators = shortgens(subgroup)
    push!(shortgens_seconds, generator_seconds)
    rebuilt = nothing
    rebuilt_seconds = @elapsed rebuilt, _ =
        sub(group, generators; check=false)
    push!(validation_seconds, rebuilt_seconds)
    push!(equalities, rebuilt == subgroup)
    push!(
        clean_displays,
        all(generator -> !occursin("|", string(generator)), generators),
    )
    aggregate_word_length[] += sum(length, letters.(generators))
end

@testset "67-subgroup shortgens batch" begin
    @test result.status.complete
    @test result.stats.worker_tasks == 10
    @test length(equalities) == BATCH_SIZE
    @test all(equalities)
    @test all(clean_displays)
end

println("threads=", Threads.nthreads())
println("search_tasks=", result.stats.worker_tasks)
println("search_classes=", length(result.classes))
println("search_seconds=", search_seconds)
println("batch_size=", BATCH_SIZE)
println("shortgens_total_seconds=", sum(shortgens_seconds))
println("shortgens_median_seconds=", median(shortgens_seconds))
println("shortgens_maximum_seconds=", maximum(shortgens_seconds))
println("validation_total_seconds=", sum(validation_seconds))
println("all_equal=", all(equalities))
println("aggregate_word_length=", aggregate_word_length[])
