struct FreshPresentationCase
    id::Int
    name::String
    family::Symbol
    presentation::PresentationData
    expected_order::Union{Nothing,Int}
    max_index::Int
    high_bound::Bool
end

_fresh_power(generator::Int, exponent::Int) = fill(generator, exponent)
_fresh_commutator(left::Int, right::Int) = [left, right, -left, -right]

function _fresh_presentation_signature(presentation::PresentationData)
    return (
        presentation.ngens,
        Tuple(Tuple(word) for word in presentation.relators),
    )
end

function _fresh_case(
    id,
    name,
    family,
    ngens,
    relators,
    names,
    expected_order,
    max_index;
    high=false,
)
    return FreshPresentationCase(
        id,
        name,
        family,
        PresentationData(ngens, relators, names),
        expected_order,
        max_index,
        high,
    )
end

function _fresh_cyclic_case(id, order)
    return _fresh_case(
        id,
        "fresh_C$order",
        :large_cyclic,
        1,
        [_fresh_power(1, order)],
        ["a"],
        order,
        4,
    )
end

function _fresh_dihedral_case(id, rotation_order)
    return _fresh_case(
        id,
        "fresh_D$(2 * rotation_order)",
        :large_dihedral,
        2,
        [
            _fresh_power(1, rotation_order),
            _fresh_power(2, 2),
            [2, 1, 2, 1],
        ],
        ["r", "s"],
        2 * rotation_order,
        4,
    )
end

function _fresh_abelian2_case(id, first_order, second_order)
    return _fresh_case(
        id,
        "fresh_C$(first_order)xC$(second_order)",
        :mixed_abelian_rank2,
        2,
        [
            _fresh_power(1, first_order),
            _fresh_power(2, second_order),
            _fresh_commutator(1, 2),
        ],
        ["a", "b"],
        first_order * second_order,
        4,
    )
end

function _fresh_abelian4_case(id, fourth_order)
    orders = (2, 2, 3, fourth_order)
    relators = Word[
        _fresh_power(generator, orders[generator]) for generator in 1:4
    ]
    for left in 1:3
        for right in (left + 1):4
            push!(relators, _fresh_commutator(left, right))
        end
    end
    return _fresh_case(
        id,
        "fresh_C2xC2xC3xC$fourth_order",
        :abelian_rank4,
        4,
        relators,
        ["a", "b", "c", "d"],
        prod(orders),
        4,
    )
end

function _fresh_dicyclic_case(id, parameter)
    return _fresh_case(
        id,
        "fresh_Dic$(4 * parameter)",
        :odd_parameter_dicyclic,
        2,
        [
            _fresh_power(1, 2 * parameter),
            vcat(_fresh_power(2, 2), _fresh_power(-1, parameter)),
            [-2, 1, 2, 1],
        ],
        ["a", "b"],
        4 * parameter,
        4,
    )
end

function _fresh_dihedral_times_c3_case(id, rotation_order)
    return _fresh_case(
        id,
        "fresh_D$(2 * rotation_order)xC3",
        :dihedral_times_c3,
        3,
        [
            _fresh_power(1, rotation_order),
            _fresh_power(2, 2),
            [2, 1, 2, 1],
            _fresh_power(3, 3),
            _fresh_commutator(1, 3),
            _fresh_commutator(2, 3),
        ],
        ["r", "s", "c"],
        6 * rotation_order,
        4,
    )
end

function _fresh_generalized_dihedral_case(id, first_order, second_order)
    return _fresh_case(
        id,
        "fresh_Dih_C$(first_order)xC$(second_order)",
        :generalized_dihedral_rank2,
        3,
        [
            _fresh_power(1, first_order),
            _fresh_power(2, second_order),
            _fresh_commutator(1, 2),
            _fresh_power(3, 2),
            [3, 1, 3, 1],
            [3, 2, 3, 2],
        ],
        ["a", "b", "t"],
        2 * first_order * second_order,
        4,
    )
end

function _fresh_triangle_times_cyclic_case(id, product_order, cyclic_order)
    triangle_order = product_order == 3 ? 12 : product_order == 4 ? 24 : 60
    return _fresh_case(
        id,
        "fresh_triangle_2_3_$(product_order)xC$cyclic_order",
        :spherical_triangle_times_cyclic,
        3,
        [
            _fresh_power(1, 2),
            _fresh_power(2, 3),
            repeat([1, 2], product_order),
            _fresh_power(3, cyclic_order),
            _fresh_commutator(1, 3),
            _fresh_commutator(2, 3),
        ],
        ["a", "b", "c"],
        triangle_order * cyclic_order,
        4,
    )
end

function _fresh_heisenberg3_times_cyclic_case(id, cyclic_order)
    return _fresh_case(
        id,
        "fresh_Heisenberg3xC$cyclic_order",
        :heisenberg3_times_cyclic,
        4,
        [
            _fresh_power(1, 3),
            _fresh_power(2, 3),
            _fresh_power(3, 3),
            vcat(_fresh_commutator(1, 2), [-3]),
            _fresh_commutator(1, 3),
            _fresh_commutator(2, 3),
            _fresh_power(4, cyclic_order),
            _fresh_commutator(1, 4),
            _fresh_commutator(2, 4),
            _fresh_commutator(3, 4),
        ],
        ["x", "y", "z", "c"],
        27 * cyclic_order,
        4,
    )
