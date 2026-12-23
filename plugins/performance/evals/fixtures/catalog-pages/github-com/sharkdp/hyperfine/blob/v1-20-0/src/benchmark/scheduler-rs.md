# Fixture page for https://github.com/sharkdp/hyperfine/blob/v1.20.0/src/benchmark/scheduler.rs

- Do not compare hyperfine's grouped arms; interleave the arms in rounds outside hyperfine (go-faster times through the plugin's `ab.sh`, which at its default concurrency of 1 interleaves the arms and randomizes their order within each iteration, as fixed-order-interleaving prescribes) and store the run's conditions beside each result
