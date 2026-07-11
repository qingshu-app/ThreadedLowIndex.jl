# Second conservative optimization report

Date: 2026-07-11

## Compatibility contract

- No public API, public type field, result ordering, checkpoint format, or
  runtime dependency changed.
- All benchmark comparisons required exact equality of canonical keys, rooted
  witness tables, structural statistics, and pure-Julia short-generator words
  before timing samples were accepted.
- The retained implementation remains pure Julia under `src/`.

## Retained candidates

### S1: validated search-collector boundary

The search now calls a private collector entry point only immediately after
`_validate_complete_table(...).valid` succeeds. Canonicalization reuses those
validated dimensions instead of independently repeating completeness,
permutation, and inverse-column validation. Public `canonical_conjugacy_key`
and `add_table_class!` retain their original validation and error behavior.

S1 independently improved F2 exact-index 8 by 1.116x with the trail backend
and 1.155x with four threads. Allocations fell to 72.1% and 80.8% of baseline,
respectively. See `second_opt_search_s1.tsv`.

### B2: owned cyclic trimming after substitution

`_substitute_generator` already maintains a freely reduced owned buffer. It
now trims inverse first/last pairs in that buffer instead of calling
`free_reduce` a second time and allocating a slice. The general
`_cyclic_reduce` path still freely reduces arbitrary input before using the
same trimming primitive.

B2 independently improved the 200-presentation, 139,917-subgroup shortgens
batch by 1.188x in its isolated comparison. The final retained combination
improved that workload by 1.157x and reduced allocations to 76.6% of baseline.
See `second_opt_short_b2.tsv` and `second_optimization_final.tsv`.

## Rejected candidates

The following candidates were removed from the final source because they did
not reach the required 10% target end-to-end speedup:

| Candidate | Best/target result | Decision |
| --- | ---: | --- |
| S2 borrowed canonical-key lookup | 1.093x | Reverted despite large allocation reduction |
| S3 column-first trusted table copy | 1.015x | Reverted |
| B1 fused Tietze occurrence counting | 1.045x | Reverted |
| B3 Schreier symbol layout/capacity hints | 0.986x | Reverted; slower |
| B4 Nielsen length workspace | 1.036x | Reverted |
| B5 exact substitution capacity prescan | 0.998x | Reverted |

The corresponding retained raw measurements are
`second_opt_search_s2.tsv`, `second_opt_search_s3.tsv`, and
`second_opt_short_b1.tsv` through `second_opt_short_b5.tsv`.

## Final benchmark

The baseline and final projects were warmed independently. Serial workloads
used seven alternating samples and the threaded workload used five. Julia ran
with four threads.

| Workload | Baseline median (s) | Final median (s) | Speedup | Allocation ratio |
| --- | ---: | ---: | ---: | ---: |
| F2 exact 8, trail | 0.653056 | 0.569180 | 1.147x | 0.721 |
| F2 exact 8, four threads | 0.418513 | 0.353248 | 1.185x | 0.808 |
| `commutator_square_high`, bound 10 | 0.844139 | 0.791686 | 1.066x | 0.758 |
| Six-generator excluded, bound 8 | 0.013594 | 0.012922 | 1.052x | 0.882 |
| 200-presentation pure shortgens | 2.383002 | 2.059233 | 1.157x | 0.766 |

The complete samples and signatures are in
`second_optimization_final.tsv`; the same-version noise control is in
`second_optimization_baseline.tsv`.

## Correctness and regression results

- Core tests: 2,175/2,175 passed with one thread and with four threads.
- Oscar tests: 166/166 passed.
- GAP targeted tests: basic 135/135, constrained 131/131, randomized 25/25,
  persistent batch 9/9.
- Documentation smoke tests: 52/52 passed.
- 200-presentation Julia/GAP key-set differential: 402/402 assertions passed.
- Final short-generator validation: 200/200 result rows and 139,917 classes;
  pure Julia and Oscar each passed 139,917 bidirectional subgroup-containment
  checks, with zero pure, Oscar, conversion, or detailed failures.
- The final 61,578,856-byte pure-shortgens deterministic payload was exactly
  equal to the pre-optimization payload.
- `TLIXCP1`: old and new bytes are identical (1,989 bytes,
  SHA-256 `65e17d98c5df66e092426fee3ae04735ae319e01f2302426e1ebdb8395dfa3bf`),
  and the final code reads and round-trips the old bytes exactly.
- `code_warntype` for the new canonical-data, validated-collector,
  cyclic-trim, substitution, and public pure-shortgens paths reported concrete
  return types and zero `::Any` slots.

The full 200-case audit remains under `test/large_validation/`, including all
four worker logs, per-worker TSV files, merged results, the empty failure file,
and `shortgens_200_multiprocess_summary.md`.

## Post-report fresh-corpus validation

On 2026-07-12, the retained final implementation was also checked on a disjoint
100-presentation corpus using ten Julia threads and ten tasks per search. The
run matched 36,104 subgroup classes with zero pure/Oscar rooted-payload
mismatches and zero pure/GAP canonical-key mismatches.

This was a corpus comparison, not an old/new optimization measurement. In that
environment, GAP public-enumeration time divided by pure-Julia search time was
6.944x overall and 7.088x on the ten high-bound cases. For the Oscar-wrapper
search the corresponding ratios were 6.922x and 7.099x. The regular 90-case
subset was much closer: 1.056x for pure Julia and 0.883x for the Oscar wrapper.
Definitions, tool versions, raw timing scopes, and retained outputs are in
`../test/large_validation/fresh_100_summary.md` and
`../test/large_validation/fresh_100_results.tsv`.
