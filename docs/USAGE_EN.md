# ThreadedLowIndex English User Manual

This manual begins with practical computation, then explains search parameters,
and only afterward lists the low-level APIs intended for algorithm researchers.

If you only want to use the package, Sections 1–5 are sufficient. Sections 7
and later are primarily for testing, debugging, algorithm research, and
downstream development.

ThreadedLowIndex has two entry points:

| Entry point | Group input | Constraint input | Search result |
|---|---|---|---|
| Pure ThreadedLowIndex | `PresentationData` and integer words | `Vector{Int}` | Pure-Julia coset-table classes |
| Oscar interface | `Oscar.FPGroup` and group elements | `Oscar.FPGroupElem` | The same pure-Julia coset-table classes |

Both entry points call the same search kernel. Oscar is responsible only for
converting finite presentations and elements at the boundary. Convert a result
explicitly with `to_oscar_subgroup` only when an Oscar subgroup is needed.

## 1. Pure ThreadedLowIndex: start here

### 1.1 Minimal example: the cyclic group C2

The pure-Julia interface only requires ThreadedLowIndex:

```julia
using ThreadedLowIndex

# C2 = <a | a^2 = 1>
P = PresentationData(
    1,
    [[1, 1]],
    ["a"],
)

# Compute every subgroup conjugacy class of index at most 2
result = low_index_table_classes(P, 2; ntasks=1)

result.status.complete          # true
result.status.reason            # :completed
length(result.classes)          # 2
subgroup_index.(result.classes) # [1, 2]
```

The second positional argument is `max_index`. Without `exact_index`, the
package computes all subgroup conjugacy classes whose index does not exceed
that bound.

### 1.2 Computing one exact index

To compute only the subgroup of exact index 2 in C2:

```julia
exact_two = low_index_table_classes(
    P,
    2;
    exact_index=2,
    ntasks=1,
)

subgroup_index.(exact_two.classes) # [2]
```

`max_index=8` and `exact_index=8` do not mean the same thing:

```julia
# Indices 1 through 8
all_up_to_eight = low_index_table_classes(P, 8)

# Index 8 only
only_eight = low_index_table_classes(P, 8; exact_index=8)
```

### 1.3 Integer-word representation

If the generators are ordered `a,b,c,...`, then:

| Mathematical word | Pure-Julia input |
|---|---|
| `a` | `[1]` |
| `a^-1` | `[-1]` |
| `b` | `[2]` |
| `a*b^-1*a` | `[1, -2, 1]` |
| Identity | `Int[]` |

The array order from left to right is the multiplication order. `0` is not a
valid letter.

### 1.4 Example: C2 × C3

```julia
using ThreadedLowIndex

# <a,b | a^2, b^3, a*b*a^-1*b^-1>
P23 = PresentationData(
    2,
    [
        [1, 1],
        [2, 2, 2],
        [1, 2, -1, -2],
    ],
    ["a", "b"],
)

all_classes = low_index_table_classes(P23, 6; ntasks=1)
exact_three = low_index_table_classes(
    P23,
    3;
    exact_index=3,
    ntasks=1,
)

all_classes.status.complete
subgroup_index.(all_classes.classes)  # [1, 2, 3, 6]
subgroup_index.(exact_three.classes)  # [3]
```

Every relator word in `PresentationData` means that the word equals the
identity. The constructor copies the input, freely reduces it, removes empty
relators, and removes exact duplicate relators. It does not automatically
perform Tietze transformations.

### 1.5 Example: six generators with torsion/excluded constraints

The following is the pure-Julia form of the earlier GAP example:

```julia
using ThreadedLowIndex

names = ["a", "b", "c", "d", "e", "f"]

P6 = PresentationData(
    6,
    [
        [1, 1],          # a^2
        [6, 6],          # f^2
        [5, 5],          # e^2
        [-2, -6, -1],    # b^-1*f^-1*a^-1
        [-3, -5, 2],     # c^-1*e^-1*b
        [-4, -4, 3],     # d^-1*d^-1*c
    ],
    names,
)

torsion = [
    [1],                 # a
    [5],                 # e
    [6],                 # f
]

result = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=4,
    backend=:trail,
)

result.status.complete          # true
length(result.classes)          # 11
subgroup_index.(result.classes) # 11 entries, all equal to 4
```

To compute exact index 8 only:

```julia
result8 = low_index_table_classes(
    P6,
    8;
    exact_index=8,
    excluded_words=torsion,
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)
```

### 1.6 Using required and excluded together

Consider index-3 subgroups of the infinite cyclic group `<a>`. Require `a^3`
to belong to the subgroup, while requiring `a` to have no fixed point anywhere
in the coset action:

```julia
Pz = PresentationData(1, [], ["a"])

constrained = low_index_table_classes(
    Pz,
    3;
    exact_index=3,
    required_words=[[1, 1, 1]],
    excluded_words=[[1]],
    ntasks=1,
)

constrained.status.complete
length(constrained.classes) # 1
```

The mathematical meanings are:

- `required_words=[w...]`: every `w` must fix the root coset, so `w ∈ H`;
- `excluded_words=[w...]`: every `w` must have no fixed point on any coset.

