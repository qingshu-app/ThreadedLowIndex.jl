# Changelog

All notable changes to this project will be documented here.

## [0.1.0] - 2026-07-12

### Added

- Pure Julia low-index table search with independent validation and complete
  conjugacy classification.
- Required/excluded constraints, exact-index search, deterministic statistics,
  and explicit partial/completion status.
- Pure Julia exhaustive permutation oracle and public-interface GAP
  differential tests.
- Optional Oscar presentation, word, subgroup, and permutation-action boundary.
- Deterministic task-owned parallel search, trail rollback, incremental
  propagation, and conservative low-risk pruning.
- Cooperative serial limits/cancellation, class callbacks, iterable results,
  and versioned `TLIXCP1` checkpoint/resume.
- Release CI matrix, fixed-seed randomized tests, deterministic examples,
  layering audit, and benchmark baseline tooling.
- Pure Julia `purejulia_shortgens(presentation, class)` using independent
  Reidemeister--Schreier rewriting, Tietze elimination, and integer-word
  Nielsen shortening.
- Conservative allocation optimizations at the validated result-collector
  boundary and in owned Tietze substitution trimming, retained only after
  exact-output and end-to-end benchmark gates.
- A retained 200-presentation audit covering 139,917 classes and a disjoint
  fresh 100-presentation, ten-thread Julia/Oscar/GAP audit covering another
  36,104 matched classes.
- Paired Chinese and English READMEs plus complete corresponding Chinese and
  English usage/API manuals, with structural and executable-example parity
  checks in the core regression suite.

### License

- Released under the MIT License with the project-based copyright holder
  `ThreadedLowIndex.jl contributors`.
- Added an explicit README warning that the complete project was developed with
  ChatGPT/Codex and carries no correctness guarantee.
