# 200 finite-presentation differential validation

- Julia version: 1.12.6
- Julia threads: 4
- Julia task count per case: 4
- GAP version: 4.16dev
- Cases: 200 across 13 presentation families
- High-bound cases: 10, all bounds at most 30
- Total matched subgroup classes: 139917
- Key-set mismatches: 0
- Julia total search seconds: 3.047428392
- GAP summed public enumeration seconds: 24.593
- GAP-enumeration/Julia time ratio: 8.070082980312405
- GAP summed per-case generation/export seconds: 43.483000000000004
- Per-case GAP/Julia time ratio: 14.26875201207353
- GAP subprocess seconds (one persistent batch): 52.745397009
- GAP end-to-end parse/validation seconds: 56.57564653
- End-to-end GAP/Julia time ratio: 18.565045426012425
- High-bound Julia seconds: 3.035138014
- High-bound GAP public enumeration seconds: 24.547
- High-bound GAP-enumeration/Julia time ratio: 8.087605863975053
- High-bound GAP generation/export seconds: 43.27400000000001
- High-bound GAP/Julia time ratio: 14.257671249344382

Every case compares the complete canonical-key set through its configured bound. The TSV also records the first three deterministic classes for manual inspection.
Julia timing covers the four-task search plus independent result validation. GAP per-case timing covers presentation construction, public low-index enumeration, coset-table extraction, and protocol output. GAP end-to-end additionally includes its one persistent subprocess and Julia-side parsing/independent validation.
