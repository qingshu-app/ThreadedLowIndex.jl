# Bounded power-formatting benchmark

Date: 2026-07-14

This report records the acceptance run for the `0.2.0`
`word_to_string(word, names; compact=true)` change. The retained executable
harness is `benchmark/word_formatting_benchmark.jl`; every raw sample is in
`benchmark/word_formatting_results.tsv`.

## Environment

- Julia 1.12.6, official build;
- Windows x86-64;
- AMD Ryzen AI 9 H 365, 20 logical CPUs;
- 4 default Julia threads;
- LLVM 18.1.7.

The timing gate uses Base `@timed` and `Statistics.median`. Full-corpus modes
are warmed up and run seven times in rotating order. Adversarial sizes are run
in alternating ascending/descending order. Each adversarial timing batch
processes at least 2,000,000 letters and is adaptively repeated for about
0.2 seconds; the five within-round growth ratios are paired before taking
their median. This avoids comparing measurements made under different CPU
frequency states without weakening the fixed 12x threshold.

## Fixed corpus

The workload contains 200 finite presentations, 139,917 subgroup classes, and
1,250,037 `purejulia_shortgens` words.

| Mode | Median seconds | Median allocated bytes |
|---|---:|---:|
| Frozen `0.1.0` baseline | 0.5610000 | 553,800,912 |
| Local legacy implementation | 0.6504134 | 553,800,928 |
| `compact=false` | 0.3630194 | 209,244,368 |
| `compact=true` | 1.0213834 | 651,403,165 |

The compact path is 1.8206x the frozen time, adds 0.4603834 seconds, and uses
1.1762x the frozen allocation: all are inside the 2.0x, +0.75 second, and
1.5x gates. `compact=false` is byte-for-byte equal to the legacy output while
using 0.5581x its local time and 0.3778x its allocations.

The no-repeat subset contains 655,873 words. Its compact path took
0.2428326 seconds versus 0.3623409 seconds for the local legacy formatter, a
0.6702x ratio and therefore below the 1.25x gate.

## Adversarial scaling

The retained inputs cover lengths `10^3`, `10^4`, `10^5`, and `10^6` for:

- one repeated letter;
- periods 2, 16, and 17;
- period candidates that fail at the last compared letter;
- words with no repeated integer letters.

Every adjacent input length is ten times the previous one. The largest paired
median time growth was 11.8396x (`period_17`, `10^4` to `10^5`); the largest
allocation growth was 10.2163x (`no_repeat`, `10^5` to `10^6`). Both remain
below the mandatory 12x ceiling. The period-17 case stays expanded as designed
because the long-word period window ends at 16.

## Correctness linkage

`test/large_validation/run_word_formatting_200.jl` separately checks that:

- the class count is exactly 139,917;
- the word count is exactly 1,250,037;
- the raw shortgens SHA-256 remains
  `588515d95ea5b4f4c354f8014b36a925bd7fbb63f93da7d3705fa20a6b6d75ca`;
- every compact string expands letter-for-letter to its original integer word;
- no compact string uses more UTF-8 bytes than expanded output;
- `compact=false` matches the `0.1.0` formatter;
- serial and threaded per-word hashes agree.

The retained 1-, 4-, and 10-thread result files all record the same formatting
checksum,
`70fbf8b0fb9f7b7f79c66dbf3e3999991fd5aefecc6ccff612d34408d1db5010`,
with zero round-trip, size, compatibility, or threaded mismatches.

These measurements are environment-specific performance evidence, not a
mathematical correctness proof.