The second condition is stronger than merely requiring `w ∉ H`: it also
excludes `w` from every conjugate of `H`.

### 1.7 Iterating through results and printing readable words

```julia
for (i, class) in enumerate(result.classes)
    println("class $i, index = ", subgroup_index(class))

    raw_words = schreier_generators(class)
    short_words = purejulia_shortgens(P6, class)

    println("raw   = ", word_to_string.(raw_words, Ref(names)))
    println("short = ", word_to_string.(short_words, Ref(names)))
end
```

`schreier_generators` returns deterministic, correct raw Schreier words.
`purejulia_shortgens` performs Tietze/Nielsen shortening in pure Julia. The
shortening preserves the generated subgroup but is not a proof of global
minimality.

### 1.8 Comparing serial and parallel results

```julia
serial = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=1,
)

threaded = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=4,
)

signature(r) = [
    (class.canonical_key, serialize_table_row_major(class.table))
    for class in r.classes
]

signature(serial) == signature(threaded) # true
```

Class ordering, canonical keys, and stored rooted witnesses are deterministic.

### 1.9 Batch computation for several presentations

```julia
jobs = [
    ("C2", PresentationData(1, [[1, 1]], ["a"]), 2),
    ("C3", PresentationData(1, [[1, 1, 1]], ["a"]), 3),
    ("C2xC3", P23, 6),
]

for (name, presentation, bound) in jobs
    r = low_index_table_classes(
        presentation,
        bound;
        ntasks=Threads.nthreads(:default),
    )
    println(
        name,
        ": complete=", r.status.complete,
        ", classes=", length(r.classes),
    )
end
```

## 2. Oscar interface: start here

### 2.1 Searching directly from an Oscar finitely presented group

```julia
using Oscar
using ThreadedLowIndex

F = free_group(:a, :b, :c, :d, :e, :f)
a, b, c, d, e, f = gens(F)

G, projection = quo(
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
    excluded=[ga, ge, gf],
    ntasks=4,
    backend=:trail,
)

result.status.complete # true
length(result.classes) # 11
```

`quo` returns `(G, projection)`: `G` is the quotient group and `projection` is
the natural homomorphism `F -> G`. Write `G, _ = quo(...)` when the map is not
needed.

Constraint elements must belong to `G`. Do not pass `a,e,f` from the free group
`F` directly to the search.

### 2.2 Oscar's alternative same-name entry point

The following calls are equivalent:

```julia
r1 = threaded_low_index_subgroup_classes(
    G,
    4;
    excluded=[ga, ge, gf],
)

r2 = low_index_table_classes(
    G,
    4;
    excluded=[ga, ge, gf],
)
```

Both return a `LowIndexSearchResult`, not an array of Oscar subgroups.

### 2.3 Exact-index search with Oscar

```julia
result8 = threaded_low_index_subgroup_classes(
    G,
    8;
    exact_index=8,
    excluded=[ga, ge, gf],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)
```

### 2.4 Using required and excluded with Oscar

The Oscar entry point accepts elements of `G` directly:

```julia
constrained = threaded_low_index_subgroup_classes(
    G,
    4;
    required=[gb],
    excluded=[ga, ge, gf],
    ntasks=1,
)
```

The pure-Julia keyword names are `required_words` / `excluded_words`; the Oscar
keyword names are `required` / `excluded`.

### 2.5 Converting one result to an Oscar subgroup

```julia
class = result.classes[1]
K, embedding = to_oscar_subgroup(G, class)

gens(K)
```

- `K` is an Oscar subgroup of `G`;
- `embedding` is the embedding homomorphism `K -> G`;
- if `k ∈ K`, then `embedding(k)` is the corresponding element of the ambient
  group `G`.

For example:

```julia
raw = gens(K)
ambient_first = embedding(raw[1])
```

The raw `gens(K)` may contain many Schreier generators. This does not indicate
an incorrect subgroup.

### 2.6 Converting all results at once

```julia
subgroups_and_embeddings = [
    to_oscar_subgroup(G, class)
    for class in result.classes
]

subgroups = first.(subgroups_and_embeddings)
embeddings = last.(subgroups_and_embeddings)
```

### 2.7 Obtaining short generators in Oscar

```julia
short_generators = shortgens(K)

length(gens(K))
length(short_generators)
short_generators
```

`shortgens(K)` returns clean elements of an FPGroup equal to the ambient group,
without the internal `<[...]|word>` display wrapper. It uses Oscar's public
finite-presentation/Tietze functionality and invertible Nielsen shortening, but
it likewise does not prove global optimality.

Oscar may reconstruct an equal group wrapper with different object identity
during simplification round trips, so test with `==`:

```julia
Oscar.parent(short_generators[1]) == G
```

Do not rely on `=== G`.

### 2.8 Converting between Oscar elements and pure-Julia integer words

```julia
P_from_G = presentation_data(G)

word = word_from_oscar_element(G, ga * gb^-1)
# [1, -2]

element = word_to_oscar_element(G, [1, -2])
# ga * gb^-1
```

