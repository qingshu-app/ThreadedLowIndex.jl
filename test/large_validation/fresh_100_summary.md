# Fresh 100-presentation Julia/Oscar/GAP comparison

- Julia version: 1.12.6
- Julia threads: 10
- Julia task count per search: 10
- Oscar version: 1.7.3
- GAP version: 4.16dev
- Cases: 100
- Presentation families: 17
- High-bound cases: 10
- High bounds: 30,24,15,24,18,15,20,15,30,15
- Total matched subgroup classes: 36104
- Pure/Oscar payload mismatches: 0
- Pure/GAP canonical-key mismatches: 0

## Search timing totals

- Pure ThreadedLowIndex seconds: 3.503250943
- Oscar-wrapper ThreadedLowIndex seconds: 3.5142636619999994
- GAP public enumeration seconds: 24.326999999999998
- GAP-enumeration / pure-Julia ratio: 6.944121444856484
- GAP-enumeration / Oscar-wrapper ratio: 6.922360511264337
- GAP per-case build/enumerate/export seconds: 31.092
- GAP-case / pure-Julia ratio: 8.875184937044345
- GAP-case / Oscar-wrapper ratio: 8.84737259079339
- GAP persistent subprocess seconds: 36.138487618
- GAP end-to-end parse/validation seconds: 37.800480431
- GAP end-to-end / pure-Julia ratio: 10.79011496636597
- GAP end-to-end / Oscar-wrapper ratio: 10.756301765214566
- GAP zero-millisecond enumeration cases: 55
- Median nonzero per-case GAP/pure ratio: 1.6979197087728117
- Median nonzero per-case GAP/Oscar ratio: 1.274703758846444

## High-bound subset

- Pure ThreadedLowIndex seconds: 3.4199486340000003
- Oscar-wrapper ThreadedLowIndex seconds: 3.4146019309999995
- GAP public enumeration seconds: 24.239000000000004
- GAP generation/export seconds: 30.905
- GAP-enumeration / pure-Julia ratio: 7.087533350362011
- GAP-enumeration / Oscar-wrapper ratio: 7.098631257700184
- GAP-case / pure-Julia ratio: 9.036685432275998
- GAP-case / Oscar-wrapper ratio: 9.05083539004184

## Regular 90-case subset

- Pure ThreadedLowIndex seconds: 0.083302309
- Oscar-wrapper ThreadedLowIndex seconds: 0.09966173100000002
- GAP public enumeration seconds: 0.08800000000000001
- GAP generation/export seconds: 0.18700000000000003
- GAP-enumeration / pure-Julia ratio: 1.056393286769518
- GAP-enumeration / Oscar-wrapper ratio: 0.8829868708581832
- GAP-case / pure-Julia ratio: 2.244835734385226
- GAP-case / Oscar-wrapper ratio: 1.8763471005736394

## Non-search Oscar costs

- Oscar FP-group construction seconds: 0.09245131799999999
- First-three Oscar subgroup conversion seconds: 0.6313477740000001

Pure and Oscar-wrapper timings both cover the same 10-task trail search and independent result validation. The Oscar-wrapper time also includes public presentation extraction, but excludes the separately reported construction of the input Oscar FPGroup. GAP public-enumeration timing is measured inside GAP around its public low-index subgroup enumeration; GAP per-case timing additionally includes presentation construction and coset-table export.
Every row compares the complete canonical-key set through the configured bound. The first three deterministic subgroup classes and their pure-Julia/Oscar generator words are retained in the TSV for manual inspection.
