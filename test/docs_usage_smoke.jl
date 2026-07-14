using Test
using ThreadedLowIndex
using Oscar

@testset "USAGE_ZH pure Julia examples" begin
    c2 = PresentationData(1, [[1, 1]], ["a"])

    bounded = low_index_table_classes(c2, 2; ntasks=1)
    @test bounded.status.complete
    @test bounded.status.reason == :completed
    @test subgroup_index.(bounded.classes) == [1, 2]

    exact = low_index_table_classes(c2, 2; exact_index=2, ntasks=1)
    @test exact.status.complete
    @test length(exact.classes) == 1
    @test subgroup_index(exact.classes[1]) == 2

    c2_times_c3 = PresentationData(
        2,
        [
            [1, 1],
            [2, 2, 2],
            [1, 2, -1, -2],
        ],
        ["a", "b"],
    )
    product_classes = low_index_table_classes(c2_times_c3, 6; ntasks=1)
    product_exact_three = low_index_table_classes(
        c2_times_c3,
        3;
        exact_index=3,
        ntasks=1,
    )
    @test subgroup_index.(product_classes.classes) == [1, 2, 3, 6]
    @test subgroup_index.(product_exact_three.classes) == [3]

    infinite_cyclic = PresentationData(1, [], ["a"])
    constrained = low_index_table_classes(
        infinite_cyclic,
        3;
        exact_index=3,
        required_words=[[1, 1, 1]],
        excluded_words=[[1]],
        ntasks=1,
    )
    @test constrained.status.complete
    @test length(constrained.classes) == 1

    names = ["a", "b", "c", "d", "e", "f"]
    presentation = PresentationData(
        6,
        [
            [1, 1],
            [6, 6],
            [5, 5],
            [-2, -6, -1],
            [-3, -5, 2],
            [-4, -4, 3],
        ],
        names,
    )
    torsion = [[1], [5], [6]]

    result = low_index_table_classes(
        presentation,
        4;
        excluded_words=torsion,
        ntasks=min(4, Threads.nthreads(:default)),
        backend=:trail,
    )
    @test result.status.complete
    @test length(result.classes) == 11
    @test all(==(4), subgroup_index.(result.classes))

    class = result.classes[1]
    problem_six = SearchProblem(
        presentation,
        4;
        excluded_words=torsion,
    )
    @test ThreadedLowIndex.number_of_generators(class) == 6
    @test verify_generator_permutation_action(class, problem_six)
    @test length(generator_permutation_vectors(class)) == 6

    raw_words = schreier_generators(class)
    short_words = purejulia_shortgens(presentation, class)
    @test !isempty(raw_words)
    @test !isempty(short_words)
    @test all(
        trace_complete_word(class.table, 1, word) == 1
        for word in short_words
    )
    @test all(word -> word_to_string(word, names) isa String, short_words)
    formatting_word = [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3]
    formatting_names = ["g1", "g3", "g4"]
    @test word_to_string(formatting_word, formatting_names) ==
          "(g4*g1)^2*g3*g4*(g3^-1*g1^-1)^2*g4^-1"
    @test word_to_string(formatting_word, formatting_names; compact=false) ==
          "g4*g1*g4*g1*g3*g4*g3^-1*g1^-1*g3^-1*g1^-1*g4^-1"

    problem = SearchProblem(c2, 2; exact_index=2)
    table = Int32[2 2; 1 1]
    report = validate_complete_table(table, problem; require_standard=true)
    @test report.valid
    @test report.reason == :valid
    @test trace_complete_word(table, 1, [1, 1]) == 1
    @test standardize_from_base(table, 2) == table
    @test serialize_table_row_major(table) == Int32[2, 2, 1, 1]
    @test canonical_conjugacy_key(table).data == Int32[2, 2, 1, 1]
    @test lexless([1, 2], [1, 3])

    state = SearchState(2, 1)
    @test create_and_assign!(state, 1, 1, 2) == AssignmentApplied
    @test lookup(state, 1, 1) == 2
    @test lookup(state, 2, -1) == 1
    scan = scan_equation(state, 1, [1, 1], 1)
    @test scan.status == EquationForced
    @test (scan.row, scan.letter, scan.target) == (2, 1, 1)

    trail_state = SearchState(3, 1)
    trail = Trail()
    marker = mark_trail(trail_state, trail)
    @test create_and_assign!(trail_state, trail, 1, 1, 3) == AssignmentApplied
    rollback!(trail_state, trail, marker)
    @test trail_state.nrows == 1
    @test isempty(trail)

    checkpoint = create_search_checkpoint(c2, 2; seed_target=2)
    io = IOBuffer()
    write_search_checkpoint(io, checkpoint)
    seekstart(io)
    restored = read_search_checkpoint(io)
    final_result = resume_search(restored)
    @test final_result.status.complete
    @test subgroup_index.(final_result.classes) == [1, 2]

    @test inverse_letter(1) == -1
    @test inverse_word([1, 2, -1]) == [1, -2, -1]
    @test free_reduce([1, 2, -2, -1]) == Int[]
    @test multiply_words([1, 2], [-2, 1]) == [1, 1]
    @test validate_word([1, -1], 1) === nothing
end

@testset "USAGE_ZH Oscar examples" begin
    free = free_group(:a, :b, :c, :d, :e, :f)
    a, b, c, d, e, f = gens(free)
    group, projection = quo(
        free,
        [
            a^2,
            f^2,
            e^2,
            b^-1 * f^-1 * a^-1,
            c^-1 * e^-1 * b,
            d^-1 * d^-1 * c,
        ],
    )
    ga, gb, gc, gd, ge, gf = gens(group)

    result = threaded_low_index_subgroup_classes(
        group,
        4;
        excluded=[ga, ge, gf],
        ntasks=min(4, Threads.nthreads(:default)),
        backend=:trail,
    )
    alias_result = low_index_table_classes(
        group,
        4;
        excluded=[ga, ge, gf],
        ntasks=1,
    )
    @test result.status.complete
    @test length(result.classes) == 11
    @test getfield.(result.classes, :canonical_key) ==
          getfield.(alias_result.classes, :canonical_key)

    pure_presentation = presentation_data(group)
    @test pure_presentation.ngens == 6
    word = word_from_oscar_element(group, ga * gb^-1)
    @test word_to_oscar_element(group, word) == ga * gb^-1
    @test word_from_oscar_element(group, projection(a * b^-1)) == word

    subgroup, embedding = to_oscar_subgroup(group, result.classes[1])
    raw_generators = gens(subgroup)
    @test !isempty(raw_generators)
    @test Oscar.parent(embedding(raw_generators[1])) === group

    short_generators = shortgens(subgroup)
    @test !isempty(short_generators)
    @test all(x -> Oscar.parent(x) == group, short_generators)
end
