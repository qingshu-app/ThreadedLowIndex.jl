# Oracle testing policy

## Current status

For the correctness-oriented release, two independent correctness oracles are implemented:

1. the pure Julia exhaustive permutation oracle under `test/exhaustive/`;
2. the GAP public-interface differential oracle under `test/gap_oracle/`.

The exhaustive permutation oracle is intentionally limited to small exact
indices. On the fixed unconstrained and constrained matrices, both oracle key
sets agree with the serial Julia search separately at every tested exact
index. Larger retained differential suites use GAP only as a completed-result
black box; they do not enlarge or weaken the exhaustive-oracle claim.

Stage 18 adds fixed-seed randomized presentations shared by core exhaustive
tests and a separate GAP slow job. Each failure label records the integer seed,
case number, normalized presentation, exact index, and constraints. A
permutation-tuple case guard prevents accidental combinatorial explosion.

The exhaustive oracle independently enumerates generator permutations,
evaluates words, checks relators and constraints, verifies transitivity, and
constructs complete tables. It does not call the partial table search,
propagation, branch selection, or the complete-table validator.

## Separation rules

The GAP low-index oracle must:

1. live entirely under `test/gap_oracle/`;
2. call only GAP's documented public interfaces;
3. compare completed mathematical results, grouped by exact index;
4. never provide partial tables, propagation facts, branch choices, or pruning
   hints to the Julia implementation;
5. never be called from `src/` or `ext/`;
6. never be required for core-only package loading and tests.

Reading, copying, or translating GAP `lowx` or low-index searcher source remains
prohibited. GAP's role is black-box result verification, not implementation
guidance.

## Comparisons

Stage 7 has established the first equality, using sets of canonical conjugacy
keys and comparing each exact index separately:

```text
serial Julia search keys == pure Julia exhaustive permutation-oracle keys
```

Stage 9 establishes:

```text
serial Julia search keys
    == pure Julia exhaustive permutation-oracle keys
    == GAP public-oracle keys
```

Comparisons are made separately for each exact index and report missing and
extra keys when they differ. Stage 12 extends the equality to single and
multiple required/excluded constraints, combined constraints, identity
normalization, and word/inverse metamorphic cases.

## Large retained differential suites

`test/large_validation/` contains two slower, separately invoked audits:

1. a 200-presentation, four-thread suite whose complete Julia/GAP canonical-key
   sets agree and whose 139,917 classes also pass pure-Julia and Oscar
   short-generator containment in both directions;
2. a disjoint fresh 100-presentation, ten-thread suite whose complete
   pure-Julia/Oscar rooted payloads and Julia/GAP canonical-key sets agree for
   36,104 classes.

The fresh suite includes 90 finite-group presentations and ten higher-bound
finitely presented cases with configured bounds from 15 through 30. It records
tool versions, timing scopes, every complete key-set comparison, and the first
three deterministic subgroup outputs per case. These large suites remain
test-only and never feed branch or propagation information into `src/`.

## GAP subprocess protocol

`test/gap_oracle/GapOracle.jl` writes a temporary GAP input file and invokes the
documented `LowIndexSubgroupsFpGroup` and `CosetTable` interfaces. GAP returns
only completed coset tables through a small text protocol. The Julia test layer
transposes the column-oriented data into the package's row matrix convention,
runs the independent complete-table validator, canonicalizes each action, and
groups keys by the degree of the completed table.

For constrained problems the adapter constructs the required subgroup through
GAP's public subgroup interface and passes excluded underlying free words to
the documented four-argument low-index call. An excluded identity is
short-circuited as impossible at the normalized Julia boundary because the GAP
public low-index interface does not apply that normalization itself.

No GAP object, partial table, branch decision, propagation result, or pruning
hint crosses into the package core. Distinct GAP representatives at the same
index must remain distinct canonical keys; otherwise the oracle fails with an
explicit accidental-merge diagnostic.

The fixed stage-9 matrix covers `C2`, `C3`, `C2 x C2`, `S3`, the dihedral group
of order 8, the rank-two free group, and the `(2,3,3)` triangle group.
The stage-12 constrained matrix uses the rank-two free group at small exact
degree to cover every required constraint category in the development plan.

Run the GAP differential suite separately from core-only tests:

```bash
julia --project test/gap_oracle/test_gap_oracle_basic.jl
julia --project test/gap_oracle/test_gap_oracle_constraints.jl
julia --project test/gap_oracle/test_gap_oracle_randomized.jl
julia --project test/gap_oracle/test_gap_word_formatting.jl
```

The word-formatting oracle runs the retained
`test/gap_oracle/word_formatting_public.g` fixture and compares only GAP's
public `String`/`Print` output for fixed short free-group words. It does not
inspect GAP implementation source, and GAP remains absent from package
runtime paths.

## Reproducibility

Oracle tests must record the presentation, index, constraints, relevant tool
versions, and deterministic random seed when applicable. Unavailable GAP or
OSCAR environments must be reported accurately; tests must not manufacture a
successful oracle result or silently weaken a comparison.
