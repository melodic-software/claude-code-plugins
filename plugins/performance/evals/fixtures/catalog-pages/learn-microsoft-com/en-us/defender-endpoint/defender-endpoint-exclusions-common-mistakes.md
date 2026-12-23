# Fixture page for https://learn.microsoft.com/en-us/defender-endpoint/defender-endpoint-exclusions-common-mistakes

- flag-only: never add, remove or edit an exclusion; report existing ones read-only as a security trade-off; never propose an item on the page's do-not-exclude lists (among them `bash.exe`, `cmd.exe`, `powershell.exe`, `dotnet.exe`, `msbuild.exe`, `java.exe`, `C:\Users`, temp folders, and the `.ps1`, `.py`, `.js`, `.exe` and `.dll` extensions); the performance-mode page says performance mode protects significantly better than folder exclusions
