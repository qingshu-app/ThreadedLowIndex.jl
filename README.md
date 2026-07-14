# ThreadedLowIndex.jl

A multithreaded Julia implementation of low-index subgroup enumeration for
finitely presented groups, with optional Oscar integration.

**Version: 0.2.0 · Julia 1.10+ · MIT License**

## 1. Project purpose

GAP's commonly used public interface `LowIndexSubgroupsFpGroup` performs
low-index subgroup enumeration on a single thread. For finitely presented
groups with large search spaces, this step can take a long time without making
full use of a multicore CPU. The central goal of ThreadedLowIndex.jl is to
provide reproducible, thread-safe parallel acceleration for these computations
without changing their mathematical results.

This project is an independent pure-Julia searcher implemented from a
mathematical specification. It does not call GAP's low-index search code at
runtime. It uses a deterministic seed frontier and task-owned search states to
search with multiple Julia threads, while retaining serial, copy-state, and
full-rescan paths as correctness references. Its main features include:

- bounded-index and exact-index search;
- required/excluded word constraints;
- deterministic subgroup conjugacy classes, coset tables, and statistics;
- pure-Julia Schreier generators and `purejulia_shortgens`;
- bounded GAP-style power formatting with an exact expanded compatibility
  mode;
- trail/rollback, incremental propagation, controlled stopping, and
  checkpoint/resume;
- Oscar finitely presented group input, Oscar subgroup conversion, and
  `shortgens`.

Oscar support is isolated behind an optional extension boundary. Oscar users
can pass an `Oscar.FPGroup` directly, while users who do not need Oscar can load
only the lightweight pure-Julia core. GAP is used exclusively through public
interfaces as a black-box differential oracle in tests; see
[`docs/INDEPENDENT_IMPLEMENTATION.md`](docs/INDEPENDENT_IMPLEMENTATION.md).

## 2. Installation and use

### Installation

ThreadedLowIndex.jl is not yet registered in Julia's General registry. After
cloning the repository, use its project environment directly:

```bash
git clone https://github.com/qingshu-app/ThreadedLowIndex.jl.git
cd ThreadedLowIndex.jl
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

You can also install the checkout in development mode in your own Julia or
Jupyter environment:

```julia
using Pkg
Pkg.develop(path="/absolute/path/to/ThreadedLowIndex.jl")
using ThreadedLowIndex
```

After the repository is published, Julia's package manager can install it
directly:

```julia
using Pkg
Pkg.add(url="https://github.com/qingshu-app/ThreadedLowIndex.jl")
```

Oscar is optional. Install and load it in the current environment when the
Oscar interface is needed:

```julia
using Pkg
Pkg.add(PackageSpec(name="Oscar", version="1.7"))

using Oscar
using ThreadedLowIndex
```

### Enabling multiple threads

The thread count must be set when Julia starts. For example, start Julia with
10 threads:

```bash
julia -t 10 --project=.
```

To start Jupyter Lab from the same shell:

```bash
JULIA_NUM_THREADS=10 jupyter lab
```

Check the thread count in Julia or a notebook:

```julia
Threads.nthreads(:default)  # 10
```

The worker-task count is normally set to the number of available threads:

```julia
ntasks=Threads.nthreads(:default)
```

`ntasks` is the number of Julia tasks; it does not turn a single-threaded Julia
process into a multithreaded one.

### Pure ThreadedLowIndex example

Integer words use signed generator numbers: `1` denotes `a`, `-1` denotes
`a^-1`, and so on. The following example uses 10 worker tasks, requests only
subgroup classes of exact index 4, and excludes three torsion words:

```julia
using ThreadedLowIndex

P = PresentationData(
    6,
    [
        [1, 1],          # a^2
        [6, 6],          # f^2
        [5, 5],          # e^2
        [-2, -6, -1],    # b^-1 * f^-1 * a^-1
        [-3, -5, 2],     # c^-1 * e^-1 * b
        [-4, -4, 3],     # d^-1 * d^-1 * c
    ],
    ["a", "b", "c", "d", "e", "f"],
)

torsion = [[1], [5], [6]]

result = low_index_table_classes(
    P,
    4;
    exact_index=4,
    excluded_words=torsion,
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)

result.status.complete                 # true
length(result.classes)                 # 11
subgroup_index.(result.classes)        # 11 entries, all equal to 4

