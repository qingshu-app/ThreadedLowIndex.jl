function stage13_keys(result::LowIndexSearchResult)
    return [class.canonical_key for class in result.classes]
end

function stage13_compare_deterministic_stats(left::LowIndexStats, right::LowIndexStats)
    for field in fieldnames(LowIndexStats)
        field === :elapsed_seconds && continue
        @test getfield(left, field) == getfield(right, field)
    end
end

@testset "Stage 13 public result, stats, status, and limits" begin
    @testset "limit and status validation" begin
        @test SearchLimits().max_nodes === nothing
        @test SearchLimits(max_nodes=0).max_nodes == 0
        @test SearchLimits(max_classes=2).max_classes == 2
        @test_throws ArgumentError SearchLimits(max_nodes=-1)
        @test_throws ArgumentError SearchLimits(max_classes=-1)

        @test SearchStatus(true, :completed).complete
        @test !SearchStatus(false, :node_limit).complete
        @test !SearchStatus(false, :cancelled).complete
        @test_throws ArgumentError SearchStatus(true, :node_limit)
        @test_throws ArgumentError SearchStatus(false, :completed)
        @test_throws ArgumentError SearchStatus(false, :unknown)
    end

    @testset "complete deterministic public result" begin
        presentation = PresentationData(1, [[1, 1]], ["a"])
        problem = SearchProblem(presentation, 3)
        first = low_index_table_classes(presentation, 3; ntasks=1)
        second = low_index_table_classes(presentation, 3; ntasks=1)
        unchecked = low_index_table_classes(
            presentation,
            3;
            ntasks=1,
            verify_results=false,
        )

        @test first isa LowIndexSearchResult
        @test first.classes isa Vector{LowIndexTableClass}
        @test first.stats isa LowIndexStats
        @test first.status isa SearchStatus
        @test first.status.complete
        @test first.status.reason === :completed
        @test length(first.classes) == 2
        @test stage13_keys(first) == stage13_keys(second) == stage13_keys(unchecked)
        @test all(
            !ThreadedLowIndex._class_result_less(
                first.classes[index + 1],
                first.classes[index],
            ) for index in 1:(length(first.classes) - 1)
        )

        for class in first.classes
            @test validate_complete_table(
                class.table,
                problem;
                require_standard=true,
            ).valid
        end

        stats = first.stats
        @test isimmutable(stats)
        @test stats.nodes_visited > 0
        @test stats.branch_attempts > 0
        @test stats.assignments >= stats.forced_assignments >= 0
        @test stats.complete_candidates >= stats.valid_rooted_tables
        @test stats.valid_rooted_tables == stats.canonicalizations
        @test stats.conjugacy_classes_found == length(first.classes)
        @test stats.duplicates_removed ==
              stats.valid_rooted_tables - stats.conjugacy_classes_found
        @test stats.assignment_conflicts >= 0
        @test stats.relator_contradictions >= 0
        @test stats.required_contradictions >= 0
        @test stats.excluded_rejections == 0
        @test stats.index_rejections == 0
        @test stats.max_depth >= 0
        @test 2 <= stats.peak_nrows <= 3
        @test stats.seed_count == 1
        @test stats.worker_tasks == 1
        @test stats.julia_threads_available == Threads.nthreads()
        @test stats.elapsed_seconds >= 0.0
        stage13_compare_deterministic_stats(first.stats, second.stats)

        @test occursin("LowIndexSearchResult", summary(first))
        @test occursin("complete=true", sprint(show, first))
        @test occursin("status:", sprint(show, MIME"text/plain"(), first))
        @test occursin("nodes_visited", sprint(show, first.stats))
        @test occursin("max_nodes", sprint(show, SearchLimits(max_nodes=1)))
        @test occursin("reason=:completed", sprint(show, first.status))
    end

    @testset "node limit marks partial classifications" begin
        presentation = PresentationData(1, [], ["a"])
        full = low_index_table_classes(presentation, 4; ntasks=1)
        zero = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            limits=SearchLimits(max_nodes=0),
        )
        partial = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            limits=SearchLimits(max_nodes=1),
        )
        repeated = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            limits=SearchLimits(max_nodes=1),
        )
        exact_budget = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            limits=SearchLimits(max_nodes=full.stats.nodes_visited),
        )

        @test full.status.complete
        @test zero.status == SearchStatus(false, :node_limit)
        @test zero.stats.nodes_visited == 0
        @test isempty(zero.classes)
        @test !partial.status.complete
        @test partial.status.reason === :node_limit
        @test partial.stats.nodes_visited == 1
        @test stage13_keys(partial) == stage13_keys(repeated)
        stage13_compare_deterministic_stats(partial.stats, repeated.stats)
        @test exact_budget.status.complete
        @test stage13_keys(exact_budget) == stage13_keys(full)
    end

    @testset "rejection counters and API boundaries" begin
        presentation = PresentationData(1, [[1, 1]], ["a"])
        wrong_index = low_index_table_classes(
            presentation,
            3;
            exact_index=3,
            ntasks=1,
        )
        @test wrong_index.status.complete
        @test isempty(wrong_index.classes)
        @test wrong_index.stats.index_rejections > 0

        impossible = low_index_table_classes(
            PresentationData(1, [], ["a"]),
            2;
            excluded_words=[Int[]],
            ntasks=1,
        )
        @test impossible.status.complete
        @test isempty(impossible.classes)
        @test impossible.stats.excluded_rejections == 1

        @test_throws ArgumentError low_index_table_classes(
            presentation,
            3;
            ntasks=0,
        )
        @test_throws ArgumentError low_index_table_classes(
            presentation,
            3;
            ntasks=true,
        )
        class_limited = low_index_table_classes(
            presentation,
            3;
            ntasks=1,
            limits=SearchLimits(max_classes=1),
        )
        @test class_limited.status == SearchStatus(false, :class_limit)
        @test length(class_limited.classes) == 1
    end

    @test fieldnames(LowIndexStats) == (
        :nodes_visited,
        :branch_attempts,
        :assignments,
        :forced_assignments,
        :complete_candidates,
        :valid_rooted_tables,
        :conjugacy_classes_found,
        :duplicates_removed,
        :assignment_conflicts,
        :relator_contradictions,
        :required_contradictions,
        :excluded_rejections,
        :index_rejections,
        :canonicalizations,
        :max_depth,
        :peak_nrows,
        :seed_count,
        :worker_tasks,
        :julia_threads_available,
        :elapsed_seconds,
    )
end