`word_from_oscar_element` requires the element's parent to be the same object
as `G`. If the element comes from the free group, apply the natural map first:

```julia
element_in_G = projection(a * b^-1)
word = word_from_oscar_element(G, element_in_G)
```

If an element returned by `shortgens` has a parent equal to but not identical
to the original `G`, rebuild it on the original group:

```julia
x = short_generators[1]
x_in_original_G = word_to_oscar_element(G, Int.(Oscar.letters(x)))
word = word_from_oscar_element(G, x_in_original_G)
```

### 2.9 Batch shortening with Oscar

```julia
for (i, class) in enumerate(result.classes)
    K, _ = to_oscar_subgroup(G, class)
    println("class $i: ", shortgens(K))
end
```

## 3. Search parameters for both entry points

### 3.1 Complete forms of the two main entry points

Pure Julia:

```julia
low_index_table_classes(
    P,
    max_index;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)
```

Oscar:

```julia
threaded_low_index_subgroup_classes(
    G,
    max_index;
    exact_index=nothing,
    required=Oscar.FPGroupElem[],
    excluded=Oscar.FPGroupElem[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)
```

Oscar's `low_index_table_classes(G, ...)` overload uses the same Oscar
keywords.

### 3.2 Parameter summary

| Parameter | Default | Meaning |
|---|---|---|
| `max_index` | required | Index bound when `exact_index` is absent |
| `exact_index` | `nothing` | Retain only the specified index |
| `required_words` | empty | Pure Julia: integer words that must fix the root coset |
| `excluded_words` | empty | Pure Julia: integer words that must have no fixed point on any coset |
| `required` | empty | Oscar: elements of `G` that must fix the root coset |
| `excluded` | empty | Oscar: elements of `G` that must have no fixed point on any coset |
| `ntasks` | current default-thread count | Number of worker tasks, not threads |
| `backend` | `:trail` | `:trail` reuses rollback state; `:copy` copies each branch |
| `incremental` | `true` | Incremental propagation; `false` selects the full-rescan reference |
| `verify_results` | `true` | Independently revalidate every result after collection |
| `limits` | unlimited | Node, class-count, and wall-clock limits |
| `cancellation_token` | `nothing` | Cooperative cancellation flag |
| `on_class` | `nothing` | Synchronous callback for each new canonical key |

### 3.3 `max_index`, Int64, Int32, and resource safety

`max_index` accepts any Julia `Integer`. It is safely normalized to the
platform `Int`; on WSL and ordinary 64-bit Julia systems, `Int === Int64`.
Therefore all of the following are accepted:

```julia
SearchProblem(P, Int32(8))
SearchProblem(P, Int64(8))
SearchProblem(P, big(8))
```

The row numbers stored in coset tables are what actually use `Int32`:

```julia
Coset === Int32
```

Each table entry therefore occupies four bytes. Unconditionally changing every
table, trail, seed, canonical key, and result to `Int64` would double core table
storage and reduce cache efficiency, while still not making exhaustive searches
at billion-scale indices realistic. The package therefore retains the compact
`Int32` coset backend.

The current maximum supported index bound is:

```julia
typemax(Int32) # 2_147_483_647
```

Above that value, the package emits a resource warning and then throws
`ArgumentError` before allocating any coset table. There is no silent
truncation, `Int32` wraparound, or huge table allocation:

```julia
too_large = Int64(typemax(Int32)) + 1
SearchProblem(P, too_large)
# warning, followed by ArgumentError
```

Even below the `Int32` limit, a large index may be impossible to complete in
practice. The package emits a large-search warning when either:

- `max_index >= 1_000_000`; or
- the estimated storage for one base coset table reaches 256 MiB.

The minimum storage for one base table is approximately:

```text
max_index * (2 * number of generators) * 4 bytes
```

The actual search also uses trail/copy states, propagation workspaces, seeds,
result tables, and canonical keys. Several tasks may hold states
simultaneously. The single-table estimate in the warning is therefore not a
total memory bound.

### 3.4 `exact_index`

`exact_index` must satisfy:

```text
1 <= exact_index <= max_index
```

It is not another search bound; it is the exact index required in the output.
A `Bool`, floating-point value, negative value, or value above the bound raises
an explicit `ArgumentError`.

### 3.5 Difference between required and excluded

Let the root coset correspond to subgroup `H`:

- required: the word fixes the root and therefore belongs to `H`;
- excluded: the word has no fixed point anywhere in the transitive action.

An empty required word is ignored. An empty excluded word represents the
identity, which always has fixed points, so the problem is marked `impossible`
and returns a complete empty result.

### 3.6 `ntasks` and Julia thread count

`ntasks` is the number of search worker tasks. The number of CPU threads that
can actually execute in parallel is fixed when the Julia process starts.

Start Julia with four threads in a WSL terminal:

```bash
julia -t 4
```

Start Jupyter Lab from the same WSL shell so that the kernel inherits four
Julia threads:

```bash
JULIA_NUM_THREADS=4 jupyter lab
```

Check inside a notebook:

```julia
Threads.nthreads(:default)
```

If the kernel was started with one thread, a notebook cell cannot change it to
four; restart the kernel.

