using ThreadedLowIndex

function basic_example(io::IO=stdout)
    presentation = PresentationData(1, [[1, 1]], ["a"])
    result = low_index_table_classes(presentation, 3; ntasks=1)
    println(io, "complete=$(result.status.complete)")
    println(io, "classes=$(length(result.classes))")
    println(io, "indices=$(subgroup_index.(result.classes))")
    return result
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    basic_example()
end
