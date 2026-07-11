using ThreadedLowIndex

Threads.nthreads(:default) >= 4 || error("run this smoke test with at least four threads")

presentation = PresentationData(
    6,
    [
        [1, 1],
        [6, 6],
        [5, 5],
        [-2, -6, -1],
        [-3, -5, 2],
        [-4, -4, 3],
    ],
    ["a", "b", "c", "d", "e", "f"],
)
excluded = [[1], [5], [6]]

serial = low_index_table_classes(
    presentation,
    4;
    excluded_words=excluded,
    ntasks=1,
    backend=:trail,
)
threaded = low_index_table_classes(
    presentation,
    4;
    excluded_words=excluded,
    ntasks=4,
    backend=:trail,
)

signature(result) = [
    (
        class.canonical_key,
        serialize_table_row_major(class.table),
    ) for class in result.classes
]

serial.status.complete || error("serial smoke search was incomplete")
threaded.status.complete || error("threaded smoke search was incomplete")
length(threaded.classes) == 11 || error("expected 11 subgroup classes")
all(subgroup_index(class) == 4 for class in threaded.classes) ||
    error("the excluded example must contain only index-four classes")
signature(serial) == signature(threaded) ||
    error("serial and four-task rooted witnesses differ")

for class in threaded.classes
    words = purejulia_shortgens(presentation, class)
    all(trace_complete_word(class.table, 1, word) == 1 for word in words) ||
        error("a shortened generator does not fix the subgroup base coset")
end

println("active_project=$(Base.active_project())")
println("package_path=$(pathof(ThreadedLowIndex))")
println("threads=$(Threads.nthreads(:default))")
println("classes=$(length(threaded.classes))")
println("serial_threaded_equal=true")
