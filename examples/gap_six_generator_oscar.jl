using Oscar
using ThreadedLowIndex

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
result = threaded_low_index_subgroup_classes(
    group,
    4;
    excluded=[ga, ge, gf],
    ntasks=4,
)

@assert result.status.complete
@assert length(result.classes) == 11
println("indices: ", subgroup_index.(result.classes))

# Convert one pure-Julia result representative into an Oscar subgroup.
subgroup, embedding = to_oscar_subgroup(group, first(result.classes))
println("Oscar subgroup generators: ", gens(subgroup))

clean_generators = shortgens(subgroup)
println("Tietze-simplified clean generators: ", clean_generators)
