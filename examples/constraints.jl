using ThreadedLowIndex

function constraints_example(io::IO=stdout)
    presentation = PresentationData(1, [], ["a"])
    result = low_index_table_classes(
        presentation,
        2;
        exact_index=2,
        excluded_words=[[1]],
        ntasks=1,
    )
    println(io, "complete=$(result.status.complete)")
    println(io, "classes=$(length(result.classes))")
    println(io, "indices=$(subgroup_index.(result.classes))")
    return result
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    constraints_example()
end
