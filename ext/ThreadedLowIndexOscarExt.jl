module ThreadedLowIndexOscarExt

using ThreadedLowIndex
using Oscar
import ThreadedLowIndex: presentation_data,
                         low_index_table_classes,
                         shortgens,
                         threaded_low_index_subgroup_classes,
                         to_oscar_subgroup,
                         word_from_oscar_element,
                         word_to_oscar_element

"""
    presentation_data(G::Oscar.FPGroup)::PresentationData

Extract the public generators and relators of `G` into pure Julia data. The
printed generator names are retained only as display metadata.
"""
function presentation_data(G::Oscar.FPGroup)::PresentationData
    generators = Oscar.gens(G)
    relator_words = [Int.(Oscar.letters(relator)) for relator in Oscar.relators(G)]
    generator_names = string.(generators)
    return PresentationData(length(generators), relator_words, generator_names)
end

"""
    word_from_oscar_element(G::Oscar.FPGroup, elem::Oscar.FPGroupElem)::Word

Copy the signed generator letters of `elem`. Its parent must be the exact
object `G`; in particular, an element of a free group must first be mapped
through the homomorphism returned by `quo` before it can be used with the
quotient.
"""
function word_from_oscar_element(
    G::Oscar.FPGroup,
    elem::Oscar.FPGroupElem,
)::Word
    Oscar.parent(elem) === G || throw(
        ArgumentError(
            "element parent must be identical to the supplied finitely presented group",
        ),
    )

    word = Int.(Oscar.letters(elem))
    validate_word(word, length(Oscar.gens(G)))
    return word
end

function _constraint_words_from_oscar(
    G::Oscar.FPGroup,
    elements,
    kind::Symbol,
)::Vector{Word}
    elements isa AbstractVector ||
        throw(ArgumentError("$kind constraints must be an AbstractVector"))
    words = Word[]
    sizehint!(words, length(elements))
    for (index, element) in enumerate(elements)
        element isa Oscar.FPGroupElem || throw(
            ArgumentError("$kind constraint $index must be an OSCAR FPGroupElem"),
        )
        push!(words, word_from_oscar_element(G, element))
    end
    return words
end

"""
    low_index_table_classes(G::Oscar.FPGroup, max_index; kwargs...)

Convert OSCAR element constraints with strict parent identity checks, run the
pure Julia search, and return a `LowIndexSearchResult`. No OSCAR object is
retained by the search, its seeds, its workers, or returned table classes.
`backend=:trail` is the default; `backend=:copy` retains the state-copy
reference path, and `incremental=false` retains full-rescan propagation.
"""
function low_index_table_classes(
    G::Oscar.FPGroup,
    max_index::Integer;
    exact_index=nothing,
    required=Oscar.FPGroupElem[],
    excluded=Oscar.FPGroupElem[],
      ntasks::Integer=Threads.nthreads(:default),
      backend=:trail,
      incremental::Bool=true,
      verify_results::Bool=true,
      limits::SearchLimits=SearchLimits(),
      cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
      on_class=nothing,
)::LowIndexSearchResult
    required_words = _constraint_words_from_oscar(G, required, :required)
    excluded_words = _constraint_words_from_oscar(G, excluded, :excluded)
    return ThreadedLowIndex.low_index_table_classes(
        presentation_data(G),
        max_index;
        exact_index=exact_index,
        required_words=required_words,
        excluded_words=excluded_words,
          ntasks=ntasks,
          backend=backend,
          incremental=incremental,
          verify_results=verify_results,
          limits=limits,
          cancellation_token=cancellation_token,
          on_class=on_class,
    )
end

"""
    threaded_low_index_subgroup_classes(G::Oscar.FPGroup, max_index; kwargs...)

Run the stable stage-17 public API for `G`. The returned
`LowIndexSearchResult` contains pure Julia table classes; call
`to_oscar_subgroup(G, class)` explicitly for any class that should be converted
to an OSCAR subgroup.
"""
function threaded_low_index_subgroup_classes(
    G::Oscar.FPGroup,
    max_index::Integer;
    exact_index=nothing,
    required=Oscar.FPGroupElem[],
    excluded=Oscar.FPGroupElem[],
      ntasks::Integer=Threads.nthreads(:default),
      backend=:trail,
      incremental::Bool=true,
      verify_results::Bool=true,
      limits::SearchLimits=SearchLimits(),
      cancellation_token::Union{Nothing,SearchCancellationToken}=nothing,
      on_class=nothing,
)::LowIndexSearchResult
    return low_index_table_classes(
        G,
        max_index;
        exact_index=exact_index,
        required=required,
        excluded=excluded,
          ntasks=ntasks,
          backend=backend,
          incremental=incremental,
          verify_results=verify_results,
          limits=limits,
          cancellation_token=cancellation_token,
          on_class=on_class,
    )
