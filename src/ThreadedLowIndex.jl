"""
    ThreadedLowIndex

Pure Julia package namespace for the independently implemented
ThreadedLowIndex.jl project.

The package currently provides signed-integer word operations, validated
presentation/problem containers, partial coset-table primitives, reference and
incremental equation propagation, independent complete-table validation, serial search,
complete-result conjugacy classification, Schreier generator recovery, and
pure Julia generator-permutation output. The public entry point returns
deterministically ordered classes together with immutable statistics and an
explicit completion status. Stage 14 adds deterministic seed-based task
parallelism with task-owned state, collectors, and statistics; the serial path
remains available. Stage 15 adds a task-owned trail/rollback backend that
reuses state within DFS subtrees while retaining the copy-state backend as the
correctness reference. Stage 16 adds task-owned worklist propagation,
generator-occurrence indexing, safe partial excluded-word rejection, and a
full-rescan regression switch. Stage 17 adds deterministic serial class/time
limits, cooperative cancellation, owned class callbacks, iterable results,
and versioned seed-frontier checkpoints without enabling unproved partial
conjugacy pruning.
"""
module ThreadedLowIndex

"""
    presentation_data(group)

Convert a supported external finitely presented group into an independent
`PresentationData`. Concrete methods are supplied by optional package
extensions; the pure Julia core deliberately provides no fallback method.
"""
function presentation_data end

"""
    word_from_oscar_element(group, element)

Convert a supported group element into a copied signed-integer `Word`.
Extension methods must require `element` to have exactly `group` as its parent,
so an element from an isomorphic or same-rank group is never accepted by
accident.
"""
function word_from_oscar_element end

"""
    word_to_oscar_element(group, word)

Convert a signed-integer `word` into an element of a supported external group.
Concrete methods are supplied by optional package extensions; the pure Julia
core deliberately provides no fallback method.
"""
function word_to_oscar_element end

"""
    to_oscar_subgroup(group, result)

Explicitly convert a `LowIndexTableClass` into a subgroup of a supported
external group. Conversion is an optional boundary operation and is never
performed automatically by the pure Julia search.
"""
function to_oscar_subgroup end

"""
    shortgens(group)

Return a short generating set for a supported external group. Concrete methods
are supplied by optional package extensions. For OSCAR groups, the accepted
argument follows the same one-group-object style as gens. A short set is not
necessarily a certified globally minimal set.
"""
function shortgens end

"""
    threaded_low_index_subgroup_classes(group, max_index; kwargs...)

Run the stable low-index class API for a supported external finitely presented
group. Concrete methods are supplied by optional package extensions. Despite
the boundary-oriented name, the result contains pure Julia table classes;
subgroup conversion remains explicit through [`to_oscar_subgroup`](@ref).
"""
function threaded_low_index_subgroup_classes end

include("Words.jl")
include("PresentationData.jl")
include("CosetTables.jl")
include("Trail.jl")
include("SearchProblem.jl")
include("Validation.jl")
include("Equations.jl")
include("Propagation.jl")
include("IncrementalPropagation.jl")
include("Stats.jl")
include("Canonical.jl")
include("Results.jl")
include("Schreier.jl")
include("ShortGenerators.jl")
include("Search.jl")
include("ParallelSearch.jl")
include("Checkpoints.jl")

export Letter,
       Word,
       inverse_letter,
       inverse_word,
       free_reduce,
       multiply_words,
       validate_word,
       word_to_string,
       presentation_data,
       word_from_oscar_element,
       word_to_oscar_element,
       to_oscar_subgroup,
       shortgens,
       purejulia_shortgens,
       threaded_low_index_subgroup_classes,
       PresentationData,
       Coset,
       SearchState,
       AssignmentStatus,
       AssignmentUnchanged,
       AssignmentApplied,
       AssignmentConflict,
       AssignmentIndexLimit,
       col,
       invcol,
       letter_from_col,
       lookup,
       assign_existing!,
       create_and_assign!,
       copy_state,
       UndoRecord,
       TrailMarker,
       Trail,
       mark_trail,
       rollback!,
       first_undefined,
       active_table_view,
       active_table_copy,
       SearchProblem,
       ValidationReport,
       trace_complete_word,
       validate_complete_table,
       CanonicalKey,
       standardize_from_base,
       serialize_table_row_major,
       lexless,
       canonical_conjugacy_key,
       LowIndexTableClass,
       LowIndexSearchResult,
       LowIndexStats,
       SearchStatus,
       SearchLimits,
       SearchCancellationToken,
       cancel!,
       is_cancelled,
       CHECKPOINT_FORMAT_VERSION,
       CheckpointMetadata,
       SearchCheckpoint,
       create_search_checkpoint,
       advance_search_checkpoint!,
       checkpoint_result,
       resume_search,
       write_search_checkpoint,
       read_search_checkpoint,
       low_index_table_classes,
       subgroup_index,
       number_of_generators,
       CosetTree,
       coset_tree,
       coset_representatives,
       schreier_generators,
       generator_permutation_vectors,
       verify_generator_permutation_action,
       EquationScanStatus,
       EquationSatisfied,
       EquationForced,
       EquationUnresolved,
       EquationContradiction,
       EquationScanResult,
       scan_equation,
       PropagationStats,
       propagate!,
       propagate_incremental!

end
