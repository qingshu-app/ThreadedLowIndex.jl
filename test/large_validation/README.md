# Large differential validation suites

These retained validation suites compare completed low-index subgroup results
from ThreadedLowIndex's pure-Julia and Oscar entry points with GAP's documented
public interfaces. They are intentionally separate from the fast core suite.

## 200-presentation, four-thread validation

Run it from the package root with exactly four Julia threads:

    julia --project=. -t4 test/large_validation/run_finite_200.jl

The deterministic corpus is defined in FinitePresentationCorpus.jl:

- 190 finite groups from cyclic, dihedral, abelian, generalized quaternion,
  metacyclic, and direct-product families use index bound 3.
- 10 higher-workload finitely presented groups use bounds from 5 through 20,
  never above 30. They cover free, one-relator, free-product, triangle, and
  surface-group presentations.

For every case the runner:

1. runs the Julia search with four tasks, trail rollback, incremental
   propagation, and independent result validation;
2. calls GAP once through a persistent subprocess and only through public
   LowIndexSubgroupsFpGroup and CosetTable interfaces;
3. independently validates the GAP tables in Julia;
4. compares the complete unordered set of canonical conjugacy keys;
5. records the first three deterministic Julia classes for manual inspection.

Successful runs overwrite:

- finite_200_results.tsv: all presentations, bounds, counts, the first three
  indices, canonical keys and generator actions, node counts, per-case
  timings, and equality flags;
- finite_200_summary.md: aggregate correctness and timing results.

## Short-generator validation for every class

Run the retained four-process validator from the package root:

```bash
julia --project=. -t1 test/large_validation/run_shortgens_200_multiprocess.jl 4
```

The driver greedily assigns whole presentation cases to independent Julia and
Oscar processes using the class counts in `finite_200_results.tsv`. A case is
never split across processes, so Oscar/GAP state is not shared and the two
high-memory surface-group containment checks run sequentially in one worker.
Every worker uses the same GAP coset limit, recorded by
`SHORTGENS_COSET_LIMIT` in `run_shortgens_200.jl`; there are no family- or
class-specific correctness branches.

For every low-index table class, the worker constructs the original Schreier
subgroup and tests both `purejulia_shortgens` and Oscar `shortgens`. Equality
is checked as two explicit subgroup containments:

1. every shortened ambient generator belongs to the original subgroup;
2. every original subgroup generator, mapped to the ambient group, belongs to
   the subgroup reconstructed from the shortened generators.

The table-base fixed-point check is an additional independent assertion, not
a replacement for either containment direction.

Audit artifacts retained after a full run:

- `run_shortgens_200.jl`: single-process and shard worker;
- `run_shortgens_200_multiprocess.jl`: process driver and merger;
- `shortgens_200_worker_worker_N_of_4.log`: complete worker progress logs;
- `shortgens_200_results_worker_N_of_4.tsv`: per-worker per-case aggregates;
- `shortgens_200_failures_worker_N_of_4.tsv`: detailed worker failures;
- `shortgens_200_multiprocess_results.tsv`: all 200 merged case rows;
- `shortgens_200_multiprocess_failures.tsv`: merged failures;
- `shortgens_200_multiprocess_summary.md`: final totals and timings.

The runner writes these artifacts only after every comparison has passed.

## Fresh 100-presentation, 10-thread comparison

The separate fresh corpus deliberately does not reuse any presentation from
the 200-case suite. It contains 90 new finite groups across nine parameterized
families and ten new high-bound finitely presented groups. Every high-bound
case uses a bound from 15 through 30 and is required to produce a subgroup
class at the configured bound.

Probe the ten high-bound cases first:

```bash
julia --project=. -t10 test/large_validation/probe_fresh_100_high.jl
```

Run the retained pure-Julia/Oscar/GAP comparison with exactly ten Julia
threads:

```bash
julia --project=. -t10 test/large_validation/run_fresh_100_comparison.jl
```

For all 100 cases the runner executes the complete 10-task trail search once
through `PresentationData` and once through the Oscar `FPGroup` overload, then
compares both rooted payloads and the complete GAP canonical-key set. GAP is
called only through its public `LowIndexSubgroupsFpGroup` and coset-table
interfaces. The first three deterministic subgroup classes, pure short
generators, and converted Oscar subgroup generators are retained per row.

Audit artifacts are:

- `FreshPresentationCorpus100.jl`;
- `probe_fresh_100_high.jl` and `fresh_100_high_probe.tsv`;
- `run_fresh_100_comparison.jl` and `fresh_100_progress.log`;
- `fresh_100_results.tsv` and `fresh_100_summary.md`.
Timing is reported separately for GAP's public enumeration call, GAP's
per-case result generation/export, and persistent-subprocess end-to-end work.

The retained run completed all 100 cases and matched 36,104 subgroup classes,
with zero pure/Oscar rooted-payload mismatches and zero Julia/GAP canonical-key
mismatches. The measured public-enumeration ratios were 6.944x relative to the
pure-Julia search and 6.922x relative to the Oscar-wrapper search. On the ten
high-bound cases they were 7.088x and 7.099x; the regular 90-case subset was
much closer. These are corpus- and environment-specific measurements, not a
universal performance guarantee. See `fresh_100_summary.md` for exact tool
versions and timing scopes; `fresh_100_results.tsv` retains the per-case data.
