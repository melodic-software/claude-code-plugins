---
bump: patch
---

### Fixed

- Keep-list Step 2 (`docs/contracts/comment-keep-list/README.md` and its synced copy in `/code-tidying:remove-comments`) now explicitly preserves structured doc comments on public declarations that a configured generator turns into external API docs, schemas, or published package documentation (such as ASP.NET Core OpenAPI/Swagger XML docs on public HTTP endpoints and wire DTOs, or XML docs built under `<GenerateDocumentationFile>true</GenerateDocumentationFile>` for a published package), while non-exported and internal declarations stay out of scope.
