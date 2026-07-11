# TLIXCP1 checkpoint format

Stage 17 defines a stable binary format for deterministic seed-frontier
checkpoints. It is independent of Julia's `Serialization` stdlib, object
layout, machine word size, and dictionary iteration order.

## Encoding rules

- Magic bytes are ASCII `TLIXCP1` followed by newline.
- The format version is an unsigned 64-bit integer, currently `1`.
- All integers are fixed-width little-endian values.
- Signed word letters and table entries use two's-complement signed 64-bit
  encoding. Table entries are range-checked into `Int32` when read.
- Elapsed time is the little-endian IEEE-754 `Float64` bit pattern.
- Strings are a byte length followed by validated UTF-8 bytes.
- Words, vectors, tables, classes, and seeds are length-prefixed.
- Tables are stored in explicit row-major order.
- Collected classes are sorted by `(index, canonical_key)` before writing.
- Pending seeds retain deterministic frontier order.

## Logical record order

1. magic and version;
2. requested frontier size, total seeds, and completed seeds;
3. incremental/reference propagation flag and accumulated elapsed time;
4. normalized pure Julia presentation and search constraints;
5. validated completed rooted witnesses;
6. logical search and propagation counters;
7. pending prepared seeds, including depth and active partial table.

Canonical keys are recomputed from completed witnesses when reading rather
than trusted from the file.

## Validation on read

Before allocating length-prefixed arrays, the reader checks integer
multiplication, the remaining payload for seekable file/IOBuffer inputs, the
compact coset row bound, and the expected presentation-specific table column
count. It then rejects unsupported versions, malformed flags, invalid UTF-8,
inconsistent metadata counts, duplicate or invalid result classes, bad table
dimensions or entries, non-rooted seeds, inverse-inconsistent seeds,
contradictory seeds, seeds not at a propagation fixpoint, unsafe partial
excluded paths, trailing bytes, and inconsistent statistics.

## Compatibility policy

Writers emit only the current version. Readers accept only versions whose
layout they implement exactly; they never guess a newer layout. A future
incompatible layout must use a new version and document an explicit migration
path. This is a format-compatibility promise, not a resource-limit guarantee
for adversarially large files.
