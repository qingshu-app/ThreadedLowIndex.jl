using ThreadedLowIndex

function optimization_checkpoint_bytes()
    presentation = PresentationData(2, Word[], ["a", "b"])
    checkpoint = create_search_checkpoint(
        presentation,
        4;
        seed_target=8,
    )
    advance_search_checkpoint!(checkpoint; max_seeds=1, backend=:trail)
    # Wall-clock accumulation is intentionally persisted but is not a layout
    # field. Normalize it so cross-version bytes test only deterministic data.
    checkpoint.elapsed_seconds = 0.0
    io = IOBuffer()
    write_search_checkpoint(io, checkpoint)
    return take!(io)
end

function optimization_checkpoint_roundtrip(bytes::Vector{UInt8})
    checkpoint = read_search_checkpoint(IOBuffer(bytes))
    io = IOBuffer()
    write_search_checkpoint(io, checkpoint)
    return take!(io)
end