`ntasks=10` can run on four threads, but this means ten tasks share four
threads, not that ten CPU threads exist.

The current parallel model is:

1. the main thread first generates a deterministic seed frontier;
2. seeds are divided statically into `ntasks` chunks by a fixed round-robin
   rule;
3. the package creates all Julia tasks at once with `Threads.@spawn`;
4. Julia's default thread pool schedules runnable tasks onto available threads;
5. each task processes its own chunk sequentially and owns its state, trail,
   collector, and statistics;
6. after all tasks finish, the main thread merges results serially by a
   deterministic rule.

The tasks therefore enter Julia's scheduler together, but they do not all
occupy a CPU simultaneously. The number actually running at a given instant is
bounded by the Julia thread count. ThreadedLowIndex does not currently add its
own work stealing, and a worker that finishes its chunk does not take pending
seeds from another worker.

`ntasks > 4096` now emits only a resource warning and is not rejected. The
package continues as long as the value fits safely in the platform `Int`
(`Int64` on 64-bit WSL) and derived capacities do not overflow. This permits
large machines to choose more tasks, but the warning does not make creating
billions of Julia tasks practical.

### 3.7 `backend=:trail` versus `backend=:copy`

With `backend=:trail`:

- each worker reuses one mutable coset table;
- mutations are recorded in the task-owned undo trail;
- the state is rolled back when a branch returns;
- this is the recommended setting for normal computation.

With `backend=:copy`:

- every DFS branch copies its state;
- it is easier to use as an independent correctness reference;
- it usually allocates more and runs more slowly.

The two backends should return identical canonical keys, rooted witnesses, and
structural statistics.

### 3.8 `incremental`

```julia
incremental=true  # default work-queue incremental propagation
incremental=false # full-rescan reference implementation
```

Keep this `true` for normal use. `false` is primarily for regression checking
and algorithm research.

### 3.9 `verify_results`

The default `true` setting runs the independent complete-table validator on
every result again after search collection finishes.

```julia
verify_results=true
```

Disabling it is not recommended except during a trustworthy performance
measurement.

### 3.10 `SearchLimits`

Limits require `ntasks=1` so that partial results remain deterministic:

```julia
partial = low_index_table_classes(
    P6,
    10;
    ntasks=1,
    limits=SearchLimits(
        max_nodes=100_000,
        max_classes=500,
        max_time=10.0,
    ),
)

partial.status.complete
partial.status.reason
```

Integer parameters such as `Int8`, `Int32`, `Int64`, and `BigInt` are accepted
when they fit safely in the platform `Int`. Out-of-range values raise
`ArgumentError` rather than wrapping during conversion. An extremely large
`max_time` is also rejected safely before conversion to a nanosecond deadline.

### 3.11 Callbacks and cancellation

```julia
seen = LowIndexTableClass[]

partial = low_index_table_classes(
    P6,
    8;
    ntasks=1,
    limits=SearchLimits(max_classes=20),
    on_class=class -> push!(seen, class),
)
```

The callback runs synchronously and receives an independently owned copy.

Cancellation:

```julia
token = SearchCancellationToken()

# May be called by another thread, a UI, or other control logic
cancel!(token)
is_cancelled(token) # true

partial = low_index_table_classes(
    P6,
    8;
    ntasks=1,
    cancellation_token=token,
)
```

### 3.12 Checkpoints and resume

```julia
checkpoint = create_search_checkpoint(
    P6,
    10;
    seed_target=32,
    excluded_words=torsion,
)

partial = resume_search(
    checkpoint;
    max_seeds=4,
    backend=:trail,
)

write_search_checkpoint("search.tlix", checkpoint)

restored = read_search_checkpoint("search.tlix")
final_result = resume_search(restored)
```

Before allocating arrays, the checkpoint reader validates row and column
counts, count multiplication, and the remaining payload. Forged huge sizes in
a corrupt file do not directly trigger a huge matrix allocation.

### 3.13 Recommended configurations

Normal pure-Julia use:

```julia
result = low_index_table_classes(
    P,
    8;
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
)
```

Normal Oscar use:

```julia
result = threaded_low_index_subgroup_classes(
    G,
    8;
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
)
```

Correctness reference:

```julia
reference = low_index_table_classes(
    P,
    8;
    ntasks=1,
    backend=:copy,
    incremental=false,
)
```

## 4. Reading results as a normal user

### 4.1 Always check completion status

```julia
result.status.complete
result.status.reason
```

Only `complete == true` together with `reason == :completed` means that the
full search gate completed. A result stopped by a node, class-count, time, or
cancellation limit is only a partial result.

### 4.2 Class array and ordering

```julia
result.classes
result.stats
result.status
```

The result object can be iterated directly:

```julia
for class in result
    println(subgroup_index(class))
end
```

It does not define `result[i]`; index the class vector instead:

```julia
class = result.classes[i]
```

Classes are ordered by `(subgroup_index, canonical_key)`.

### 4.3 Contents of each class

```julia
class.table
class.canonical_key
subgroup_index(class)
ThreadedLowIndex.number_of_generators(class)
```

