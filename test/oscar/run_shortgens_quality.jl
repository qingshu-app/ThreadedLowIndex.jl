using Test
using Oscar
using ThreadedLowIndex

const TEST_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(TEST_ROOT, "gap_oracle", "GapOracle.jl"))
include(joinpath(TEST_ROOT, "gap_oracle", "GapGeneratorOracle.jl"))

using .GapOracle
using .GapGeneratorOracle

function build_quality_problem()
    free = free_group(:a, :b, :c, :d, :e, :f)
    a, b, c, d, e, f = gens(free)
    group, _ = quo(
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
    ga, _, _, _, ge, gf = gens(group)
    return group, [ga, ge, gf]
end

function word_metrics(words)
    lengths = length.(words)
    return (
        count=length(words),
        total=sum(lengths),
        maximum=maximum(lengths; init=0),
    )
end

function sanitize_field(value)
    return replace(string(value), '\t' => ' ', '\n' => ' ')
end

function write_rows(path, rows)
    open(path, "w") do io
        println(
            io,
            join(
                (
                    "bound",
                    "subgroup_index",
                    "gap_position_at_index",
                    "julia_position",
                    "gap_generator_count",
                    "short_generator_count",
                    "gap_total_length",
                    "short_total_length",
                    "gap_max_length",
                    "short_max_length",
                    "count_not_worse",
                    "total_not_worse",
                    "max_not_worse",
                    "all_not_worse",
                    "gap_equals_julia",
                    "short_equals_julia",
                    "gap_words",
                    "short_words",
                    "short_seconds",
                ),
                '\t',
            ),
        )
        for row in rows
            println(
                io,
                join(
                    (
                        row.bound,
                        row.subgroup_index,
                        row.gap_position,
                        row.julia_position,
                        row.gap.count,
                        row.short.count,
                        row.gap.total,
                        row.short.total,
                        row.gap.maximum,
                        row.short.maximum,
                        row.short.count <= row.gap.count,
                        row.short.total <= row.gap.total,
                        row.short.maximum <= row.gap.maximum,
                        row.all_not_worse,
                        row.gap_equals_julia,
                        row.short_equals_julia,
                        sanitize_field(row.gap_words),
                        sanitize_field(row.short_words),
                        row.short_seconds,
                    ),
                    '\t',
                ),
            )
        end
    end
end

function write_summary(path, bound, ntasks, rows, search_seconds)
    case_count = length(rows)
    count_not_worse = count(row -> row.short.count <= row.gap.count, rows)
    total_not_worse = count(row -> row.short.total <= row.gap.total, rows)
    max_not_worse = count(row -> row.short.maximum <= row.gap.maximum, rows)
    all_not_worse = count(row -> row.all_not_worse, rows)
    strictly_better_total = count(row -> row.short.total < row.gap.total, rows)
    equal_total = count(row -> row.short.total == row.gap.total, rows)
    total_gap_length = sum(row -> row.gap.total, rows)
    total_short_length = sum(row -> row.short.total, rows)
    short_seconds = sum(row -> row.short_seconds, rows)

    open(path, "w") do io
        println(io, "# shortgens quality through index $bound")
        println(io)
        println(io, "- Julia threads: $(Threads.nthreads())")
        println(io, "- Julia search tasks: $ntasks")
        println(io, "- Classes: $case_count")
        println(io, "- Search seconds: $search_seconds")
        println(io, "- shortgens seconds: $short_seconds")
        println(io, "- GAP subgroups equal Julia subgroups: $(count(row -> row.gap_equals_julia, rows))/$case_count")
        println(io, "- shortgens subgroups equal Julia subgroups: $(count(row -> row.short_equals_julia, rows))/$case_count")
        println(io, "- Generator count no worse than GAP: $count_not_worse/$case_count")
        println(io, "- Total ambient word length no worse than GAP: $total_not_worse/$case_count")
        println(io, "- Maximum ambient word length no worse than GAP: $max_not_worse/$case_count")
        println(io, "- All three quality measures no worse: $all_not_worse/$case_count")
        println(io, "- Strictly better total length: $strictly_better_total/$case_count")
        println(io, "- Equal total length: $equal_total/$case_count")
        println(io, "- Aggregate GAP total word length: $total_gap_length")
        println(io, "- Aggregate shortgens total word length: $total_short_length")
    end
end

function run_quality(bound::Int)
    bound in (4, 8) || error("bound must be 4 or 8")
    ntasks = bound == 8 ? 10 : 4
    Threads.nthreads() >= 4 || error("run with at least four Julia threads")
    group, excluded = build_quality_problem()
    presentation = presentation_data(group)
    problem = SearchProblem(
        presentation,
        bound;
        excluded_words=[[1], [5], [6]],
    )

    result = nothing
    search_seconds = @elapsed result = threaded_low_index_subgroup_classes(
        group,
        bound;
        excluded=excluded,
        ntasks=ntasks,
    )
    result.status.complete || error("Julia search was incomplete")

    gap_tables = gap_oracle(problem)
    gap_generators = gap_generator_oracle(problem)
    key_to_julia = Dict(
        class.canonical_key => position
        for (position, class) in enumerate(result.classes)
    )
    records_by_index = Dict{Int,Vector{GapGeneratorRecord}}()
    for record in gap_generators.records
        push!(get!(records_by_index, record.index, GapGeneratorRecord[]), record)
    end

    rows = NamedTuple[]
    for subgroup_index_value in sort(collect(keys(gap_tables.tables_by_index)))
        tables = gap_tables.tables_by_index[subgroup_index_value]
        records = get(records_by_index, subgroup_index_value, GapGeneratorRecord[])
        length(tables) == length(records) ||
            error("GAP table/generator count mismatch at index $subgroup_index_value")
        for gap_position in eachindex(tables)
            key = canonical_conjugacy_key(tables[gap_position])
            julia_position = get(key_to_julia, key, nothing)
            julia_position === nothing &&
                error("GAP class has no Julia canonical-key match")
            class = result.classes[julia_position]
            subgroup, _ = to_oscar_subgroup(group, class)

            gap_words = records[gap_position].generators
            gap_elements = [
                word_to_oscar_element(group, word) for word in gap_words
            ]
            gap_subgroup, _ = sub(group, gap_elements; check=false)

            short_elements = nothing
            short_seconds = @elapsed short_elements = shortgens(subgroup)
            short_subgroup, _ = sub(group, short_elements; check=false)
            short_words = [Int.(letters(element)) for element in short_elements]
            gap_metric = word_metrics(gap_words)
            short_metric = word_metrics(short_words)
            gap_equals_julia = gap_subgroup == subgroup
            short_equals_julia = short_subgroup == subgroup
            all_not_worse = short_metric.count <= gap_metric.count &&
                            short_metric.total <= gap_metric.total &&
                            short_metric.maximum <= gap_metric.maximum

            push!(
                rows,
                (
                    bound=bound,
                    subgroup_index=subgroup_index_value,
                    gap_position=gap_position,
                    julia_position=julia_position,
                    gap=gap_metric,
                    short=short_metric,
                    all_not_worse=all_not_worse,
                    gap_equals_julia=gap_equals_julia,
                    short_equals_julia=short_equals_julia,
                    gap_words=gap_words,
                    short_words=short_words,
                    short_seconds=short_seconds,
                ),
            )
            length(rows) % 25 == 0 &&
                println("PROGRESS bound=$bound completed=$(length(rows))")
        end
    end

    @testset "shortgens quality correctness through index $bound" begin
        @test length(rows) == length(result.classes)
        @test all(row -> row.gap_equals_julia, rows)
        @test all(row -> row.short_equals_julia, rows)
    end

    stem = "shortgens_quality_bound$bound"
    results_path = joinpath(@__DIR__, stem * ".tsv")
    summary_path = joinpath(@__DIR__, stem * "_summary.md")
    write_rows(results_path, rows)
    write_summary(summary_path, bound, ntasks, rows, search_seconds)
    println("RESULTS=$results_path")
    println("SUMMARY=$summary_path")
end

bound = isempty(ARGS) ? 4 : parse(Int, only(ARGS))
run_quality(bound)
