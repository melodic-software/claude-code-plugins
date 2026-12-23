# Worker notes

The worker polls the `jobs` queue every `5` seconds and runs up to `4` jobs at
once. It logs at level `warn`.