`number_of_generators(class)` is the number of generators in the ambient
finite presentation, not the minimum number of subgroup generators. Oscar also
exports a function with this name, so qualify it with the module when both
packages are loaded.

Treat `class.table` and `class.canonical_key.data` as read-only data.

### 4.4 Pure-Julia short generators

```julia
short_words = purejulia_shortgens(P, class)
word_to_string.(short_words, Ref(P.gen_names))
```

Quick membership check:

```julia
all(
    trace_complete_word(class.table, 1, word) == 1
    for word in short_words
)
```

This only checks that each word belongs to the subgroup. The project's full
tests use subgroup containment in both directions to verify equality of the
generated subgroups.

### 4.5 Oscar subgroup and short generators

```julia
K, embedding = to_oscar_subgroup(G, class)
raw = gens(K)
short = shortgens(K)
```

`embedding` is needed only to map elements internal to `K` back into the
ambient group. `shortgens(K)` already returns elements of the ambient FPGroup.

## 5. WSL, Jupyter, and loading the package

This section assumes no fixed username or machine path. The examples suppose
the repository is cloned as `~/ThreadedLowIndex`; substitute your actual path
if it is elsewhere.

Start Julia in the repository environment:

```bash
cd ~/ThreadedLowIndex
julia --project=.
```

Then load the package directly:

```julia
using ThreadedLowIndex
```

To load this unregistered local package from Jupyter's default Julia
environment, perform a development install once:

```julia
using Pkg
Pkg.develop(path=joinpath(homedir(), "ThreadedLowIndex"))
using ThreadedLowIndex
```

Check the path that was actually loaded:

```julia
pathof(ThreadedLowIndex)
```

For a temporary unregistered copy, direct inclusion is also possible:

```julia
include(joinpath(homedir(), "ThreadedLowIndex", "src", "ThreadedLowIndex.jl"))
using .ThreadedLowIndex
```

Normal use should prefer package loading with `using ThreadedLowIndex`, because
that allows the Oscar extension to load automatically. Direct `include` is
suitable only for temporary pure-Julia experimentation and does not use Julia's
normal package-extension loading path.

## 6. Common mistakes

### 6.1 Missing comma between keyword arguments

Incorrect:

```julia
low_index_table_classes(
    P,
    8;
    exact_index=8
    excluded_words=torsion,
)
```

Correct:

```julia
low_index_table_classes(
    P,
    8;
    exact_index=8,
    excluded_words=torsion,
)
```

### 6.2 Oscar constraints from the wrong parent

Incorrect:

```julia
excluded=[a, e, f] # these are elements of F
```

Correct:

```julia
ga, gb, gc, gd, ge, gf = gens(G)
excluded=[ga, ge, gf]
```

### 6.3 Treating task count as thread count

`ntasks=10` does not turn a single-threaded kernel into a ten-thread kernel.
Start Julia with `julia -t 4` first, then set `ntasks`.

### 6.4 Forgetting to check completion

Any code that uses `limits` or cancellation must check:

```julia
result.status.complete
result.status.reason
```

### 6.5 Assuming `gens(K)` is already short

`gens(K)` is a correct raw generating set for the subgroup, but it is not
guaranteed to be short. Use:

```julia
shortgens(K)
```

### 6.6 Treating a very large `max_index` like an ordinary array size

The complexity of low-index search comes mainly from the combinatorial search
tree, not just the number of rows in a coset table. A single table fitting in
memory does not imply that the search can finish in a reasonable time. When a
resource warning appears, first experiment with a smaller index,
`SearchLimits`, and checkpoints.

---

The remaining sections are intended primarily for low-level research, testing,
and downstream development.

## 7. Detailed high-level API reference

### 7.1 `PresentationData`

```julia
PresentationData(ngens, relators, gen_names)
```

Fields:

```julia
ngens::Int
relators::Vector{Word}
gen_names::Vector{String}
```

`ngens` accepts an integer count that fits safely in the platform `Int`.
`Bool`, negative values, and overflowing values are rejected. Relator words
are copied, validated, freely reduced, and deduplicated exactly.

### 7.2 `SearchProblem`

```julia
SearchProblem(
    presentation,
    max_index;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
)
```

Fields:

```julia
presentation::PresentationData
max_index::Int
exact_index::Union{Nothing,Int}
required_words::Vector{Word}
excluded_words::Vector{Word}
impossible::Bool
```

On 64-bit Julia, the field type `Int` is `Int64`. The `Int32` upper limit on
`max_index` comes from the compact coset-number backend, not from the Julia
field type.

### 7.3 `low_index_table_classes`

Pure-Julia signature:

```julia
low_index_table_classes(
    presentation::PresentationData,
    max_index::Integer;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)::LowIndexSearchResult
```

The Oscar overload uses group elements in `required` / `excluded`; all other
parameters have the same semantics.

### 7.4 `threaded_low_index_subgroup_classes`

```julia
threaded_low_index_subgroup_classes(
    G::Oscar.FPGroup,
    max_index::Integer;
    kwargs...,
)::LowIndexSearchResult
```

The word `threaded` in the name does not force parallelism. `ntasks=1` remains
serial.

