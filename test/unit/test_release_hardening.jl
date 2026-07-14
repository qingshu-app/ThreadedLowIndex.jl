const RELEASE_EXPORTED_NAMES = Set(Symbol[
    :AssignmentApplied,
    :AssignmentConflict,
    :AssignmentIndexLimit,
    :AssignmentStatus,
    :AssignmentUnchanged,
    :CHECKPOINT_FORMAT_VERSION,
    :CanonicalKey,
    :CheckpointMetadata,
    :Coset,
    :CosetTree,
    :EquationContradiction,
    :EquationForced,
    :EquationSatisfied,
    :EquationScanResult,
    :EquationScanStatus,
    :EquationUnresolved,
    :Letter,
    :LowIndexSearchResult,
    :LowIndexStats,
    :LowIndexTableClass,
    :PresentationData,
    :PropagationStats,
    :SearchCancellationToken,
    :SearchCheckpoint,
    :SearchLimits,
    :SearchProblem,
    :SearchState,
    :SearchStatus,
    :ThreadedLowIndex,
    :Trail,
    :TrailMarker,
    :UndoRecord,
    :ValidationReport,
    :Word,
    :active_table_copy,
    :active_table_view,
    :advance_search_checkpoint!,
    :assign_existing!,
    :cancel!,
    :canonical_conjugacy_key,
    :checkpoint_result,
    :col,
    :copy_state,
    :coset_representatives,
    :coset_tree,
    :create_and_assign!,
    :create_search_checkpoint,
    :first_undefined,
    :free_reduce,
    :generator_permutation_vectors,
    :invcol,
    :inverse_letter,
    :inverse_word,
    :is_cancelled,
    :letter_from_col,
    :lexless,
    :lookup,
    :low_index_table_classes,
    :mark_trail,
    :multiply_words,
    :number_of_generators,
    :presentation_data,
    :propagate!,
    :propagate_incremental!,
    :read_search_checkpoint,
    :resume_search,
    :rollback!,
    :scan_equation,
    :schreier_generators,
    :serialize_table_row_major,
    :shortgens,
    :purejulia_shortgens,
    :standardize_from_base,
    :subgroup_index,
    :threaded_low_index_subgroup_classes,
    :to_oscar_subgroup,
    :trace_complete_word,
    :validate_complete_table,
    :validate_word,
    :verify_generator_permutation_action,
    :word_from_oscar_element,
    :word_to_oscar_element,
    :word_to_string,
    :write_search_checkpoint,
])

function release_captured_error(f::Function)
    try
        f()
    catch error
        return error, sprint(showerror, error)
    end
    error("expected an exception")
end

include(joinpath(PROJECT_ROOT, "examples", "basic.jl"))
include(joinpath(PROJECT_ROOT, "examples", "constraints.jl"))
include(joinpath(PROJECT_ROOT, "examples", "checkpoint.jl"))

