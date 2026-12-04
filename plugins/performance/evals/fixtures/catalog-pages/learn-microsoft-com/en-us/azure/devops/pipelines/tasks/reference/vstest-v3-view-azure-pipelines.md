# Fixture page for https://learn.microsoft.com/en-us/azure/devops/pipelines/tasks/reference/vstest-v3?view=azure-pipelines

- Add a periodic full run (Meta: every few hours on the main branch; Microsoft default: every 50 builds) and, where the tool supports it, a fallback to all tests; no source states these are required
