# Known limitations

- Search is correctness-oriented and there is no universal speedup guarantee.
  The retained fresh 100-presentation run measured a 6.944x ratio between GAP
  public-enumeration time and pure-Julia search time (7.088x on the ten
  high-bound cases), while the regular 90-case subset was close to parity.
  These results are environment- and corpus-specific; see
  `../test/large_validation/fresh_100_summary.md` for exact timing scopes.
- Limits, cancellation, and `on_class` require `ntasks=1`; deterministic
  partial parallel classifications are not implemented.
- Cancellation and time limits are cooperative node-boundary checks and do not
  preempt a propagation scan already in progress.
- `max_index` is normalized to the platform `Int` (`Int64` on supported
  64-bit systems), but the compact coset-table backend stores row numbers as
  `Int32`. Requests above `typemax(Int32)` warn and are rejected before
  allocation. A 64-bit coset-table backend is not implemented.
- Checkpoints commit whole deterministic seed subtrees, not arbitrary DFS stack
  frames. `TLIXCP1` validates count arithmetic, dimensions, and remaining
  payload before array allocation, but does not impose an absolute byte quota
  on a genuinely huge, structurally valid file.
- Partial canonical/conjugacy pruning, changed first-undefined branching,
  adaptive seed splitting, and work stealing remain disabled.
- Parallel speedup depends on presentation, frontier balance, Julia version,
  thread count, operating system, CPU, and thermal state.
- Oscar support is tested against Oscar 1.7.x and is an optional extension.
- GAP and Oscar oracle/integration suites require external installations and
  are intentionally separate from core-only loading.
- For words longer than 64 letters, readable power compression tests only
  periods from 1 through 16. Longer repeated bases may remain expanded. This
  bounded display heuristic preserves strict linear complexity and never
  changes the underlying signed-integer word.
- The package has not been registered in Julia's General registry.
- The complete implementation, tests, and documentation were generated and
  iterated with ChatGPT/Codex. Passing tests do not constitute a proof of
  mathematical correctness; independent verification remains necessary for
  important results.
