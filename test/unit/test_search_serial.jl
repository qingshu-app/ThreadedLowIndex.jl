function run_raw_search(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.RawTableCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    returned = ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    @test returned === collector
    return collector, stats
end

function raw_index_counts(collector)
    counts = Dict{Int,Int}()
    for table in collector.tables
        index = size(table, 1)
        counts[index] = get(counts, index, 0) + 1
    end
    return counts
end

function verify_raw_results(problem, collector)
    for table in collector.tables
        report = validate_complete_table(table, problem; require_standard=true)
        @test report.valid
        @test eltype(table) === Int32
        @test ThreadedLowIndex.rooted_standard_invariant(table)
        @test size(table, 1) <= problem.max_index
        if problem.exact_index !== nothing
            @test size(table, 1) == problem.exact_index
        end
    end
end

@testset "Serial rooted-standard raw search" begin
    @testset "trivial group and exact-index filtering" begin
        presentation = PresentationData(0, [], [])
        problem = SearchProblem(presentation, 3)
        collector, stats = run_raw_search(problem)
        @test raw_index_counts(collector) == Dict(1 => 1)
        @test stats.accepted_tables == 1
        @test stats.complete_candidates == 1
        verify_raw_results(problem, collector)

        exact_two = SearchProblem(presentation, 3; exact_index=2)
        collector, stats = run_raw_search(exact_two)
        @test isempty(collector.tables)
        @test stats.invalid_candidates == 1
    end

    @testset "infinite cyclic group and constraints" begin
        presentation = PresentationData(1, [], ["a"])
        problem = SearchProblem(presentation, 3)
        collector, stats = run_raw_search(problem)
        @test raw_index_counts(collector) == Dict(1 => 1, 2 => 1, 3 => 1)
        @test stats.nodes_visited > 0
        @test stats.branch_attempts > 0
        verify_raw_results(problem, collector)

        exact_two = SearchProblem(presentation, 3; exact_index=2)
        collector, _ = run_raw_search(exact_two)
        @test raw_index_counts(collector) == Dict(2 => 1)
        verify_raw_results(exact_two, collector)

        required = SearchProblem(presentation, 3; required_words=[[1]])
        collector, _ = run_raw_search(required)
        @test raw_index_counts(collector) == Dict(1 => 1)
        verify_raw_results(required, collector)

        excluded = SearchProblem(presentation, 3; excluded_words=[[1]])
        collector, _ = run_raw_search(excluded)
        @test raw_index_counts(collector) == Dict(2 => 1, 3 => 1)
        verify_raw_results(excluded, collector)

        impossible = SearchProblem(presentation, 3; excluded_words=[Int[]])
        collector, stats = run_raw_search(impossible)
        @test isempty(collector.tables)
        @test stats.contradictions == 1
    end

    @testset "small finite groups" begin
        cases = [
            (
                "C2",
                PresentationData(1, [[1, 1]], ["a"]),
                3,
                Dict(1 => 1, 2 => 1),
            ),
            (
                "C3",
                PresentationData(1, [[1, 1, 1]], ["a"]),
                3,
                Dict(1 => 1, 3 => 1),
            ),
            (
                "C2xC2",
                PresentationData(
                    2,
                    [[1, 1], [2, 2], [1, 2, -1, -2]],
                    ["a", "b"],
                ),
                4,
                Dict(1 => 1, 2 => 3, 4 => 1),
            ),
            (
                "S3",
                PresentationData(
                    2,
                    [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
                    ["a", "b"],
                ),
                6,
                Dict(1 => 1, 2 => 1, 3 => 3, 6 => 1),
            ),
        ]

        for (name, presentation, maximum_index, expected_counts) in cases
            @testset "$name" begin
                problem = SearchProblem(presentation, maximum_index)
                collector, stats = run_raw_search(problem)
                @test raw_index_counts(collector) == expected_counts
                @test stats.accepted_tables == sum(values(expected_counts))
                verify_raw_results(problem, collector)
            end
        end
    end

    @testset "deterministic DFS order and state ownership" begin
        presentation = PresentationData(
            2,
            [[1, 1], [2, 2], [1, 2, -1, -2]],
            ["a", "b"],
        )
        problem = SearchProblem(presentation, 4)
        first_collector, first_stats = run_raw_search(problem)
        second_collector, second_stats = run_raw_search(problem)
        @test first_collector.tables == second_collector.tables
        @test first_stats.nodes_visited == second_stats.nodes_visited
        @test first_stats.branch_attempts == second_stats.branch_attempts

        first_snapshot = copy(first_collector.tables[1])
        second_collector.tables[1][1, 1] = 0
        @test first_collector.tables[1] == first_snapshot
    end

    @testset "search boundary validation" begin
        presentation = PresentationData(1, [], ["a"])
        problem = SearchProblem(presentation, 3)
        collector = ThreadedLowIndex.RawTableCollector()
        stats = ThreadedLowIndex.SerialSearchStats()

        @test_throws DimensionMismatch ThreadedLowIndex.search_serial!(
            collector,
            SearchState(3, 2),
            problem,
            stats,
        )
        @test_throws DimensionMismatch ThreadedLowIndex.search_serial!(
            collector,
            SearchState(2, 1),
            problem,
            stats,
        )
        @test_throws ArgumentError ThreadedLowIndex.search_serial!(
            collector,
            SearchState(3, 1),
            problem,
            stats,
            :not_implemented,
        )
    end
end
