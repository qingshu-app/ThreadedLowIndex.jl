# Conservative optimization report

Date: 2026-07-11. Environment: Julia 1.12.6 on Linux x86_64 under WSL,
AMD Ryzen AI 9 H 365, four Julia threads for threaded measurements.

## Retained implementation changes

- Rooted-standard discovery now uses a scalar `next_expected` invariant. Full
  per-node auditing is available through an internal task-local test mode and
  is enabled by the existing exhaustive and threading tests; production still
  checks search entry, seed boundaries, and every completed candidate.
- Complete-table validation reuses a task-owned `ValidationWorkspace` and
  validates the active table view before making the single result-owned copy.
- Search words are compiled once to column numbers. Public lookup, assignment,
  equation scanning, and propagation APIs retain validation, while the bounded
  search kernel uses internal checked-at-entry methods and limited `@inbounds`.
- Trail/worklist/frontier storage receives bounded capacity hints. Duplicate
  classes no longer copy candidate tables, and completed parallel workers are
  merged with an ownership-transferring destructive drain; ordinary merge and
  callback ownership semantics remain unchanged.
- Pure-Julia short generators use one-pass Schreier word construction,
  per-substitution inverse reuse, cached maximum/second-maximum lengths, and a
  streaming virtual Nielsen candidate representation. Candidate order and
  lexicographic tie-breaking are unchanged; only the selected candidate is
  materialized.

## Unified old/new benchmark

The retained raw samples are in `optimization_comparison.tsv`. Serial
workloads were warmed and sampled seven times; the threaded workload was
sampled five times. Old and new resident Julia processes were alternated after
warmup. Timing uses Base `@timed`, medians use stdlib `Statistics`, and CPU and
allocation profiling use `Profile` and `Profile.Allocs` through
`optimization_profile.jl`.

| workload | old median (s) | new median (s) | speedup | old bytes | new bytes | new/old bytes |
|---|---:|---:|---:|---:|---:|---:|
| F2 exact index 8, trail | 1.047487231 | 0.608004839 | 1.7228× | 718,555,064 | 94,187,688 | 0.1311 |
| F2 exact index 8, four tasks | 0.727665828 | 0.413480614 | 1.7599× | 791,201,440 | 136,993,616 | 0.1731 |
| commutator-square, bound 10 | 1.677400328 | 0.803299078 | 2.0881× | 571,713,088 | 47,313,056 | 0.0828 |
| six-generator excluded, bound 8 | 0.026242043 | 0.013030971 | 2.0138× | 5,819,104 | 782,264 | 0.1344 |
| 200-presentation pure shortgens batch | 8.930467530 | 2.309823092 | 3.8663× | 18,962,128,608 | 3,141,059,432 | 0.1656 |

All old/new structural-statistics signatures and SHA-256 deterministic
signatures matched after every sample. A separate exact-payload gate compared
the complete lossless encodings directly: 18,751,688 bytes for each F2 search,
8,254,824 bytes for the commutator-square search, 328,680 bytes for the
six-generator search, and 61,578,856 bytes for all 139,917 short-generator
outputs. Every byte matched.

## Rejected dependency experiment

`DataStructures.SwissDict` was the only runtime dependency evaluated. It did
not reach 10% on any end-to-end workload and regressed F2 trail by about 5.3%.
It was fully reverted, including its manifest and project dependency. Detailed
numbers are retained in `SWISSDICT_EXPERIMENT.md`; the package therefore keeps
zero new runtime dependencies.

## Correctness and compatibility gates

- Core regression: 1,512/1,512 passed.
- Oscar regression: 166/166 passed.
- GAP oracle suites: 134/134 basic, 131/131 constrained, 9/9 persistent-batch,
  and 25/25 fixed-seed randomized tests passed.
- The full 200-presentation Julia/GAP validation matched all 139,917 canonical
  classes with zero key-set mismatches.
- The four-process short-generator audit checked all 139,917 classes. Pure
  Julia and Oscar each passed 139,917 bidirectional subgroup-containment tests;
  all failure counters and the detailed failure table are zero.
- After normalizing the intentionally persisted wall-clock value, old and new
  partial checkpoints produced identical 1,989-byte `TLIXCP1` files with
  SHA-256 `65e17d98c5df66e092426fee3ae04735ae319e01f2302426e1ebdb8395dfa3bf`.
  The new version read the old bytes and reproduced them byte-for-byte.
