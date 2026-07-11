function stage17_signature(result::LowIndexSearchResult)
    return [
        (
            class.canonical_key,
            Tuple(serialize_table_row_major(class.table)),
        ) for class in result.classes
    ]
end

function stage17_deterministic_stats(stats::LowIndexStats)
    return Tuple(
        getfield(stats, field) for field in fieldnames(LowIndexStats)
        if field !== :elapsed_seconds &&
           field !== :seed_count &&
           field !== :worker_tasks
    )
end

@testset "Stage 17 streaming, cancellation, and resumable checkpoints" begin
    @testset "limit validation and terminal status" begin
        @test SearchLimits(max_time=0).max_time == 0.0
        @test SearchLimits(max_time=1 // 4).max_time == 0.25
        @test_throws ArgumentError SearchLimits(max_time=-0.1)
        @test_throws ArgumentError SearchLimits(max_time=Inf)
        @test_throws ArgumentError SearchLimits(max_time=true)
        @test !SearchStatus(false, :checkpointed).complete

        presentation = PresentationData(2, [], ["a", "b"])
        no_time = low_index_table_classes(
            presentation,
            5;
            ntasks=1,
            limits=SearchLimits(max_time=0),
        )
        @test no_time.status == SearchStatus(false, :time_limit)
        @test no_time.stats.nodes_visited == 0
        @test isempty(no_time.classes)

        no_classes = low_index_table_classes(
            presentation,
            5;
            ntasks=1,
            limits=SearchLimits(max_classes=0),
        )
        @test no_classes.status == SearchStatus(false, :class_limit)
        @test no_classes.stats.nodes_visited == 0
        @test isempty(no_classes.classes)

        one_class = low_index_table_classes(
            presentation,
            5;
            ntasks=1,
            limits=SearchLimits(max_classes=1),
        )
        @test one_class.status == SearchStatus(false, :class_limit)
        @test length(one_class.classes) == 1
        @test one_class.stats.conjugacy_classes_found == 1

        @test_throws ArgumentError low_index_table_classes(
            presentation,
            5;
            ntasks=2,
            limits=SearchLimits(max_time=1),
        )
    end

    @testset "thread-safe cooperative cancellation" begin
        token = SearchCancellationToken()
        @test !is_cancelled(token)
        @test fetch(Threads.@spawn cancel!(token)) === token
        @test is_cancelled(token)

        presentation = PresentationData(2, [], ["a", "b"])
        cancelled = low_index_table_classes(
            presentation,
            5;
            ntasks=1,
            cancellation_token=token,
        )
        @test cancelled.status == SearchStatus(false, :cancelled)
        @test cancelled.stats.nodes_visited == 0
        @test isempty(cancelled.classes)

        callback_token = SearchCancellationToken()
        emitted = LowIndexTableClass[]
        callback_cancelled = low_index_table_classes(
            presentation,
            5;
            ntasks=1,
            cancellation_token=callback_token,
            on_class=class -> begin
                push!(emitted, class)
                cancel!(callback_token)
            end,
        )
        @test callback_cancelled.status == SearchStatus(false, :cancelled)
        @test length(emitted) == length(callback_cancelled.classes) == 1
        @test emitted[1].canonical_key ==
              callback_cancelled.classes[1].canonical_key

        @test_throws ArgumentError low_index_table_classes(
            presentation,
            5;
            ntasks=2,
            cancellation_token=SearchCancellationToken(),
        )
    end

    @testset "stream callback ownership and result iteration" begin
        presentation = PresentationData(1, [], ["a"])
        emitted = LowIndexTableClass[]
        result = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            on_class=class -> begin
                push!(emitted, class)
                class.table[1, 1] = 0
            end,
        )
        @test result.status.complete
        @test length(emitted) == length(result.classes)
        @test all(class.table[1, 1] == 0 for class in emitted)
        @test all(class.table[1, 1] != 0 for class in result.classes)
        @test collect(result) == result.classes
        @test eltype(typeof(result)) == LowIndexTableClass
        @test length(result) == length(result.classes)
        @test_throws ArgumentError low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            on_class=1,
        )
    end

    @testset "checkpoint pause, stable round-trip, and resume" begin
        presentation = PresentationData(2, [], ["a", "b"])
        direct = low_index_table_classes(
            presentation,
            4;
            ntasks=1,
            backend=:trail,
        )
        checkpoint = create_search_checkpoint(
            presentation,
            4;
            seed_target=8,
        )
        @test checkpoint.metadata.format_version == CHECKPOINT_FORMAT_VERSION == 1
        @test checkpoint.metadata.total_seeds == length(checkpoint.pending_seeds)
        @test checkpoint.metadata.completed_seeds == 0
        @test checkpoint.metadata.total_seeds >= 2

        partial = resume_search(
            checkpoint;
            max_seeds=1,
            backend=:trail,
        )
        @test partial.status == SearchStatus(false, :checkpointed)
        @test checkpoint.metadata.completed_seeds == 1
        @test length(checkpoint.pending_seeds) ==
              checkpoint.metadata.total_seeds - 1

        io = IOBuffer()
        @test write_search_checkpoint(io, checkpoint) === io
        bytes = take!(io)
        @test bytes[1:8] == collect(codeunits("TLIXCP1\n"))
        restored = read_search_checkpoint(IOBuffer(bytes))
        @test restored.metadata == checkpoint.metadata
        @test restored.incremental == checkpoint.incremental
        @test stage17_signature(checkpoint_result(restored)) ==
              stage17_signature(partial)

        second_io = IOBuffer()
        write_search_checkpoint(second_io, restored)
        @test take!(second_io) == bytes

        mktemp() do path, file
            close(file)
            @test write_search_checkpoint(path, restored) == path
            file_restored = read_search_checkpoint(path)
            @test file_restored.metadata == restored.metadata
            @test stage17_signature(checkpoint_result(file_restored)) ==
                  stage17_signature(checkpoint_result(restored))
        end

        @test_throws ArgumentError advance_search_checkpoint!(
            restored;
            max_seeds=-1,
        )

        resumed = resume_search(restored; backend=:trail)
        @test resumed.status == SearchStatus(true, :completed)
        @test isempty(restored.pending_seeds)
        @test restored.metadata.completed_seeds ==
              restored.metadata.total_seeds
        @test stage17_signature(resumed) == stage17_signature(direct)
        @test stage17_deterministic_stats(resumed.stats) ==
              stage17_deterministic_stats(direct.stats)
        @test resumed.stats.seed_count == checkpoint.metadata.total_seeds
        @test direct.stats.seed_count == 1

        @test_throws ArgumentError read_search_checkpoint(
            IOBuffer(vcat(UInt8[0x00], bytes[2:end])),
        )
        @test_throws ArgumentError read_search_checkpoint(
            IOBuffer(vcat(bytes, UInt8[0x00])),
        )
        wrong_version = copy(bytes)
        wrong_version[9] = 0x02
        @test_throws ArgumentError read_search_checkpoint(IOBuffer(wrong_version))
    end

    @testset "checkpoint backends, reference mode, and constraints agree" begin
        presentation = PresentationData(2, [], ["a", "b"])
        required = [[1, 2, -1, -2]]
        excluded = [[1]]
        direct_reference = low_index_table_classes(
            presentation,
            4;
            exact_index=4,
            required_words=required,
            excluded_words=excluded,
            ntasks=1,
            backend=:copy,
            incremental=false,
        )

        copy_checkpoint = create_search_checkpoint(
            presentation,
            4;
            exact_index=4,
            required_words=required,
            excluded_words=excluded,
            seed_target=4,
            incremental=false,
        )
        copy_result = resume_search(copy_checkpoint; backend=:copy)

        trail_checkpoint = create_search_checkpoint(
            presentation,
            4;
            exact_index=4,
            required_words=required,
            excluded_words=excluded,
            seed_target=4,
            incremental=false,
        )
        trail_result = resume_search(trail_checkpoint; backend=:trail)

        @test stage17_signature(copy_result) ==
              stage17_signature(trail_result) ==
              stage17_signature(direct_reference)
        @test all(result.status.complete for result in (copy_result, trail_result))

        impossible = create_search_checkpoint(
            PresentationData(1, [], ["a"]),
            2;
            excluded_words=[Int[]],
            seed_target=2,
        )
        @test isempty(impossible.pending_seeds)
        impossible_result = checkpoint_result(impossible)
        @test impossible_result.status.complete
        @test isempty(impossible_result.classes)
    end
end