end

"""
    word_to_oscar_element(G::Oscar.FPGroup, word)::Oscar.FPGroupElem

Map a signed-integer word to `G` using OSCAR's public integer-word interface.
The explicit identity initial value makes the empty word valid even when `G`
has no generators.
"""
function word_to_oscar_element(
    G::Oscar.FPGroup,
    word::AbstractVector{<:Integer},
)::Oscar.FPGroupElem
    generators = Oscar.gens(G)
    validate_word(word, length(generators))
    letters = Int.(word)
    return Oscar.map_word(letters, generators; init=one(G))
end

"""
    to_oscar_subgroup(G::Oscar.FPGroup, result::LowIndexTableClass)

Convert the pure Julia Schreier words of `result` into an OSCAR `SubFPGroup`
and its embedding in `G`. The conversion deliberately does not solve the
ambient word problem to remove generators that happen to represent the
identity: that test can be extremely expensive for general finitely presented
groups, and redundant identity generators do not change the subgroup. If the
Schreier list itself is empty, the trivial subgroup is constructed explicitly.
This function does not compute or verify the subgroup index automatically.
"""
function to_oscar_subgroup(
    G::Oscar.FPGroup,
    result::LowIndexTableClass,
)
    generators = Oscar.gens(G)
    result_generator_count = ThreadedLowIndex.number_of_generators(result)
    result_generator_count == length(generators) || throw(
        DimensionMismatch(
            "result has $result_generator_count generators; " *
            "the OSCAR group has $(length(generators))",
        ),
    )

    subgroup_generators = Oscar.FPGroupElem[]
    for word in ThreadedLowIndex.schreier_generators(result)
        element = word_to_oscar_element(G, word)
        push!(subgroup_generators, element)
    end

    isempty(subgroup_generators) && return Oscar.trivial_subgroup(G)
    return Oscar.sub(G, subgroup_generators; check=false)
end

"""
    shortgens(K::Oscar.SubFPGroup)

Convert K to a finitely presented group, apply OSCAR's public Tietze
simplification, map the resulting generators back through the isomorphisms,
then shorten their ambient words with invertible Nielsen transformations.
Return clean elements of the ambient finitely presented group. Unlike gens(K),
the result does not retain the raw Schreier construction list. The shortening
is heuristic and does not prove global minimality.
"""
function shortgens(K::Oscar.SubFPGroup)
    G, embedding = Oscar.full_group(K)
    subgroup_to_fp = Oscar.isomorphism(Oscar.FPGroup, K)
    fp_group = Oscar.codomain(subgroup_to_fp)
    simplified, fp_to_simplified = Oscar.simplified_fp_group(fp_group)

    generators_in_subgroup = [
        Oscar.preimage(
            subgroup_to_fp,
            Oscar.preimage(fp_to_simplified, generator),
        )
        for generator in Oscar.gens(simplified)
    ]
    mapped_generators = embedding.(generators_in_subgroup)
    ambient_words = [
        Int.(Oscar.letters(generator)) for generator in mapped_generators
    ]
    shortened_words = ThreadedLowIndex._nielsen_shorten_words(ambient_words)
    return Oscar.FPGroupElem[
        word_to_oscar_element(G, word) for word in shortened_words
    ]
end

"""
    shortgens(G::Oscar.GAPGroup)

Return OSCAR's small generating set for any other GAP-backed group.
"""
shortgens(G::Oscar.GAPGroup) = Oscar.small_generating_set(G)

shortgens(G::Oscar.FinGenAbGroup) = Oscar.small_generating_set(G)

shortgens(G::Oscar.Group) = Oscar.gens(G)

end
