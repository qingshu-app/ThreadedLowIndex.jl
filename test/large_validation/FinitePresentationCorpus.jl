struct FinitePresentationCase
    id::Int
    name::String
    family::Symbol
    presentation::PresentationData
    expected_order::Union{Nothing,Int}
    max_index::Int
    high_bound::Bool
end

_power_word(generator::Int, exponent::Int) = fill(generator, exponent)
_commutator(left::Int, right::Int) = [left, right, -left, -right]

function _cyclic_case(id, name, order, bound; high=false)
    presentation = PresentationData(1, [_power_word(1, order)], ["a"])
    return FinitePresentationCase(id, name, :cyclic, presentation, order, bound, high)
end

function _dihedral_case(id, name, rotation_order, bound; high=false)
    presentation = PresentationData(
        2,
        [
            _power_word(1, rotation_order),
            _power_word(2, 2),
            [2, 1, 2, 1],
        ],
        ["r", "s"],
    )
    return FinitePresentationCase(
        id,
        name,
        :dihedral,
        presentation,
        2 * rotation_order,
        bound,
        high,
    )
end

function _abelian2_case(id, name, first_order, second_order, bound; high=false)
    presentation = PresentationData(
        2,
        [
            _power_word(1, first_order),
            _power_word(2, second_order),
            _commutator(1, 2),
        ],
        ["a", "b"],
    )
    return FinitePresentationCase(
        id,
        name,
        :abelian_rank2,
        presentation,
        first_order * second_order,
        bound,
        high,
    )
end

function _quaternion_case(id, name, parameter, bound; high=false)
    presentation = PresentationData(
        2,
        [
            _power_word(1, 2 * parameter),
            vcat(_power_word(2, 2), _power_word(-1, parameter)),
            [-2, 1, 2, 1],
        ],
        ["a", "b"],
    )
    return FinitePresentationCase(
        id,
        name,
        :generalized_quaternion,
        presentation,
        4 * parameter,
        bound,
        high,
    )
end

function _metacyclic_case(id, name, normal_order, bound; high=false)
    presentation = PresentationData(
        2,
        [
            _power_word(1, normal_order),
            _power_word(2, 4),
            [-2, 1, 2, 1],
        ],
        ["a", "b"],
    )
    return FinitePresentationCase(
        id,
        name,
        :metacyclic_inversion,
        presentation,
        4 * normal_order,
        bound,
        high,
    )
end

function _abelian3_case(id, name, orders::NTuple{3,Int}, bound; high=false)
    presentation = PresentationData(
        3,
        [
            _power_word(1, orders[1]),
            _power_word(2, orders[2]),
            _power_word(3, orders[3]),
            _commutator(1, 2),
            _commutator(1, 3),
            _commutator(2, 3),
        ],
        ["a", "b", "c"],
    )
    return FinitePresentationCase(
        id,
        name,
        :abelian_rank3,
        presentation,
        prod(orders),
        bound,
        high,
    )
end

function _dihedral_times_c2_case(id, name, rotation_order, bound; high=false)
    presentation = PresentationData(
        3,
        [
            _power_word(1, rotation_order),
            _power_word(2, 2),
            [2, 1, 2, 1],
            _power_word(3, 2),
            _commutator(1, 3),
            _commutator(2, 3),
        ],
        ["r", "s", "c"],
    )
    return FinitePresentationCase(
        id,
        name,
        :dihedral_times_c2,
        presentation,
        4 * rotation_order,
        bound,
        high,
    )
end

function _finitely_presented_case(
    id,
    name,
    family,
    ngens,
    relators,
    generator_names,
    bound;
    high=false,
)
    presentation = PresentationData(ngens, relators, generator_names)
    return FinitePresentationCase(
        id,
        name,
        family,
        presentation,
        nothing,
        bound,
        high,
    )
end

