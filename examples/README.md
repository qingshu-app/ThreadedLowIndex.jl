# Deterministic examples

Run from the package root:

```bash
julia --project=. examples/basic.jl
julia --project=. examples/constraints.jl
julia --project=. examples/checkpoint.jl
julia --project=. examples/gap_six_generator.jl
```

`examples/oscar.jl` additionally requires Oscar. The six-generator example
uses `ntasks=4`; the smaller examples fix `ntasks=1`. They print deterministic
mathematical data and omit elapsed-time metadata.
