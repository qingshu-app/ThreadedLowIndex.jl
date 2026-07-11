using ThreadedLowIndex

function checkpoint_example(io::IO=stdout)
    presentation = PresentationData(2, [], ["a", "b"])
    checkpoint = create_search_checkpoint(
        presentation,
        3;
        seed_target=4,
    )
    partial = resume_search(checkpoint; max_seeds=1)
    println(io, "partial_reason=$(partial.status.reason)")
    result = resume_search(checkpoint)
    println(io, "complete=$(result.status.complete)")
    println(io, "classes=$(length(result.classes))")
    return result
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    checkpoint_example()
end