function finite_presentation_corpus()::Vector{FinitePresentationCase}
    cases = FinitePresentationCase[]
    next_id() = length(cases) + 1

    for index in 1:30
        order = 6 * (index + 1)
        push!(cases, _cyclic_case(next_id(), "C$order", order, 3))
    end
    for index in 1:30
        rotation_order = 2 * (index + 2)
        push!(
            cases,
            _dihedral_case(
                next_id(),
                "D$(2 * rotation_order)",
                rotation_order,
                3,
            ),
        )
    end
    for index in 1:30
        first_order = 2 * (index + 1)
        second_order = 2 * (index + 2)
        push!(
            cases,
            _abelian2_case(
                next_id(),
                "C$(first_order)xC$(second_order)",
                first_order,
                second_order,
                3,
            ),
        )
    end
    for index in 1:30
        parameter = 2 * (index + 1)
        push!(
            cases,
            _quaternion_case(
                next_id(),
                "Q$(4 * parameter)",
                parameter,
                3,
            ),
        )
    end
    for index in 1:30
        normal_order = 2 * (index + 2)
        push!(
            cases,
            _metacyclic_case(
                next_id(),
                "C$(normal_order)_semidirect_C4",
                normal_order,
                3,
            ),
        )
    end
    for index in 1:20
        orders = (2, 2 * (index + 1), 2 * (index + 2))
        push!(
            cases,
            _abelian3_case(
                next_id(),
                "C$(orders[1])xC$(orders[2])xC$(orders[3])",
                orders,
                3,
            ),
        )
    end
    for index in 1:20
        rotation_order = 2 * (index + 2)
        push!(
            cases,
            _dihedral_times_c2_case(
                next_id(),
                "D$(2 * rotation_order)xC2",
                rotation_order,
                3,
            ),
        )
    end

    high_specs = [
        () -> _finitely_presented_case(
            next_id(),
            "F2_high",
            :free_group,
            2,
            Word[],
            ["a", "b"],
            8;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "commutator_square_high",
            :one_relator,
            2,
            [vcat(_commutator(1, 2), _commutator(1, 2))],
            ["a", "b"],
            10;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "C2_free_C3_high",
            :free_product,
            2,
            [_power_word(1, 2), _power_word(2, 3)],
            ["a", "b"],
            18;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "C2_free_C4_high",
            :free_product,
            2,
            [_power_word(1, 2), _power_word(2, 4)],
            ["a", "b"],
            14;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "C3_free_C3_high",
            :free_product,
            2,
            [_power_word(1, 3), _power_word(2, 3)],
            ["a", "b"],
            12;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "C2_free_C2_free_C2_high",
            :free_product_rank3,
            3,
            [_power_word(1, 2), _power_word(2, 2), _power_word(3, 2)],
            ["a", "b", "c"],
            9;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "triangle_2_3_7_high",
            :triangle,
            2,
            [_power_word(1, 2), _power_word(2, 3), repeat([1, 2], 7)],
            ["a", "b"],
            20;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "triangle_2_3_8_high",
            :triangle,
            2,
            [_power_word(1, 2), _power_word(2, 3), repeat([1, 2], 8)],
            ["a", "b"],
            18;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "surface_genus2_high",
            :surface_group,
            4,
            [vcat(_commutator(1, 2), _commutator(3, 4))],
            ["a", "b", "c", "d"],
            5;
            high=true,
        ),
        () -> _finitely_presented_case(
            next_id(),
            "C2_free_C5_high",
            :free_product,
            2,
            [_power_word(1, 2), _power_word(2, 5)],
            ["a", "b"],
            12;
            high=true,
        ),
    ]
    for build in high_specs
        push!(cases, build())
    end

    length(cases) == 200 || error("finite corpus must contain exactly 200 cases")
    count(case -> case.high_bound, cases) == 10 ||
        error("finite corpus must contain exactly 10 high-bound cases")
    all(case -> case.max_index <= 30, cases) ||
        error("finite corpus index bounds must not exceed 30")
    return cases
end
