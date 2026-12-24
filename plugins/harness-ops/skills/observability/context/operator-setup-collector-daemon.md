# Operator setup: machine-owned telemetry services

Parent: [`operator-setup.md`](operator-setup.md). Pipeline detail:
[`otel-pipeline.md`](otel-pipeline.md).

## Ownership boundary

The plugin reads and maintains Claude Code telemetry; it does not own long-running processes.
Your own machine provisioning supplies both parts of the local telemetry plane:

- the `otelcol-contrib` Windows service and its installed configuration (the
  `otel_collector_config_ref` option, shown in `SKILL.md`), with a file exporter for each store
  file in [`operator-setup.md`](operator-setup.md) "Pipeline (summary)";
- optionally, a standalone Aspire dashboard container, declared in a compose file (the
  `otel_dashboards_compose_ref` option).

The Collector is a per-machine singleton that listens on loopback (`127.0.0.1:4317` and
`:4318`). The official Windows MSI installs it as a Windows service. Set `CC_OTEL_STORE` to the
absolute directory its file exporters write to. A boot-time service is available before sign-in,
so a per-user scheduled task or a SessionStart process spawner for the Collector would only
duplicate it. Do not create either.

The dashboard is an optional in-memory viewer. The commands in these docs expect it on loopback
(`http://127.0.0.1:18888`, OTLP gRPC `127.0.0.1:18889`). Claude sessions must not create, replace,
or remove its container.

## Health and repair

Read-only checks do not require elevation:

```powershell
Get-Service -Name otelcol-contrib
Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 4318 -State Listen
docker ps --filter "publish=18888"
```

Expected state is a running `otelcol-contrib` service, a loopback listener on `:4318`, and, when
you run the optional dashboard, a container that publishes port 18888.

Lifecycle repair belongs to your machine provisioning, never to a process this plugin starts. The
account that runs the retention prune also needs stop and start rights on the service.

The prune's service control is Windows-first. Other operating systems need an equivalent
machine-owned service manager and stable absolute store path; the plugin deliberately does not
install or synthesize those services.
