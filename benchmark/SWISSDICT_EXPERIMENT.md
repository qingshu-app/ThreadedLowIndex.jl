# SwissDict isolation experiment

`DataStructures.SwissDict` was evaluated as the only runtime-dependency
candidate and rejected. Both sides used the same optimized source and differed
only in the internal `ResultCollector` dictionary. Serial workloads used seven
alternating samples and the threaded workload used five; every complete result
signature and structural-statistics signature matched.

| workload | `Dict` median (s) | `SwissDict` median (s) | `Dict`/`SwissDict` | allocation ratio |
|---|---:|---:|---:|---:|
| F2 exact index 8, trail | 0.596015056 | 0.627773077 | 0.9494 | 1.0000 |
| F2 exact index 8, four tasks | 0.397732441 | 0.409877586 | 0.9704 | 1.0000 |
| commutator-square, bound 10 | 0.807220803 | 0.811458695 | 0.9948 | 0.9211 |
| six-generator excluded, bound 8 | 0.013104495 | 0.012992734 | 1.0086 | 0.9256 |

No workload reached the required 10% end-to-end improvement, and the main F2
serial workload regressed by about 5.3%. The experiment was therefore fully
reverted; the package retains zero new runtime dependencies.
