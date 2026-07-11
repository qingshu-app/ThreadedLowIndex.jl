# Correctness-oriented release checklist

## Independence and layering

- [x] `src/` contains no Oscar/GAP dependency or namespace use.
- [x] `ext/` uses public Oscar APIs and contains no GAP low-index call.
- [x] GAP low-index calls occur only under `test/gap_oracle/`.
- [x] Independent reimplementation boundary is documented and checked.

## Correctness

- [x] Every returned table passes the independent complete validator.
- [x] Exact/max index and required/excluded semantics are tested.
- [x] Canonical keys are invariant under rerooting and relabeling.
- [x] Key equality agrees with explicit small-action isomorphism tests.
- [x] Fixed and fixed-seed-randomized cases agree with the exhaustive oracle.
- [x] Fixed and fixed-seed-randomized cases have a separate GAP slow job.
- [x] The retained 200-presentation audit matches complete Julia/GAP key sets.
- [x] All 139,917 classes in that audit pass pure and Oscar bidirectional
  short-generator containment.
- [x] The disjoint fresh 100-presentation, ten-thread audit matches 36,104
  complete pure/Oscar payloads and Julia/GAP key sets.

## Execution modes

- [x] Copy/trail and reference/incremental paths are compared.
- [x] Julia `-t 1`, `-t 2`, and `-t 4` are represented in CI.
- [x] Serial/parallel classes, witnesses, ordering, and repeated runs agree.
- [x] Controlled termination cannot be mistaken for a complete result.
- [x] Checkpoint/resume reproduces direct search.

## Release assets

- [x] Deterministic examples.
- [x] Core, Oscar, GAP, thread, layering, and example CI jobs.
- [x] Fixed-seed randomized tests with a case guard.
- [x] Reproducible benchmark baseline and environment metadata.
- [x] API stability review, changelog, and known limitations.
- [x] Paired Chinese/English READMEs and complete usage manuals, with regression
  checks for numbered-section and executable-example correspondence.
- [x] Project-selected MIT License and approved canonical license text.
- [x] README discloses complete ChatGPT/Codex development and the absence of a
  correctness guarantee.

The correctness-oriented release checklist is complete. See
`LICENSE_STATUS.md` for the recorded MIT decision and `LICENSE` for the
controlling license text.
