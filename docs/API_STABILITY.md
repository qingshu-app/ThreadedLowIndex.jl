# API stability review

This document records the public surface reviewed through the
correctness-oriented `0.2.x` release. Every exported name is covered by the
Stage-18 API snapshot test; removing or renaming one requires an intentional
versioned compatibility decision.

## Primary user API

- `PresentationData`, `SearchProblem`, `Word`, and `Letter`;
- `low_index_table_classes` and `threaded_low_index_subgroup_classes`;
- `LowIndexSearchResult`, `LowIndexTableClass`, `LowIndexStats`, and
  `SearchStatus`;
- `SearchLimits`, `SearchCancellationToken`, `cancel!`, and `is_cancelled`;
- `subgroup_index`, `number_of_generators`, validation, Schreier, and
  generator-permutation output;
- `purejulia_shortgens` for pure signed-word Tietze/Nielsen shortening, and
  `shortgens` for supported external group objects;
- explicit Oscar boundary conversions;
- checkpoint creation, advancement, result assembly, read/write, and resume.

Keyword defaults are part of the reviewed API:

```julia
ntasks = Threads.nthreads(:default)
backend = :trail
incremental = true
verify_results = true
limits = SearchLimits()
word_to_string(word, names; compact = true)
```

Since `0.2.0`, readable word formatting uses deterministic power compression
by default. `compact=false` is the compatibility path for the exact `0.1.0`
letter-by-letter string. This display-only change does not alter `Word`,
`purejulia_shortgens`, subgroup classes, canonical keys, or checkpoints.

Partial classifications are never represented as complete: callers must
inspect `result.status.complete` or `result.status.reason`.

## Supporting exported API

The word, coset-table, equation, propagation, canonicalization, trail, and
checkpoint metadata primitives remain exported because the staged public tests
and independent verification workflows use them directly. They are correctness
primitives, not permission to mutate a running worker's state.

## Boundary policy

The core accepts and returns only pure Julia data. Loading Oscar activates an
extension but does not change pure Julia method semantics. GAP is never a
runtime dependency and has no public package method.

## Compatibility caveats

- The package is pre-1.0; semantic-versioning-compatible `0.x` changes may
  still be breaking, but must be deliberate and documented in `CHANGELOG.md`.
- `TLIXCP1` has its own version policy in `CHECKPOINT_FORMAT.md`; package and
  checkpoint format versions are independent.
- Version `0.1.0` was the first public experimental release. Version `0.2.0`
  deliberately changes only the default readable rendering of words and keeps
  `compact=false` as a compatibility escape. API stability does not imply
  mathematical correctness; see the AI-development warning in the repository
  README.