### 7.5 `LowIndexSearchResult`

Fields:

```julia
classes::Vector{LowIndexTableClass}
stats::LowIndexStats
status::SearchStatus
```

It supports `length` and iteration, but not direct `result[i]` indexing.

### 7.6 `LowIndexTableClass`

Fields:

```julia
table::Matrix{Coset}
canonical_key::CanonicalKey
```

The public constructor checks rooted-standard numbering and recomputes the
canonical key.

### 7.7 `SearchStatus`

```julia
SearchStatus(complete, reason)
```

Stable reasons:

```text
:completed
:node_limit
:class_limit
:time_limit
:cancelled
:checkpointed
```

`complete` is true if and only if `reason == :completed`.

### 7.8 `LowIndexStats`

Main fields:

```text
nodes_visited
branch_attempts
assignments
forced_assignments
complete_candidates
valid_rooted_tables
conjugacy_classes_found
duplicates_removed
assignment_conflicts
relator_contradictions
required_contradictions
excluded_rejections
index_rejections
canonicalizations
max_depth
peak_nrows
seed_count
worker_tasks
julia_threads_available
elapsed_seconds
```

Counters use the platform `Int`, which is `Int64` on 64-bit Julia.

### 7.9 `SearchLimits`

```julia
SearchLimits(
    ;
    max_nodes=nothing,
    max_classes=nothing,
    max_time=nothing,
)
```

`max_nodes` and `max_classes` accept various `Integer` types and are safely
normalized to `Int`. `max_time` must be a finite, nonnegative real number.

### 7.10 Cancellation API

```julia
token = SearchCancellationToken()
cancel!(token)
is_cancelled(token)::Bool
```

The implementation uses `Threads.Atomic{Bool}` internally.

## 8. Word API

### 8.1 Types

```julia
const Letter = Int
const Word = Vector{Letter}
```

### 8.2 Functions

| API | Purpose |
|---|---|
| `inverse_letter(letter)` | Invert one generator letter |
| `inverse_word(word)` | Reverse the word and invert every letter |
| `free_reduce(word)` | Cancel adjacent inverse letters |
| `multiply_words(left, right)` | Concatenate and freely reduce |
| `validate_word(word, ngens)` | Validate the letter range |
| `word_to_string(word, names; compact=true)` | Format a readable string, using bounded power compression by default |

These functions do not mutate their input words. A letter that does not fit in
the platform `Int`, is zero, or cannot be negated safely raises
`ArgumentError`.

### 8.3 Compact and expanded rendering

```julia
names = ["g1", "g3", "g4"]
word = [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3]
word_to_string(word, names)
# "(g4*g1)^2*g3*g4*(g3^-1*g1^-1)^2*g4^-1"
word_to_string(word, names; compact=false)
# "g4*g1*g4*g1*g3*g4*g3^-1*g1^-1*g3^-1*g1^-1*g4^-1"
```

The default `compact=true` compresses only consecutive, letter-for-letter
identical integer subwords. It never uses presentation relators, commutation,
free reduction, cyclic shifts, or conjugacy, so expansion reproduces the input
word exactly. A compact string is never longer in UTF-8 bytes than its expanded
form. Empty words remain `1`; repeated positive or inverse letters use `g1^3`
or `g1^-3`; repeated multi-letter bases use `(g1*g3)^k`.

For lengths at most 64, rendering uses an exact LCP-backed interval dynamic
program with `O(n^3)` time and `O(n^2)` workspace. For longer words it scans
left to right and considers only periods `1:16`. The latter path performs at
most 136 candidate comparisons per scan position plus comparisons that extend
and consume matched blocks, giving `O(n + S)` time and constant working memory
apart from the final `S`-byte string. A repeated base longer than 16 may
therefore remain expanded. Set `compact=false` for the exact `0.1.0`
letter-by-letter output and its original exception behavior.

This is display-only: `purejulia_shortgens` still returns exactly the same
signed-integer words, in the same order and with the same lengths.

## 9. Coset-table and trail API

### 9.1 `Coset`

```julia
const Coset = Int32
```

`0` denotes an unknown table entry; active cosets use positive integers.
Keeping `Int32` is an intentional compact-storage design.

### 9.2 Column numbering

The fixed column order is:

```text
x1, x1^-1, x2, x2^-1, ...
```

```julia
col(1)              # 1
col(-1)             # 2
col(2)              # 3
invcol(3)           # 4
letter_from_col(4)  # -2
```

`col`, `invcol`, and `letter_from_col` check zero values, negative columns,
and integer overflow.

### 9.3 `SearchState`

```julia
state = SearchState(max_index, ngens)
```

Fields:

```julia
table::Matrix{Coset}
nrows::Int
```

Before allocating, the constructor checks that:

- `max_index` is positive and does not exceed the compact Coset limit;
- `2*ngens` is representable safely and fits in a trail column;
- row-count × column-count and byte-count arithmetic do not overflow the
  platform `Int`;
- large requests emit a resource warning.

### 9.4 Table operations

