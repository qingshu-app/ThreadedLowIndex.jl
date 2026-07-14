# Algorithm architecture

## Current status

After stage 18 release hardening, the pure Julia core includes signed words, validated problems,
inverse-consistent partial tables, bidirectional equation scanning, reference
and incremental fixpoint propagation, an independent complete-table
validator, rooted-standard search with copy and trail state backends,
complete-result conjugacy deduplication, deterministic task-owned parallel
search, statistics/status results, and Schreier/permutation output. Oscar is
confined to the optional extension, while Julia exhaustive enumeration and GAP
public APIs remain test-only result oracles.

The correctness-oriented implementation and release assets have passed their
documented gates. The project is released under the MIT License; licensing does
not weaken the README's AI-development and correctness warning.

## Incremental propagation

Full-rescan `propagate!` remains the correctness reference. The default search
uses task-owned equation and forced-assignment queues. An immutable occurrence
index maps each generator to relator and required-word indices. Every equation
is scanned once when a node is entered; a newly applied assignment requeues
only equations containing its generator. Relator equations are conservatively
requeued at every active row. Queue storage is cleared and reused between
nodes, and trail writes use the same rollback path as reference propagation.

Presentation, required, and excluded words are compiled to table-column
numbers once per search. Public equation and table APIs still validate every
argument. The search kernel uses compiled words only after problem and state
boundary checks establish the row and column ranges; `@inbounds` is restricted
to those internal loops.

The worklist changes scheduling only. It neither creates rows nor removes any
branch target. `incremental=false` selects full-rescan propagation and disables
the Stage-16 partial pruning for end-to-end regression comparisons.

## Low-risk partial pruning

An excluded word is a contradiction in a partial table only when every edge
of its path from some active row is already known and the final row equals the
start. If any edge is unknown, no conclusion is drawn. For exact-index search,
a complete table of the wrong size is rejected before invoking the general
validator. The validator reads the active-table view with task-owned
permutation, reachability, and queue buffers. Only a candidate that passes is
copied into result-owned storage. These checks do not inspect partial canonical
forms or alter the rooted-standard augmentation target set.

## Controlled termination and streaming

Serial searches check node, distinct-class, wall-clock, and cancellation
controls only at node boundaries. No partial assignment is externally visible.
A class callback runs synchronously only after independent complete-table
validation and insertion of a new canonical key. It receives an owned copy, so
callback mutation cannot alter the collector. The final result is iterable in
deterministic sorted order. Any controlled stop returns `complete=false` with a
specific reason.

## Checkpoint completeness argument

Checkpoint creation uses the deterministic breadth-first seed frontier from
parallel search. Every seed is a propagated, consistent, incomplete state at a
disjoint rooted-standard subtree. Prefix terminal results are retained before
the frontier is persisted. Advancing a checkpoint searches whole seed
subtrees, merges their complete classes, and removes exactly those seeds from
the pending prefix. Thus:

```text
prefix terminal subtrees
  union completed persisted seeds
  union pending persisted seeds
  == original complete rooted-standard search tree
```

Serialization does not renumber or canonicalize partial states. On read, every
seed is checked for rooted numbering, inverse consistency, incompleteness,
propagation fixpoint, and partial-excluded safety. Completed witnesses pass the
independent validator again. Resume with copy or trail storage therefore
preserves the same key set and required rooted-witness semantics as direct
search.

## Independent exhaustive permutation oracle

The test-only oracle enumerates ordered generator-permutation tuples in
`S_n^r` for a fixed exact degree. It independently implements permutation
generation, inversion, word evaluation, relator checks, transitivity, and
required/excluded constraints. Only after a complete action passes those
checks is it converted to a table and mapped to the package canonical key.

The oracle does not call partial-table search, propagation, branch selection,
or the complete-table validator. A `max_cases` guard rejects instances whose
estimated `factorial(n)^r` tuple count is too large. Stage 7 establishes the
first correctness milestone, compared separately at every tested exact index:

```text
serial Julia search keys == pure Julia exhaustive permutation keys
```

## Complete-result conjugacy keys

For each complete transitive table, every row is considered as a possible new
base. Each rerooted action is standardized by fixed column-order discovery and
serialized explicitly in row-major order. The lexicographically least complete
serialization, together with its dimensions, is the canonical key. Keys use
content equality and hashing; a hash value alone is never treated as proof of
equality.

Canonicalization is performed only after the independent validator accepts a
complete table. It does not inspect partial search states and does not prune
the search tree.

## Canonical key versus rooted witness

The base producing the least canonical serialization may not satisfy a
required constraint. Therefore the canonical reroot is used only to construct
the key. The stored result table remains an actual rooted-standard witness
found by search, whose row `1` satisfies every required word. If several valid
rooted witnesses have the same key, the collector keeps the one with the least
row-major serialization. Final classes are sorted by `(index, canonical_key)`.

## Rooted-standard serial augmentation

