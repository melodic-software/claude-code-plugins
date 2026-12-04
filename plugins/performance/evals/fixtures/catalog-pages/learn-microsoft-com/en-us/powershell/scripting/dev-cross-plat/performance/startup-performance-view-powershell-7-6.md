# Fixture page for https://learn.microsoft.com/en-us/powershell/scripting/dev-cross-plat/performance/startup-performance?view=powershell-7.6

- Pass `-NoProfile` on every scripted spawn, the switch Microsoft's startup page names for removing profiles from startup
- Do the work inside one PowerShell process instead of one process per item
