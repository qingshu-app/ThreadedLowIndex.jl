# Mathematical and search invariants

This document fixes the conventions used by ThreadedLowIndex.jl. They are part
of the correctness specification and must not be changed casually after stage
0.

## Right cosets and right actions

For a target subgroup `K ≤ G`, rows represent right cosets `K t_i`. A table
entry

```text
table[i, col(x)] = j
```

means `(K t_i)x = K t_j`, equivalently `i^x = j`.

## Words and action order

An internal word is a vector of nonzero signed generator indices. For example,
`[1, 2, -1]` denotes `x₁ x₂ x₁⁻¹`. Its letters act from left to right:

```text
row --x₁--> row₁ --x₂--> row₂ --x₁⁻¹--> row₃
```

Words are never reversed when evaluated.

## Column order

Columns always have the order

```text
x₁, x₁⁻¹, x₂, x₂⁻¹, ..., xᵣ, xᵣ⁻¹.
```

The fixed maps are

```text
col(+i)       = 2i - 1
col(-i)       = 2i
invcol(2i-1)  = 2i
invcol(2i)    = 2i - 1
```

`letter_from_col` is the inverse of `col` on valid inputs.

## Base row and constraints

Row `1` represents `K`. Thus `1^w = 1` exactly when `w ∈ K`.

- A required word `h` means `1^h = 1`.
- An excluded word `w` means `i^w ≠ i` for every row `i`; equivalently, `K`
  contains no conjugate of `w`.

## Complete legal tables

A complete table with `n` active rows is legal only when all of the following
hold:

1. every active entry is nonzero and belongs to `1:n`;
2. positive and inverse columns are mutually consistent;
3. every positive-generator column is a permutation of `1:n`;
4. every relator closes at every row;
5. every row is reachable from row `1`;
6. the requested maximum or exact index condition holds;
7. every required word fixes row `1`;
8. no excluded word fixes any row.

## Rooted standard numbering

Raw search tables use the following standard augmentation convention:

1. initially only row `1` exists;
2. the branch cell is the first unknown entry in row-major order;
3. existing targets are tried in the order `1, …, nrows`;
4. the only permitted new target is `nrows + 1`;
5. row numbers may not be skipped;
6. propagation never creates a row;
7. each new row is created as a generator image of an existing row.

Consequently every active row remains reachable from row `1`.

## No coincidence merging

The search rejects a branch if a newly created row is later forced to equal a
different existing row. It does not merge rows. The
corresponding smaller table is covered by the earlier branch that selected that
existing target only while all of these conditions remain true:

1. branching always uses the first row-major unknown entry;
2. every existing target is enumerated;
3. at most the single target `nrows + 1` is created;
4. propagation creates no rows;
5. the standard augmentation rule is unchanged.

Any later change to branch-cell selection or augmentation requires a new
completeness argument before it may be adopted.