@testset "Stage 18 release hardening" begin
    @testset "exported API snapshot and release assets" begin
        exported = Set(names(ThreadedLowIndex; all=false, imported=false))
        @test exported == RELEASE_EXPORTED_NAMES

        for path in (
            "CHANGELOG.md",
            "README.md",
            "README_ZH.md",
            "docs/API_STABILITY.md",
            "docs/KNOWN_LIMITATIONS.md",
            "docs/LICENSE_STATUS.md",
            "docs/RELEASE_CHECKLIST.md",
            "docs/CHECKPOINT_FORMAT.md",
            "docs/USAGE_ZH.md",
            "docs/USAGE_EN.md",
            ".github/workflows/ci.yml",
            "benchmark/release_baseline.jl",
            "benchmark/BASELINE.md",
            "benchmark/word_formatting_benchmark.jl",
            "benchmark/word_formatting_results.tsv",
            "benchmark/WORD_FORMATTING_REPORT.md",
            "test/large_validation/run_word_formatting_200.jl",
            "test/gap_oracle/test_gap_word_formatting.jl",
            "test/gap_oracle/word_formatting_public.g",
            "examples/basic.jl",
            "examples/constraints.jl",
            "examples/checkpoint.jl",
            "examples/oscar.jl",
        )
            @test isfile(joinpath(PROJECT_ROOT, path))
        end
        @test !isfile(joinpath(PROJECT_ROOT, "README_EN.md"))
        @test !isfile(joinpath(PROJECT_ROOT, "docs", "GITHUB_RELEASE.md"))

        project_text = read(joinpath(PROJECT_ROOT, "Project.toml"), String)
        @test occursin("version = \"0.2.0\"", project_text)
        @test occursin("Oscar = \"1.7\"", project_text)
        license_path = joinpath(PROJECT_ROOT, "LICENSE")
        @test isfile(license_path)
        license_text = read(license_path, String)
        @test startswith(license_text, "MIT License")
        @test occursin(
            "Copyright (c) 2026 ThreadedLowIndex.jl contributors",
            license_text,
        )
        @test occursin("Permission is hereby granted", license_text)
        license_status = read(
            joinpath(PROJECT_ROOT, "docs", "LICENSE_STATUS.md"),
            String,
        )
        @test occursin("MIT License", license_status)
        @test occursin("SPDX short identifier `MIT`", license_status)

        english_readme = read(joinpath(PROJECT_ROOT, "README.md"), String)
        @test length(collect(eachmatch(r"(?m)^## ", english_readme))) == 3
        @test occursin("## 1. Project purpose", english_readme)
        @test occursin("## 2. Installation and use", english_readme)
        @test occursin(
            "## 3. AI development and correctness warning",
            english_readme,
        )
        @test occursin(
            "This project was developed entirely with ChatGPT/Codex",
            english_readme,
        )

        chinese_readme = read(joinpath(PROJECT_ROOT, "README_ZH.md"), String)
        @test length(collect(eachmatch(r"(?m)^## ", chinese_readme))) == 3
        @test occursin("## 1. 项目目的", chinese_readme)
        @test occursin("## 2. 安装与使用", chinese_readme)
        @test occursin("## 3. AI 开发与正确性警告", chinese_readme)
        @test occursin("本项目完全使用 ChatGPT/Codex 开发", chinese_readme)

        for link in (
            "README.md",
            "docs/USAGE_ZH.md",
            "docs/USAGE_EN.md",
            "README_ZH.md",
        )
            @test occursin("]($link)", english_readme)
            @test occursin("]($link)", chinese_readme)
        end

        chinese_manual = read(
            joinpath(PROJECT_ROOT, "docs", "USAGE_ZH.md"),
            String,
        )
        english_manual = read(
            joinpath(PROJECT_ROOT, "docs", "USAGE_EN.md"),
            String,
        )
        heading_numbers(text) = [
            match.captures[1]
            for match in eachmatch(
                r"(?m)^#{2,3}\s+(\d+(?:\.\d+)?)\b",
                text,
            )
        ]
        @test heading_numbers(chinese_manual) == heading_numbers(english_manual)

        fenced_blocks(text) = [
            (match.captures[1], match.captures[2])
            for match in eachmatch(
                r"(?ms)^```([^\r\n]*)\r?\n(.*?)^```\s*$",
                text,
            )
        ]
        chinese_blocks = fenced_blocks(chinese_manual)
        english_blocks = fenced_blocks(english_manual)
        @test first.(chinese_blocks) == first.(english_blocks)
        @test [length(split(body, '\n'; keepempty=true)) for (_, body) in chinese_blocks] ==
              [length(split(body, '\n'; keepempty=true)) for (_, body) in english_blocks]

        function normalize_executable_block(body)
            normalized = String[]
            for source_line in split(body, '\n'; keepempty=true)
                startswith(lstrip(source_line), "#") && continue
                line = rstrip(replace(source_line, r"\s+#.*$" => ""))
                isempty(line) || push!(normalized, line)
            end
            return join(normalized, '\n')
        end
        chinese_executable = [
            (language, normalize_executable_block(body))
            for (language, body) in chinese_blocks
            if language == "julia" || language == "bash"
        ]
        english_executable = [
            (language, normalize_executable_block(body))
            for (language, body) in english_blocks
            if language == "julia" || language == "bash"
        ]
        @test chinese_executable == english_executable
    end

    @testset "public error messages name the invalid boundary" begin
        presentation = PresentationData(1, [], ["a"])
        _, backend_message = release_captured_error() do
            low_index_table_classes(presentation, 2; backend=:unknown)
        end
        @test occursin("backend must be :copy or :trail", backend_message)

        _, exact_message = release_captured_error() do
            SearchProblem(presentation, 2; exact_index=3)
        end
        @test occursin("exact index must lie between", exact_message)

        _, thread_message = release_captured_error() do
            low_index_table_classes(
                presentation,
                2;
                ntasks=2,
                limits=SearchLimits(max_time=1),
            )
        end
        @test occursin("require ntasks=1", thread_message)

        _, callback_message = release_captured_error() do
            low_index_table_classes(presentation, 2; ntasks=1, on_class=1)
        end
        @test occursin("on_class must be a function or nothing", callback_message)

        _, checkpoint_message = release_captured_error() do
            read_search_checkpoint(IOBuffer(UInt8[0x00, 0x01]))
        end
        @test checkpoint_message ==
              "ArgumentError: not a ThreadedLowIndex checkpoint"
    end

    @testset "deterministic examples" begin
        basic_io = IOBuffer()
        basic_result = basic_example(basic_io)
        @test String(take!(basic_io)) ==
              "complete=true\nclasses=2\nindices=[1, 2]\n"
        @test basic_result.status.complete

        constraints_io = IOBuffer()
        constraints_result = constraints_example(constraints_io)
        @test String(take!(constraints_io)) ==
              "complete=true\nclasses=1\nindices=[2]\n"
        @test constraints_result.status.complete

        checkpoint_io = IOBuffer()
        checkpoint_result_value = checkpoint_example(checkpoint_io)
        @test String(take!(checkpoint_io)) ==
              "partial_reason=checkpointed\ncomplete=true\nclasses=11\n"
        @test checkpoint_result_value.status.complete
    end
end
