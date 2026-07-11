using Oscar
using Statistics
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

extension_module = Base.get_extension(
    ThreadedLowIndex,
    :ThreadedLowIndexOscarExt,
)

function measure_class(group, class)
    subgroup = nothing
    embedding = nothing
    subgroup_seconds = @elapsed subgroup, embedding =
        to_oscar_subgroup(group, class)

    subgroup_to_fp = nothing
    fp_group = nothing
    fp_seconds = @elapsed begin
        subgroup_to_fp = isomorphism(FPGroup, subgroup)
        fp_group = codomain(subgroup_to_fp)
    end

    simplified = nothing
    fp_to_simplified = nothing
    tietze_seconds = @elapsed simplified, fp_to_simplified =
        simplified_fp_group(fp_group)

    ambient_words = nothing
    map_seconds = @elapsed begin
        generators_in_subgroup = [
            preimage(
                subgroup_to_fp,
                preimage(fp_to_simplified, generator),
            )
            for generator in gens(simplified)
        ]
        mapped_generators = embedding.(generators_in_subgroup)
        ambient_words = [
            Int.(letters(generator))
            for generator in mapped_generators
        ]
    end

    shortened_words = nothing
    nielsen_seconds = @elapsed shortened_words =
        extension_module._nielsen_shorten_ambient_words(ambient_words)
    return (
        subgroup=subgroup_seconds,
        fp=fp_seconds,
        tietze=tietze_seconds,
        map=map_seconds,
        nielsen=nielsen_seconds,
        total=subgroup_seconds + fp_seconds + tietze_seconds +
              map_seconds + nielsen_seconds,
        length=sum(length, shortened_words),
    )
end

measure_class(group, first(result.classes))
measurements = [measure_class(group, class) for class in result.classes]

for field in (:subgroup, :fp, :tietze, :map, :nielsen, :total)
    values = [getproperty(measurement, field) for measurement in measurements]
    println(
        field,
        "\ttotal=",
        sum(values),
        "\tmedian=",
        median(values),
        "\tmaximum=",
        maximum(values),
    )
end
println("aggregate_word_length=", sum(m.length for m in measurements))
