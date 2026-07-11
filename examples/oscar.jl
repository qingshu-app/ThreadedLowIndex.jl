using Oscar
using ThreadedLowIndex

function oscar_example(io::IO=stdout)
    free = free_group(:a)
    a = only(gens(free))
    group, _ = quo(free, [a^2])
    result = threaded_low_index_subgroup_classes(group, 3; ntasks=1)
    println(io, "complete=$(result.status.complete)")
    println(io, "classes=$(length(result.classes))")
    println(io, "indices=$(subgroup_index.(result.classes))")
    return result
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    oscar_example()
end
