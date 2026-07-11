const VALIDATION_DIR = @__DIR__
const PROJECT_ROOT = normpath(joinpath(VALIDATION_DIR, "..", ".."))
const WORKER_SCRIPT = joinpath(VALIDATION_DIR, "run_shortgens_200.jl")

function _worker_path(kind, worker, count, extension)
    return joinpath(
        VALIDATION_DIR,
        "shortgens_200_$(kind)_worker_$(worker)_of_$(count).$(extension)",
    )
end

function _expected_case_counts()
    path = joinpath(VALIDATION_DIR, "finite_200_results.tsv")
    lines = readlines(path)
    length(lines) == 201 || error("finite_200_results.tsv must contain 200 cases")
    return [parse(Int, split(line, '\t'; keepempty=true)[9]) for line in lines[2:end]]
end

function run_multiprocess_shortgens_200()
    worker_count = isempty(ARGS) ? 4 : parse(Int, ARGS[1])
    worker_count >= 1 || error("worker count must be positive")
    julia = Base.julia_cmd()
    processes = Base.Process[]
    logs = IO[]
    case_counts = _expected_case_counts()
    assignments = [Int[] for _ in 1:worker_count]
    loads = zeros(Int, worker_count)
    for case_id in sortperm(case_counts; rev=true)
        worker = argmin(loads)
        push!(assignments[worker], case_id)
        loads[worker] += case_counts[case_id]
    end
    foreach(sort!, assignments)

    for worker in 1:worker_count
        log_path = _worker_path("worker", worker, worker_count, "log")
        log_io = open(log_path, "w")
        base_command = `$(julia) --project=$(PROJECT_ROOT) --threads=1 $(WORKER_SCRIPT) 1 200 $(typemax(Int)) $worker $worker_count`
        command = addenv(
            base_command,
            "SHORTGENS_CASE_IDS" => join(assignments[worker], ','),
        )
        process = run(pipeline(command; stdout=log_io, stderr=log_io); wait=false)
        push!(processes, process)
        push!(logs, log_io)
        println(
            "WORKER_STARTED worker=$worker/$worker_count pid=$(getpid(process)) " *
            "classes=$(loads[worker]) cases=$(join(assignments[worker], ',')) " *
            "log=$log_path",
        )
    end

    worker_success = trues(worker_count)
    for worker in 1:worker_count
        wait(processes[worker])
        close(logs[worker])
        worker_success[worker] = success(processes[worker])
        println(
            "WORKER_DONE worker=$worker/$worker_count success=$(worker_success[worker])",
        )
        flush(stdout)
    end

    combined_results = joinpath(
        VALIDATION_DIR,
        "shortgens_200_multiprocess_results.tsv",
    )
    combined_failures = joinpath(
        VALIDATION_DIR,
        "shortgens_200_multiprocess_failures.tsv",
    )
    summary_path = joinpath(
        VALIDATION_DIR,
        "shortgens_200_multiprocess_summary.md",
    )

    totals = zeros(Float64, 16)
    result_rows = 0
    open(combined_results, "w") do output
        println(
            output,
            "worker\tid\tname\tfamily\tmax_index\tclasses\tpure_checked\t" *
            "oscar_checked\tpure_failures\toscar_failures\t" *
            "conversion_failures\tsearch_seconds\tpure_seconds\t" *
            "oscar_seconds\tvalidation_seconds\traw_generators\t" *
            "pure_generators\toscar_generators\traw_word_length\t" *
            "pure_word_length\toscar_word_length",
        )
        for worker in 1:worker_count
            path = _worker_path("results", worker, worker_count, "tsv")
            lines = readlines(path)
            length(lines) >= 2 || error("worker $worker result file is empty")
            for line in lines[2:end]
                fields = split(line, '\t'; keepempty=true)
                length(fields) == 20 || error("malformed worker result row")
                println(output, "$worker\t$line")
                result_rows += 1
                for (total_index, field_index) in enumerate(5:20)
                    totals[total_index] += parse(Float64, fields[field_index])
                end
            end
        end
    end

    failure_count = 0
    open(combined_failures, "w") do output
        println(output, "worker\tcase_id\tcase_name\tclass_index\tstage\terror")
        for worker in 1:worker_count
            path = _worker_path("failures", worker, worker_count, "tsv")
            lines = readlines(path)
            for line in lines[2:end]
                isempty(strip(line)) && continue
                println(output, "$worker\t$line")
                failure_count += 1
            end
        end
    end

    expected_classes = sum(case_counts)
    tested_classes = round(Int, totals[1])
    pure_checked = round(Int, totals[2])
    oscar_checked = round(Int, totals[3])
    pure_failures = round(Int, totals[4])
    oscar_failures = round(Int, totals[5])
    conversion_failures = round(Int, totals[6])

    open(summary_path, "w") do io
        println(io, "# Multiprocess 200-presentation short-generator validation")
        println(io)
        println(io, "- Worker processes: $worker_count")
        println(io, "- Worker result rows: $result_rows")
        println(io, "- Expected subgroup classes: $expected_classes")
        println(io, "- Tested subgroup classes: $tested_classes")
        println(io, "- Pure Julia bidirectional-containment passes: $pure_checked")
        println(io, "- Oscar bidirectional-containment passes: $oscar_checked")
        println(io, "- Pure Julia failures: $pure_failures")
        println(io, "- Oscar failures: $oscar_failures")
        println(io, "- Conversion failures: $conversion_failures")
        println(io, "- Detailed failure rows: $failure_count")
        println(io, "- Summed worker search seconds: $(totals[7])")
        println(io, "- Pure Julia shortening seconds: $(totals[8])")
        println(io, "- Oscar shortening seconds: $(totals[9])")
        println(io, "- Bidirectional containment seconds: $(totals[10])")
        println(io, "- Raw Schreier generators: $(round(Int, totals[11]))")
        println(io, "- Pure Julia generators: $(round(Int, totals[12]))")
        println(io, "- Oscar generators: $(round(Int, totals[13]))")
        println(io, "- Raw Schreier total word length: $(round(Int, totals[14]))")
        println(io, "- Pure Julia total word length: $(round(Int, totals[15]))")
        println(io, "- Oscar total word length: $(round(Int, totals[16]))")
        println(io)
        println(
            io,
            "Every shortened subgroup is compared with the original Schreier " *
            "subgroup by explicit generator-membership checks in both directions. " *
            "No group family uses an index-only or other special-case test.",
        )
    end

    println("RESULTS=$combined_results")
    println("FAILURES=$combined_failures")
    println("SUMMARY=$summary_path")
    all(worker_success) || error("one or more worker processes failed")
    result_rows == 200 || error("expected 200 combined case rows, got $result_rows")
    tested_classes == expected_classes || error("not every subgroup class was tested")
    pure_checked == expected_classes || error("not every pure Julia result passed")
    oscar_checked == expected_classes || error("not every Oscar result passed")
    pure_failures == 0 || error("pure Julia failures occurred")
    oscar_failures == 0 || error("Oscar failures occurred")
    conversion_failures == 0 || error("conversion failures occurred")
    failure_count == 0 || error("failure rows were recorded")
    return nothing
end

run_multiprocess_shortgens_200()
