using ThreadedLowIndex

# GAP generator order: F := FreeGroup("a", "b", "c", "d", "e", "f")
names = ["a", "b", "c", "d", "e", "f"]

# A positive integer i means F.i; a negative integer -i means F.i^-1.
presentation = PresentationData(
    6,
    [
        [1, 1],          # a^2
        [6, 6],          # f^2
        [5, 5],          # e^2
        [-2, -6, -1],    # b^-1 * f^-1 * a^-1
        [-3, -5, 2],     # c^-1 * e^-1 * b
        [-4, -4, 3],     # d^-1 * d^-1 * c
    ],
    names,
)

# GAP's fourth LowIndexSubgroupsFpGroup argument [a, e, f]:
# none of these words, nor any conjugate, may lie in the subgroup.
torsion = [[1], [5], [6]]

up_to_four = low_index_table_classes(
    presentation,
    4;
    excluded_words=torsion,
    ntasks=4,
)

@assert up_to_four.status.complete
@assert length(up_to_four.classes) == 11

println("all indices <= 4: ", subgroup_index.(up_to_four.classes))
for (number, class) in enumerate(up_to_four.classes)
    short_words = purejulia_shortgens(presentation, class)
    println(
        "class $number: index=$(subgroup_index(class)), " *
        "short generators=$(word_to_string.(short_words, Ref(names)))",
    )
end

exactly_four = low_index_table_classes(
    presentation,
    4;
    exact_index=4,
    excluded_words=torsion,
    ntasks=4,
)

@assert exactly_four.status.complete
println("exactly index 4: ", length(exactly_four.classes), " classes")
println("generator actions of first exact-index class:")
display(generator_permutation_vectors(first(exactly_four.classes)))