```julia
lookup(state, row, letter)
assign_existing!(state, row, letter, target)
create_and_assign!(state, row, letter, max_index)
copy_state(state)
first_undefined(state)
active_table_view(state)
active_table_copy(state)
```

`active_table_view` is a mutable view; `active_table_copy` is an independent
matrix.

### 9.5 `AssignmentStatus`

```text
AssignmentUnchanged
AssignmentApplied
AssignmentConflict
AssignmentIndexLimit
```

The type is an `AssignmentStatus::UInt8` enum.

### 9.6 Trail types and functions

```julia
UndoRecord(row::Int32, col::Int32, old_value::Int32)
TrailMarker(trail_length::Int, nrows::Int)
Trail(records::Vector{UndoRecord})
```

```julia
trail = Trail()
marker = mark_trail(state, trail)
create_and_assign!(state, trail, 1, 1, 3)
rollback!(state, trail, marker)
```

The eager trail capacity hint has a safe upper bound, so an extremely large
user count does not immediately attempt to reserve the same number of records.

## 10. Equation and propagation API

### 10.1 `EquationScanStatus`

```text
EquationSatisfied
EquationForced
EquationUnresolved
EquationContradiction
```

### 10.2 `EquationScanResult`

Fields:

```julia
status::EquationScanStatus
row::Int32
letter::Int
target::Int32
```

The last three fields carry assigned values only when the status is
`EquationForced`.

### 10.3 `scan_equation`

```julia
scan_equation(state, start, word, target)::EquationScanResult
```

This scans the equation `start^word = target` without mutating the state or
creating rows.

### 10.4 `PropagationStats`

Fields:

```text
passes
equation_scans
forced_assignments
assignment_conflicts
contradictions
relator_contradictions
required_contradictions
```

### 10.5 Propagation functions

```julia
stats = PropagationStats()
propagate!(state, problem, stats)
propagate_incremental!(state, problem, stats)
```

Trail overloads:

```julia
propagate!(state, problem, stats, trail)
propagate_incremental!(state, problem, stats, trail)
```

The return value `true` means a consistent fixpoint was reached; `false` means
a contradiction was found. Propagation connects only existing rows and does
not create new cosets.

## 11. Complete-table validation and canonical API

### 11.1 `ValidationReport`

Fields:

```julia
valid::Bool
reason::Symbol
row::Int
column::Int
word_index::Int
```

Stable invalid reasons:

```text
:dimension_mismatch
:zero_entry
:entry_out_of_range
:non_permutation
:inverse_mismatch
:relator_failure
:disconnected
:required_failure
:impossible_problem
:excluded_fixed_point
:max_index_exceeded
:exact_index_mismatch
:nonstandard_numbering
```

### 11.2 `trace_complete_word`

```julia
trace_complete_word(table, start, word)::Int
```

This acts from `start` through a complete table from left to right. Each table
entry encountered is range-checked before conversion to the platform `Int`.

### 11.3 `validate_complete_table`

```julia
report = validate_complete_table(
    table,
    problem;
    require_standard=false,
)
```

It checks dimensions, completeness, permutations, inverse consistency,
relators, transitivity, required constraints, excluded constraints, index, and
optional rooted-standard numbering.

### 11.4 Complete C2 table example

```julia
P = PresentationData(1, [[1, 1]], ["a"])
problem = SearchProblem(P, 2; exact_index=2)

table = Int32[
    2 2
    1 1
]

validate_complete_table(table, problem; require_standard=true).valid
trace_complete_word(table, 1, [1, 1]) # 1
```

### 11.5 Standardization and serialization

```julia
standardize_from_base(table, base)::Matrix{Coset}
serialize_table_row_major(table)::Vector{Coset}
lexless(left, right)::Bool
```

`serialize_table_row_major` explicitly serializes by rows. Julia's
column-major `vec(table)` is not a substitute.

### 11.6 `CanonicalKey`

```julia
CanonicalKey(nrows, ncols, data)
canonical_conjugacy_key(table)::CanonicalKey
```

Fields:

```julia
nrows::Int
ncols::Int
data::Vector{Coset}
```

The constructor copies the data and checks dimension multiplication and the
Coset range of every entry. Keys support content equality, hashing, and
ordering.

## 12. Schreier, short-generator, and permutation-action API

### 12.1 Index and ambient generator count

```julia
subgroup_index(class)::Int
number_of_generators(class)::Int
```

When Oscar introduces a same-name conflict, write:

```julia
ThreadedLowIndex.number_of_generators(class)
```

### 12.2 `CosetTree`

```julia
tree = coset_tree(class.table)
tree.parent
tree.parent_letter

coset_representatives(class)::Vector{Word}
```

`coset_tree` builds a BFS tree rooted at row 1 using the fixed column order.

### 12.3 Schreier and short generators

```julia
schreier_generators(class)::Vector{Word}
purejulia_shortgens(P, class)::Vector{Word}
```

### 12.4 Generator permutations

```julia
permutations = generator_permutation_vectors(class)
```

They satisfy:

```julia
permutations[g][row] == class.table[row, col(g)]
```

### 12.5 Independent permutation-action validation

