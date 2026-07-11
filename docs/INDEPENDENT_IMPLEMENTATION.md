# Independent reimplementation boundary

ThreadedLowIndex.jl is an independent reimplementation from a mathematical
specification. It is not a source port of GAP `lowx` or any other low-index
subgroup searcher.

## Permitted sources and techniques

Contributors may use public mathematical theory about finitely presented
groups, coset actions, Schreier methods, and permutation actions. Public OSCAR
APIs may be used in `ext/` for input and result conversion. Public GAP
low-index interfaces are called only by tests in
`test/gap_oracle/`, and only to compare final mathematical results. Public user
documentation may be consulted to establish input/output semantics.

## Prohibited implementation inputs and shortcuts

Contributors must not:

1. read, copy, translate, or structurally imitate GAP `lowx` or low-index
   searcher source code;
2. reproduce GAP-private data structures, control flow, branching, or pruning;
3. call GAP from `src/` or from the OSCAR extension;
4. import or depend on OSCAR from `src/`;
5. keep GAP or OSCAR objects in the search state or search hot path;
6. delegate propagation, branching, canonicalization, or search to GAP;
7. feed GAP-generated partial tables into the Julia search;
8. use GAP search output to select or prioritize Julia branches.

Only independently written pure Julia code based on the project's stated
mathematical invariants may implement the search core.

## Directory boundary

```text
src/             pure Julia core; no Oscar or GAP
ext/             public OSCAR API adaptation; no GAP low-index search
test/unit/       pure Julia unit tests
test/exhaustive/ pure Julia independent small-case oracle
test/oscar/      OSCAR interoperability tests
test/gap_oracle/ the only location allowed to call GAP low-index functions
```

`test/exhaustive/` contains the pure Julia permutation oracle. It is
independent of the partial-table search and has no external group-system
dependency. `test/gap_oracle/` contains the completed public-interface GAP
differential oracle and is the only directory permitted to invoke GAP
low-index functions.

`scripts/check_layering.jl` checks prohibited Oscar/GAP references under
`src/`, rejects GAP search calls under `ext/`, and confines GAP low-index calls
to `test/gap_oracle/`. Passing that check supports, but does not replace, code
review of this boundary.
