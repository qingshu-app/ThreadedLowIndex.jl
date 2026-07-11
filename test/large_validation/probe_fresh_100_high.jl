using ThreadedLowIndex

include(joinpath(@__DIR__, "FreshPresentationCorpus100.jl"))

function run_fresh_100_high_probe()
    Threads.nthreads(:default) == 10 ||
        error("run this probe with exactly 10 Julia threads")
    cases = filter(case -> case.high_bound, fresh_presentation_corpus_100())
    length(cases) == 10 || error("expected exactly 10 high-bound cases")

    warmup = PresentationData(1, Word[], ["w"])
    low_index_table_classes(
        warmup,
        3;
        ntasks=10,
        backend=:trail,
        incremental=true,
        verify_results=false,
    )

    rows = NamedTuple[]
    for case in cases
        result = nothing
        seconds = @elapsed result = low_index_table_classes(
            case.presentation,
            case.max_index;
            ntasks=10,
            backend=:trail,
            incremental=true,
            verify_results=true,
        )
        result.status.complete || error("incomplete probe for $(case.name)")
        length(result.classes) >= 3 ||
            error("$(case.name) produced fewer than three classes")
        maximum_index = maximum(subgroup_index, result.classes)
        maximum_index == case.max_index || error(
            "$(case.name) did not produce a class at its configured bound " *
            "$(case.max_index); maximum observed index was $maximum_index",
        )
        row = (
            id=case.id,
            name=case.name,
            family=case.family,
            max_index=case.max_index,
            classes=length(result.classes),
            maximum_observed_index=maximum_index,
            nodes=result.stats.nodes_visited,
            seconds=seconds,
        )
        push!(rows, row)
        println(
            "HIGH_PROBE id=$(row.id) name=$(row.name) bound=$(row.max_index) " *
            "classes=$(row.classes) nodes=$(row.nodes) seconds=$(row.seconds)",
        )
        flush(stdout)
    end

    output_path = joinpath(@__DIR__, "fresh_100_high_probe.tsv")
    open(output_path, "w") do io
        println(
            io,
            "id\tname\tfamily\tmax_index\tclasses\t" *
            "maximum_observed_index\tnodes\tseconds",
        )
        for row in rows
            println(
                io,
                join(
                    (
                        row.id,
                        row.name,
                        row.family,
                        row.max_index,
                        row.classes,
                        row.maximum_observed_index,
                        row.nodes,
                        row.seconds,
                    ),
                    '\t',
                ),
            )
        end
    end
    println("RESULTS=$output_path")
    return nothing
end

run_fresh_100_high_probe()