short_words = purejulia_shortgens(P, result.classes[1])
[word_to_string(word, P.gen_names) for word in short_words]
```

`word_to_string` now compresses identical contiguous blocks by default, for
example `(a*b)^3`. Use `word_to_string(word, names; compact=false)` when exact
letter-by-letter `0.1.0` display compatibility is required. The formatter does
not change the integer words returned by `purejulia_shortgens`.

### Oscar example

The same problem can be computed directly from an Oscar finitely presented
group:

```julia
using Oscar
using ThreadedLowIndex

F = free_group(:a, :b, :c, :d, :e, :f)
a, b, c, d, e, f = gens(F)

G, quotient_map = quo(
    F,
    [
        a^2,
        f^2,
        e^2,
        b^-1 * f^-1 * a^-1,
        c^-1 * e^-1 * b,
        d^-1 * d^-1 * c,
    ],
)

ga, gb, gc, gd, ge, gf = gens(G)

result = threaded_low_index_subgroup_classes(
    G,
    4;
    exact_index=4,
    excluded=[ga, ge, gf],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)

result.status.complete                 # true
length(result.classes)                 # 11

K, embedding = to_oscar_subgroup(G, result.classes[1])
shortgens(K)
```

Always check `result.status.complete` before using a result. A search stopped by
`SearchLimits`, cancellation, or an intermediate checkpoint is returned as an
explicitly marked incomplete result.

### Multithreaded acceleration results

The retained independent 100-presentation comparison used 10 Julia threads and
10 worker tasks. It compared the pure-Julia entry point, the Oscar entry point,
and GAP's public low-index enumeration. The run matched 36,104 subgroup
conjugacy classes, with zero pure-Julia/Oscar payload mismatches and zero
Julia/GAP canonical-key mismatches.

| Workload | Pure Julia | Oscar entry point | GAP public enumeration |
|---|---:|---:|---:|
| All 100 presentations | 3.503 s | 3.514 s | 24.327 s |
| 10 higher-index presentations | 3.420 s | 3.415 s | 24.239 s |

For this environment and corpus, GAP's public-enumeration time was 6.944 and
6.922 times the pure-Julia and Oscar search times, respectively. On the ten
higher-index cases, the corresponding ratios were 7.088 and 7.099. The 90 very
small regular cases were close to parity, so these figures are measurements for
a particular environment and workload, not a speedup guarantee for every
finitely presented group. Full version information, timing boundaries, and
per-case results are retained in:

- [`test/large_validation/fresh_100_summary.md`](test/large_validation/fresh_100_summary.md)
- [`test/large_validation/fresh_100_results.tsv`](test/large_validation/fresh_100_results.tsv)
- [`test/large_validation/README.md`](test/large_validation/README.md)

### Detailed documentation

Users and low-level researchers can continue with:

- [`docs/USAGE_EN.md`](docs/USAGE_EN.md): complete English user manual,
  parameters, and API reference;
- [`docs/ALGORITHM.md`](docs/ALGORITHM.md): search and canonicalization design;
- [`docs/ORACLE_TESTING.md`](docs/ORACLE_TESTING.md): exhaustive and GAP
  oracles;
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md): known limitations;
- [`docs/CHECKPOINT_FORMAT.md`](docs/CHECKPOINT_FORMAT.md): stable checkpoint
  format.

## 3. AI development and correctness warning

> **This project was developed entirely with ChatGPT/Codex.** The project code,
> tests, and documentation were generated and iterated by ChatGPT/Codex under
> user direction. They have not undergone an independent human line-by-line
> code audit, formal verification, or peer review.

The project has undergone extensive testing, including a pure-Julia exhaustive
permutation oracle, GAP public-interface differential tests, Oscar integration
tests, randomized tests, serial/parallel determinism tests, a 200-presentation
large validation, and an independent 100-presentation large validation. No
mathematical-result error was found in the retained test results. Nevertheless,
passing tests is not a proof of correctness and cannot cover every finitely
presented group, constraint, index, platform, or resource condition.

Therefore:

- this project does not guarantee that every computed result is correct;
- important research conclusions should be checked again with GAP, an
  independent implementation, or a manual mathematical argument;
- the project should not be used for safety-critical, production-critical, or
  irreversible decisions without independent verification;
- if you cannot accept the residual risk of an AI-generated implementation, do
  not use this project.

The project is released under the [MIT License](LICENSE); its “AS IS” clause
likewise provides no express or implied warranty.

---

[English README](README.md) ·
[中文使用手册](docs/USAGE_ZH.md) ·
[English User Manual](docs/USAGE_EN.md) ·
[中文 README](README_ZH.md)