The serial search always branches on the first unknown active-table entry in
row-major order. It tries every existing target `1:nrows` in ascending order,
then, if the effective index bound permits, tries exactly the new target
`nrows + 1`. Propagation only connects existing rows. Under the copy backend
each branch owns a copied state; the trail backend restores one task-owned
state to a marker after each child. Complete candidates from both backends must
pass the independent validator with rooted standard numbering enabled.

Production search checks rooted numbering at entry, at generated and consumed
seed boundaries, and through complete-candidate validation. A task-local
internal audit mode additionally checks every DFS node before and after
propagation; the exhaustive and threading tests enable that mode without
adding production hot-path work.

## Pure Julia short generators

Schreier words are written once into freely reduced target buffers. Exact
single-occurrence Tietze elimination reuses each substitution inverse for the
whole round. Nielsen candidates retain the original deterministic order and
lexicographic tie-break, but are represented as virtual reduced products while
their length and ordering are scored. Only the chosen candidate is materialized.
These changes affect allocation and runtime only. The 200-presentation gate
compares every returned word exactly and independently checks subgroup
containment in both directions for all 139,917 classes. The separate fresh
100-presentation gate compares complete pure-Julia/Oscar rooted payloads and
complete GAP canonical-key sets for another 36,104 classes, and retains the
first three shortened generating sets per presentation for inspection.

## Why stage 5 does not merge coincidences

Suppose the new-target branch at the first unknown cell creates row
`nrows + 1`, but a later relation would force that row to equal an older row
`j`. At the original branch cell, the search has already enumerated the branch
whose target was exactly `j`. That earlier branch represents the corresponding
smaller table directly, so rejecting the later conflicting new-row branch does
not omit it.

This argument depends on all of the following invariants:

1. the branch cell is always the first row-major unknown entry;
2. every existing target is enumerated;
3. the only new target is `nrows + 1`;
4. propagation never creates rows;
5. the augmentation rule is not replaced by a heuristic.

Changing any of these conditions requires a new completeness argument.

## Data flow

The core data flow is:

```text
pure Julia presentation
    -> pure Julia coset-table search
    -> independently validated complete actions
    -> conjugacy-class representatives and result metadata
```

The optional Oscar package extension translates Oscar finitely presented
groups at the boundary. It passes plain Julia presentation data into the core
and may explicitly translate completed results back. Oscar objects are not
stored in search states or worker data.

GAP is not part of this data flow. Tests use only GAP public low-index APIs as
an external complete-result oracle, as specified in `ORACLE_TESTING.md`.

## Bounded power formatting

`word_to_string` changes display only; it never changes the signed-integer
word. For `n <= 64`, an `n^2` `UInt8` LCP table makes a proposed period
test constant-time. The interval dynamic program has `n(n + 1)/2` states and
tests every split and divisor period once, for `O(n^3)` time and `O(n^2)`
workspace. At `n = 64` this means 2,080 intervals, 4,096 LCP cells, and 43,680
split candidates. Plans contain only kind/argument metadata; an explicit stack
writes the selected expression without recursively enumerating alternatives.

For `n > 64`, the formatter scans left to right and considers periods at most
16. A `UInt64` candidate mask compares the first letter against the 16 possible
period offsets without changing their priority. Only a set bit triggers the
remaining `p - 1` comparisons. Thus the worst candidate work at one position
is still

```text
16 + (0 + 1 + ... + 15) = 136
```

letter comparisons. Extending a successful period consumes the matched input,
so extension comparisons total at most `n`. The detection bound is therefore
`137n`; validation, byte sizing, and output add `O(n + S)` for an `S`-byte
result. The writer starts with one fixed 128 KiB contiguous byte buffer, grows
it geometrically by 2x, and converts that same buffer to the final string. Its
non-output control state is constant and amortized allocation is `O(S)`. No
hash, recursion, backtracking, or presentation relation participates in
compression.

## Gated correctness structure

The implementation was added in separately gated pieces:

1. signed-integer words and presentation validation;
2. partial coset tables with inverse-consistent assignment;
3. equation scanning and fixpoint propagation;
4. a direct complete-table validator independent of propagation;
5. serial standard-augmentation search;
6. canonical conjugacy keys separated from rooted witnesses;
7. independent exhaustive and GAP-based result oracles;
8. OSCAR conversion and, only after serial correctness is established,
   task-owned parallel search.

The fixed right-action, column, constraint, and rooted-numbering conventions are
specified in `INVARIANTS.md`.

## Deliberately absent from the correctness-oriented release

There is no partial canonical form, lexicographic partial augmentation,
partial conjugacy pruning, changed first-undefined branch heuristic, adaptive
seed splitting, or work stealing. Those candidates remain disabled because no
new canonical-augmentation completeness proof has been supplied, and required
constraints attach semantics to the rooted witness rather than an arbitrary
reroot. The exhaustive and GAP oracles remain test-only and add no runtime
dependency to the core package.
