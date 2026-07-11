function relabel_action_table(table::AbstractMatrix{<:Integer}, old_to_new)
    row_count, column_count = size(table)
    relabeled = Matrix{Int32}(undef, row_count, column_count)
    for old_row in 1:row_count
        new_row = old_to_new[old_row]
        for column in 1:column_count
            relabeled[new_row, column] = old_to_new[Int(table[old_row, column])]
        end
    end
    return relabeled
end

function run_class_search(problem::SearchProblem)
    state = SearchState(problem.max_index, problem.presentation.ngens)
    collector = ThreadedLowIndex.ResultCollector()
    stats = ThreadedLowIndex.SerialSearchStats()
    returned = ThreadedLowIndex.search_serial!(collector, state, problem, stats)
    @test returned === collector
    return ThreadedLowIndex.result_classes(collector), stats
end

function class_index_counts(classes)
    counts = Dict{Int,Int}()
    for result in classes
        index = subgroup_index(result)
        counts[index] = get(counts, index, 0) + 1
    end
    return counts
end

@testset "Canonical conjugacy classification" begin
    # Two involutions generating a transitive degree-three action. Generator b
    # fixes rooted row 1, while generator a fixes row 3.
    witness = Int32[
        2 2 1 1
        1 1 3 3
        3 3 2 2
    ]

    @testset "standardization and canonical invariance" begin
        key = canonical_conjugacy_key(witness)
        @test key.nrows == 3
        @test key.ncols == 4
        @test length(key.data) == 12

        for permutation in ([1, 2, 3], [2, 3, 1], [3, 1, 2], [2, 1, 3])
            relabeled = relabel_action_table(witness, permutation)
            @test canonical_conjugacy_key(relabeled) == key
        end

        for base in 1:3
            rerooted = standardize_from_base(witness, base)
            @test ThreadedLowIndex.rooted_standard_invariant(rerooted)
            @test canonical_conjugacy_key(rerooted) == key
        end

        @test_throws ArgumentError standardize_from_base(zeros(Int32, 2, 2), 1)
        @test_throws ArgumentError standardize_from_base(Int32[1 1; 2 2], 1)
        @test_throws ArgumentError standardize_from_base(witness, 0)
        @test_throws ArgumentError canonical_conjugacy_key(zeros(Int32, 2, 2))
        @test_throws ArgumentError canonical_conjugacy_key(Int32[1 1; 2 2])

        rank_zero = zeros(Int32, 1, 0)
        rank_zero_key = canonical_conjugacy_key(rank_zero)
        @test (rank_zero_key.nrows, rank_zero_key.ncols) == (1, 0)
        @test isempty(rank_zero_key.data)
        @test standardize_from_base(rank_zero, 1) == rank_zero
    end

    @testset "row-major serialization and lexical order" begin
        matrix = Int32[
            1 2
            3 4
        ]
        @test serialize_table_row_major(matrix) == Int32[1, 2, 3, 4]
        @test serialize_table_row_major(matrix) != vec(matrix)
        @test lexless(Int32[1, 2], Int32[1, 3])
        @test lexless(Int32[1, 2], Int32[1, 2, 0])
        @test !lexless(Int32[1, 3], Int32[1, 2])
        @test !lexless(Int32[1, 2], Int32[1, 2])
    end

    @testset "CanonicalKey content semantics" begin
        key = canonical_conjugacy_key(witness)
        equivalent_key = canonical_conjugacy_key(
            relabel_action_table(witness, [2, 3, 1]),
        )
        @test key == equivalent_key
        @test isequal(key, equivalent_key)
        @test hash(key) == hash(equivalent_key)

        dictionary = Dict{CanonicalKey,Symbol}(key => :present)
        @test dictionary[equivalent_key] == :present
        dictionary[equivalent_key] = :updated
        @test length(dictionary) == 1
        @test dictionary[key] == :updated

        source_data = Int32[1, 1]
        copied_key = CanonicalKey(1, 2, source_data)
        source_data[1] = 2
        @test copied_key.data == Int32[1, 1]

        later_key = CanonicalKey(1, 2, Int32[1, 2])
        @test isless(copied_key, later_key)
        @test !isless(later_key, copied_key)
        @test copied_key != later_key
        @test_throws DimensionMismatch CanonicalKey(2, 2, Int32[1, 1])

    end

    @testset "collector deduplication and rooted tie-break" begin
        first_root = standardize_from_base(witness, 1)
        second_root = standardize_from_base(witness, 2)
        first_data = serialize_table_row_major(first_root)
        second_data = serialize_table_row_major(second_root)
        @test first_data != second_data

        smaller, larger = if lexless(first_data, second_data)
            first_root, second_root
        else
            second_root, first_root
        end

        collector = ThreadedLowIndex.ResultCollector()
        @test ThreadedLowIndex.add_table_class!(collector, larger) == :inserted
        @test ThreadedLowIndex.add_table_class!(collector, larger) == :duplicate
        @test ThreadedLowIndex.add_table_class!(collector, smaller) == :replaced
        @test length(collector.by_key) == 1
        result = only(ThreadedLowIndex.result_classes(collector))
        @test result.table == smaller
        @test result.canonical_key == canonical_conjugacy_key(witness)
        @test subgroup_index(result) == 3
        @test number_of_generators(result) == 2

        smaller_snapshot = copy(smaller)
        smaller[1, 1] = 0
        @test result.table == smaller_snapshot

        validated_collector = ThreadedLowIndex.ResultCollector()
        @test ThreadedLowIndex._add_validated_table_class!(
            validated_collector,
            larger,
        ) == :inserted
        @test ThreadedLowIndex._add_validated_table_class!(
            validated_collector,
            larger,
        ) == :duplicate
        @test ThreadedLowIndex._add_validated_table_class!(
            validated_collector,
            smaller_snapshot,
        ) == :replaced
        validated_result = only(
            ThreadedLowIndex.result_classes(validated_collector),
        )
        @test validated_result.table == result.table
        @test validated_result.canonical_key == result.canonical_key
        @test first(keys(validated_collector.by_key)) isa CanonicalKey

        stored_key_data = copy(validated_result.canonical_key.data)
        fill!(validated_collector.canonical_workspace.best, 0)
        @test validated_result.canonical_key.data == stored_key_data

    end

    @testset "required rooted witness is not replaced by canonical reroot" begin
        presentation = PresentationData(2, [], ["a", "b"])
        problem = SearchProblem(
            presentation,
            3;
            exact_index=3,
            required_words=[[2]],
        )
        @test validate_complete_table(witness, problem; require_standard=true).valid

        canonical_reroot = standardize_from_base(witness, 3)
        key = canonical_conjugacy_key(witness)
        @test serialize_table_row_major(canonical_reroot) == key.data
        @test trace_complete_word(canonical_reroot, 1, [2]) != 1

        collector = ThreadedLowIndex.ResultCollector()
        @test ThreadedLowIndex.add_table_class!(collector, witness) == :inserted
        result = only(ThreadedLowIndex.result_classes(collector))
        @test result.table == witness
        @test result.canonical_key == key
        @test validate_complete_table(result.table, problem; require_standard=true).valid
    end

    @testset "deterministic result sorting" begin
        one = Int32[1 1]
        two = Int32[
            2 2
            1 1
        ]
        three = Int32[
            2 3
            3 1
            1 2
        ]
        collector = ThreadedLowIndex.ResultCollector()
        ThreadedLowIndex.add_table_class!(collector, three)
        ThreadedLowIndex.add_table_class!(collector, one)
        ThreadedLowIndex.add_table_class!(collector, two)
        classes = ThreadedLowIndex.result_classes(collector)
        @test subgroup_index.(classes) == [1, 2, 3]
        @test number_of_generators.(classes) == [1, 1, 1]
    end

    @testset "serial search returns conjugacy classes" begin
        presentation = PresentationData(
            2,
            [[1, 1], [2, 2, 2], [1, 2, 1, 2]],
            ["a", "b"],
        )
        problem = SearchProblem(presentation, 6)
        classes, stats = run_class_search(problem)
        @test class_index_counts(classes) == Dict(1 => 1, 2 => 1, 3 => 1, 6 => 1)
        @test stats.accepted_tables == 6
        @test length(classes) == 4

        for result in classes
            @test validate_complete_table(
                result.table,
                problem;
                require_standard=true,
            ).valid
            @test result.canonical_key == canonical_conjugacy_key(result.table)
        end

        for index in 2:length(classes)
            previous = classes[index - 1]
            current = classes[index]
            @test subgroup_index(previous) < subgroup_index(current) ||
                  isless(previous.canonical_key, current.canonical_key)
        end

        repeated_classes, repeated_stats = run_class_search(problem)
        @test [result.canonical_key for result in repeated_classes] ==
              [result.canonical_key for result in classes]
        @test [result.table for result in repeated_classes] ==
              [result.table for result in classes]
        @test repeated_stats.nodes_visited == stats.nodes_visited
    end
end
