using Random

const RELEASE_RANDOM_SEEDS = UInt64[
    0x5eed_0001,
    0x5eed_0011,
    0x5eed_0101,
    0x5eed_1011,
]

function _release_random_word(rng::AbstractRNG, rank::Int)::Word
    length = rand(rng, 1:4)
    word = Word()
    sizehint!(word, length)
    for _ in 1:length
        generator = rand(rng, 1:rank)
        push!(word, rand(rng, Bool) ? generator : -generator)
    end
    return word
end

function release_random_cases(; cases_per_seed::Int=4)
    cases_per_seed >= 1 || throw(ArgumentError("cases_per_seed must be positive"))
    cases = NamedTuple[]
    for seed in RELEASE_RANDOM_SEEDS
        rng = MersenneTwister(seed)
        for case_index in 1:cases_per_seed
            rank = rand(rng, 1:2)
            exact_index = rand(rng, 1:3)
            relators = [
                _release_random_word(rng, rank)
                for _ in 1:rand(rng, 0:2)
            ]
            required = rand(rng, Bool) ?
                       Word[_release_random_word(rng, rank)] : Word[]
            excluded = rand(rng, Bool) ?
                       Word[_release_random_word(rng, rank)] : Word[]
            presentation = PresentationData(
                rank,
                relators,
                ["x$generator" for generator in 1:rank],
            )
            problem = SearchProblem(
                presentation,
                exact_index;
                exact_index=exact_index,
                required_words=required,
                excluded_words=excluded,
            )
            case_count = oracle_case_count(exact_index, rank)
            case_count <= 10_000 || error(
                "random case guard failed for seed=$seed case=$case_index: " *
                "$case_count permutation tuples",
            )
            push!(
                cases,
                (
                    seed=seed,
                    case_index=case_index,
                    problem=problem,
                    oracle_cases=case_count,
                ),
            )
        end
    end
    return cases
end

function release_random_case_label(case)
    problem = case.problem
    return "seed=$(case.seed) case=$(case.case_index) " *
           "rank=$(problem.presentation.ngens) " *
           "index=$(problem.exact_index) " *
           "relators=$(problem.presentation.relators) " *
           "required=$(problem.required_words) " *
           "excluded=$(problem.excluded_words)"
end