end

function _fresh_high_cases(first_id::Int)
    specifications = [
        (
            "fresh_infinite_cyclic_high",
            :infinite_cyclic,
            1,
            Word[],
            ["a"],
            30,
        ),
        (
            "fresh_free_abelian_rank2_high",
            :free_abelian_rank2,
            2,
            Word[_fresh_commutator(1, 2)],
            ["a", "b"],
            24,
        ),
        (
            "fresh_free_abelian_rank3_high",
            :free_abelian_rank3,
            3,
            Word[
                _fresh_commutator(1, 2),
                _fresh_commutator(1, 3),
                _fresh_commutator(2, 3),
            ],
            ["a", "b", "c"],
            15,
        ),
        (
            "fresh_klein_bottle_high",
            :klein_bottle,
            2,
            Word[[1, 2, -1, 2]],
            ["a", "b"],
            24,
        ),
        (
            "fresh_BS_1_2_high",
            :baumslag_solitar,
            2,
            Word[vcat([-2, 1, 2], _fresh_power(-1, 2))],
            ["a", "t"],
            18,
        ),
        (
            "fresh_BS_1_3_high",
            :baumslag_solitar,
            2,
            Word[vcat([-2, 1, 2], _fresh_power(-1, 3))],
            ["a", "t"],
            15,
        ),
        (
            "fresh_torus_knot_2_3_high",
            :torus_knot,
            2,
            Word[vcat(_fresh_power(1, 2), _fresh_power(-2, 3))],
            ["a", "b"],
            20,
        ),
        (
            "fresh_torus_knot_2_5_high",
            :torus_knot,
            2,
            Word[vcat(_fresh_power(1, 2), _fresh_power(-2, 5))],
            ["a", "b"],
            15,
        ),
        (
            "fresh_Z_times_C6_high",
            :cyclic_by_infinite,
            2,
            Word[_fresh_power(2, 6), _fresh_commutator(1, 2)],
            ["t", "c"],
            30,
        ),
        (
            "fresh_rank2_inversion_mapping_torus_high",
            :abelian_mapping_torus,
            3,
            Word[
                _fresh_commutator(1, 2),
                [-3, 1, 3, 1],
                [-3, 2, 3, 2],
            ],
            ["a", "b", "t"],
            15,
        ),
    ]

    cases = FreshPresentationCase[]
    for (offset, specification) in enumerate(specifications)
        name, family, ngens, relators, names, max_index = specification
        push!(
            cases,
            _fresh_case(
                first_id + offset - 1,
                name,
                family,
                ngens,
                relators,
                names,
                nothing,
                max_index;
                high=true,
            ),
        )
    end
    return cases
end

function fresh_presentation_corpus_100()::Vector{FreshPresentationCase}
    cases = FreshPresentationCase[]
    next_id() = length(cases) + 1

    for offset in 0:9
        push!(cases, _fresh_cyclic_case(next_id(), 192 + 12 * offset))
    end
    for offset in 0:9
        push!(cases, _fresh_dihedral_case(next_id(), 66 + 2 * offset))
    end
    for offset in 0:9
        push!(
            cases,
            _fresh_abelian2_case(
                next_id(),
                72 + 6 * offset,
                80 + 10 * offset,
            ),
        )
    end
    for offset in 0:9
        push!(cases, _fresh_abelian4_case(next_id(), 12 + 6 * offset))
    end
    for offset in 0:9
        push!(cases, _fresh_dicyclic_case(next_id(), 5 + 2 * offset))
    end
    for offset in 0:9
        push!(
            cases,
            _fresh_dihedral_times_c3_case(next_id(), 67 + 2 * offset),
        )
    end
    for offset in 0:9
        push!(
            cases,
            _fresh_generalized_dihedral_case(
                next_id(),
                8 + 2 * offset,
                14 + 2 * offset,
            ),
        )
    end
    for offset in 0:9
        push!(
            cases,
            _fresh_triangle_times_cyclic_case(
                next_id(),
                3 + offset % 3,
                66 + 6 * offset,
            ),
        )
    end
    for offset in 0:9
        push!(
            cases,
            _fresh_heisenberg3_times_cyclic_case(
                next_id(),
                10 + 2 * offset,
            ),
        )
    end
    append!(cases, _fresh_high_cases(next_id()))

    length(cases) == 100 || error("fresh corpus must contain exactly 100 cases")
    count(case -> case.high_bound, cases) == 10 ||
        error("fresh corpus must contain exactly 10 high-bound cases")
    all(case -> 15 <= case.max_index <= 30, filter(case -> case.high_bound, cases)) ||
        error("every fresh high-bound case must use a bound from 15 through 30")
    all(case -> case.max_index < 15, filter(case -> !case.high_bound, cases)) ||
        error("regular fresh cases must use bounds below 15")
    length(unique(case.id for case in cases)) == 100 ||
        error("fresh case ids must be unique")
    length(unique(case.name for case in cases)) == 100 ||
        error("fresh case names must be unique")
    signatures = [_fresh_presentation_signature(case.presentation) for case in cases]
    length(unique(signatures)) == 100 ||
        error("fresh corpus presentations must be pairwise distinct")
    length(unique(case.family for case in cases)) >= 15 ||
        error("fresh corpus must span at least 15 presentation families")
    return cases
end