```julia
problem = SearchProblem(P, 8; excluded_words=torsion)

verify_generator_permutation_action(permutations, problem)
verify_generator_permutation_action(class, problem)
```

This directly checks permutation structure, index, relators, transitivity, and
constraints without calling the partial-table search.

## 13. Oscar boundary API

### 13.1 `presentation_data`

```julia
presentation_data(G::Oscar.FPGroup)::PresentationData
```

Only public Oscar interfaces are used to extract the finite presentation.

### 13.2 `word_from_oscar_element`

```julia
word_from_oscar_element(
    G::Oscar.FPGroup,
    element::Oscar.FPGroupElem,
)::Word
```

This requires `Oscar.parent(element) === G`.

### 13.3 `word_to_oscar_element`

```julia
word_to_oscar_element(
    G::Oscar.FPGroup,
    word::AbstractVector{<:Integer},
)::Oscar.FPGroupElem
```

It first validates the letter range. An empty word returns `one(G)`.

### 13.4 `to_oscar_subgroup`

```julia
to_oscar_subgroup(G, class) -> (K, embedding)
```

It does not automatically solve the general word problem for a finitely
presented group in order to delete redundant generators that may happen to be
the identity.

### 13.5 `shortgens`

```julia
shortgens(K::Oscar.SubFPGroup)
shortgens(G::Oscar.GAPGroup)
shortgens(G::Oscar.FinGenAbGroup)
shortgens(G::Oscar.Group)
```

- `SubFPGroup`: finite-presentation/Tietze simplification followed by Nielsen
  shortening;
- `GAPGroup` and `FinGenAbGroup`: Oscar's `small_generating_set`;
- other Oscar `Group` implementations: fall back to `gens`.

## 14. Checkpoint API

### 14.1 Format and types

```julia
CHECKPOINT_FORMAT_VERSION
CheckpointMetadata
SearchCheckpoint
```

Metadata fields:

```julia
format_version::Int
seed_target::Int
total_seeds::Int
completed_seeds::Int
```

### 14.2 Creation and advancement

```julia
create_search_checkpoint(problem; seed_target=32, incremental=true)
create_search_checkpoint(P, max_index; kwargs...)

advance_search_checkpoint!(
    checkpoint;
    max_seeds=nothing,
    backend=:trail,
)
```

`seed_target` is the desired frontier size and does not guarantee exactly that
many seeds. A huge frontier emits a resource warning, and the capacity hint
itself has a safe upper bound.

### 14.3 Reading results and resuming

```julia
checkpoint_result(checkpoint; verify_results=true)
resume_search(
    checkpoint;
    max_seeds=nothing,
    backend=:trail,
    verify_results=true,
)
```

### 14.4 Stable reading and writing

```julia
write_search_checkpoint(io_or_path, checkpoint)
read_search_checkpoint(io_or_path)::SearchCheckpoint
```

The format magic is `TLIXCP1`. It uses fixed-width little-endian integers,
UTF-8 strings, and row-major tables rather than Julia `Serialization`. Every
written `UInt8`/`UInt64`/`Int64` field is range-checked first. Reading checks
count multiplication, table dimensions, and available payload.

## 15. Complete exported API index

### 15.1 Words and presentations

```text
Letter
Word
inverse_letter
inverse_word
free_reduce
multiply_words
validate_word
word_to_string
PresentationData
SearchProblem
```

### 15.2 Main search, results, and control

```text
low_index_table_classes
threaded_low_index_subgroup_classes
LowIndexTableClass
LowIndexSearchResult
LowIndexStats
SearchStatus
SearchLimits
SearchCancellationToken
cancel!
is_cancelled
```

### 15.3 Oscar boundary

```text
presentation_data
word_from_oscar_element
word_to_oscar_element
to_oscar_subgroup
shortgens
```

### 15.4 Coset tables and trail

```text
Coset
SearchState
AssignmentStatus
AssignmentUnchanged
AssignmentApplied
AssignmentConflict
AssignmentIndexLimit
col
invcol
letter_from_col
lookup
assign_existing!
create_and_assign!
copy_state
first_undefined
active_table_view
active_table_copy
UndoRecord
TrailMarker
Trail
mark_trail
rollback!
```

### 15.5 Validation and canonicalization

```text
ValidationReport
trace_complete_word
validate_complete_table
CanonicalKey
standardize_from_base
serialize_table_row_major
lexless
canonical_conjugacy_key
```

### 15.6 Schreier and actions

```text
subgroup_index
number_of_generators
CosetTree
coset_tree
coset_representatives
schreier_generators
purejulia_shortgens
generator_permutation_vectors
verify_generator_permutation_action
```

### 15.7 Equations and propagation

```text
EquationScanStatus
EquationSatisfied
EquationForced
EquationUnresolved
EquationContradiction
EquationScanResult
scan_equation
PropagationStats
propagate!
propagate_incremental!
```

### 15.8 Checkpoints

```text
CHECKPOINT_FORMAT_VERSION
CheckpointMetadata
SearchCheckpoint
create_search_checkpoint
advance_search_checkpoint!
checkpoint_result
resume_search
write_search_checkpoint
read_search_checkpoint
```
