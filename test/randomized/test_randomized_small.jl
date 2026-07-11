function release_result_signature(result::LowIndexSearchResult)
    return [
        (
            class.canonical_key,
            Tuple(serialize_table_row_major(class.table)),
        ) for class in result.classes
    ]
end

@testset "Stage 18 fixed-seed randomized small presentations" begin
    cases = release_random_cases()
    @test length(cases) == length(RELEASE_RANDOM_SEEDS) * 4
    @test all(case.oracle_cases <= 10_000 for case in cases)

    for case in cases
        label = release_random_case_label(case)
        @testset "$label" begin
            problem = case.problem
            presentation = problem.presentation
            exact_index = problem.exact_index::Int
            reference = low_index_table_classes(
                presentation,
                exact_index;
                exact_index=exact_index,
                required_words=problem.required_words,
                excluded_words=problem.excluded_words,
                ntasks=1,
                backend=:copy,
                incremental=false,
            )
            optimized = low_index_table_classes(
                presentation,
                exact_index;
                exact_index=exact_index,
                required_words=problem.required_words,
                excluded_words=problem.excluded_words,
                ntasks=1,
                backend=:trail,
                incremental=true,
            )
            parallel = low_index_table_classes(
                presentation,
                exact_index;
                exact_index=exact_index,
                required_words=problem.required_words,
                excluded_words=problem.excluded_words,
                ntasks=2,
                backend=:trail,
                incremental=true,
            )
            exhaustive = bruteforce_action_keys(
                problem,
                exact_index;
                max_cases=10_000,
            )

            @test reference.status.complete
            @test optimized.status.complete
            @test parallel.status.complete
            @test release_result_signature(reference) ==
                  release_result_signature(optimized) ==
                  release_result_signature(parallel)
            @test Set(class.canonical_key for class in optimized.classes) ==
                  exhaustive
            @test all(
                validate_complete_table(
                    class.table,
                    problem;
                    require_standard=true,
                ).valid for class in optimized.classes
            )
        end
    end
end
