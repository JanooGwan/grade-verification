# Backend Development Guidelines

## Current configuration

The grade-validation system runs only on the user's workstation. Sibling directories of this repository, under `project`:

| Directory | Role |
|---|---|
| `grade-validation-node` | Active backend source: Node.js, TypeScript, Fastify, PostgreSQL. Not a Git repository. |
| `grade-validation-runtime` | Built copy of the Node backend that serves port 8080. Generated; do not edit it by hand. |
| `grade-validation-front` | React frontend on port 3000, proxying `/api` to port 8080. Separate Git repository. |
| `grade-validation` (this repository) | Retained Java/Spring Boot backend: comparison implementation, fallback, PostgreSQL migrations, and admission-rule documents in `docs/`. |
| `grade-validation-syu-rust` | Rust experiments and benchmarks. The module the active backend uses is in `grade-validation-node/native`. |

- Implement new features and fixes in `grade-validation-node` by default. Change the Java code only when the user asks, or when the shared schema or the Java/Node comparison requires it.
- Keep the Java source and the MySQL data. MySQL is no longer the active database; do not delete, migrate, or write to it unless asked.
- Do not stop a running Java process without checking with the user; it may be part of a comparison.

## Project scope

- Preserve existing user changes and never rewrite Git history unless explicitly requested.
- After completing and verifying a coherent unit of work in this repository, create a focused commit and push it to the current working branch without waiting for a separate user request.
- Never add real applicant data, student records, resident registration numbers, credentials, or other sensitive information to source code, fixtures, logs, or documentation.
- Do not open real applicant source files or result workbooks unless the user has allowed it for the current task.

## Node backend (`grade-validation-node`)

- Use Node.js 22.20 or newer, pnpm, TypeScript ES modules, Fastify, and `pg`. Do not add a production dependency without explaining its purpose and verifying that an existing dependency cannot cover the requirement.
- Organize code by feature under `src`: `admission`, `assistant`, `evaluation`, `operation`, `transcript`, and `university`.
- Keep score-calculation rules out of route handlers. The service selects rules, checks eligibility, and manages transactions; the Rust WebAssembly module (`native/`, shipped as `assets/grade-core.wasm`) performs shared numeric calculations only.
- Use the existing decimal handling for scores. Do not replace it with floating-point arithmetic.
- Start public endpoints with `/api` and do not add a version segment unless the user explicitly requests one. Keep paths and response shapes compatible with the frontend and the Java API.
- Return enough calculation detail to explain a final score: applied rule version, selected inputs, intermediate values, calculation steps, warnings, and exclusion reasons.
- Use parameterized SQL and explicit transactions. Read large results with cursors or batches.
- Represent API errors with `ApiError` from `src/errors.ts`.
- When changing a university's scoring logic or scoring-rule migration, add a factual entry to `grade-validation-node/assets/rule-change-history.json`, which the running backend reads. Include university, date, summary, reason when known from the request or conversation, and commit identifier when available. Do not include personal data or invent missing reasons. Update `src/main/resources/rule-change-history.json` here as well when the Java logic changes.

## Database

- The active database is the local PostgreSQL `grade_validation`. Migration history is in `flyway_postgresql_history`, baselined at V59 from the former MySQL schema.
- Add migrations as `V<number>__description.sql`. Keep identical files in `grade-validation-node/migrations` and `src/main/resources/db/postgresql`; the Node tests compare them.
- Never edit a migration that has been applied; add a new version. Back up the database before migrations that lock or rewrite tables, and run them outside imports and saves.
- The scripts in `src/main/resources/db/migration` belong to the retained MySQL schema. Do not add new ones for PostgreSQL work.
- Do not commit database passwords. Read connection details from the ignored `.env` file. The local Node runtime also reads this repository's `.env`.
- Develop and test against a disposable PostgreSQL database, not the working data. See `docs/postgresql.md` and `grade-validation-node/README.md`.

## Java backend (this repository)

- Use Java 21, Spring Boot, Spring Data JPA, Flyway, and the Gradle wrapper. Set `DB_PROFILE=postgresql` to use the active database.
- Use the base package `com.jinhakapply.gradevalidation`. Organize by feature, then by responsibility. Keep cross-cutting code under `global`.
- Controllers depend on services, and services may depend on repositories. Define endpoint mappings and OpenAPI annotations in feature-specific `*Api` interfaces.
- Use separate request and response DTOs with Bean Validation. Do not expose JPA entities in HTTP bodies, use Lombok `@Data` on entities, or add public setters to them.
- Define transaction boundaries in the service layer, and avoid unbounded loading and N+1 queries.
- Represent API error types with `ApiResponseCode`, throw them through `CustomException.of(...)`, and handle them in `GlobalExceptionHandler`.

## Testing and verification

- Add tests for calculation and eligibility rules, especially boundary values, rounding, truncation, tie-breaking, and rule-version changes. Use synthetic data.
- Performance work and refactoring must not change scores. Compare results before and after, and report the comparison as well as the timing.
- For Node changes, run in `grade-validation-node`:

```powershell
pnpm typecheck
pnpm test
pnpm build
```

- For Java changes, run here:

```powershell
.\gradlew.bat test
```

- A Node source change does not reach port 8080 until the runtime is rebuilt and restarted. Follow "Build and run a standalone server" in `grade-validation-node/README.md`. Check or restart the backend with `..\tools\grade-backend\restart.ps1 -Action Status` or `-Action Restart`; restart only when requested or otherwise authorized.
- After a change, tell the user whether to start again from upload, verification, or export.
- Do not claim completion when compilation or relevant tests fail. Report any failure and its cause.

## Git scope

- Treat this directory as an independent Git repository. Run Git commands here, not from the parent `project` or `입학관리` directory.
- `grade-validation-node` has no version control. Do not run `git init` there or copy it into this repository without the user's approval, and say so when reporting that work is not committed.
- Do not include frontend or surrounding business-document files in backend commits.
- Do not commit or push generated high-volume files such as ERD screenshots, high-resolution images, videos, archives, or other large binary artifacts. Keep them outside the repository or under an ignored local-only path.
- Before committing or pushing, verify that staged changes and outgoing commits do not contain unintended large binary files. Add local export paths and generated image patterns to `.gitignore` when appropriate.
- Only add a large binary artifact to Git when the user explicitly requests that exact file to be version-controlled and confirms that it may be uploaded to the remote repository.
- Work on `develop` unless the user requests another branch.
- Keep commits small and focused on one coherent change, push verified completed work to `origin/develop` by default, and report whether it was pushed.
