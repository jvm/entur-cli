# AGENTS.md

## Project

`entur-cli` is an ESM Node.js CLI for accessing Entur public-transport APIs. Intentionally minimal: no command framework, no runtime dependencies, no build step. Quality and security gates run in GitHub Actions CI (`.github/workflows/`) and locally via lefthook (`.lefthook.yml`); see `SECURITY.md`. Layout:

- `bin/entur.js` — executable shim; delegates to `src/main.js` and sets `process.exitCode`
- `src/main.js` — command routing, root help/version, schema-v1 rendering, error-to-exit-code mapping (0 ok, 1 API/network, 2 usage)
- `src/http.js` — the single HTTP path: `ET-Client-Name`, timeout/cancellation, 429/error mapping, response validation, endpoints, `graphql()` helper
- `src/cli.js` — `parseArgs` wrappers, numeric/ID/enum/time validators for values embedded in GraphQL queries
- `src/resolve.js` — free text → place via geocoder autocomplete; Entur IDs pass through verbatim
- `src/geocoder.js` — geocoder v3 request building, response parsing, and feature mapping
- `src/output.js` — structured JSON writers and human-readable tabular formatters
- `src/version.js` — CLI and schema version constants
- `src/commands/*.js` — one module per command; `src/errors.js`, `src/format.js` — shared error types and time/duration formatting
- `scripts/dev-security.sh` — local wrappers for betterleaks/shellcheck/actionlint (skip gracefully when the tool is missing)
- `.github/workflows/` — CI (including security), CodeQL, release, and live-smoke workflows
- `.lefthook.yml`, `.betterleaks.toml`, `SECURITY.md` — local hooks, secret-scan config, and vulnerability policy

Command contract: each command module exports `help` (focused usage with runnable examples) and `run(argv, { fetchImpl, stderr, signal }) → { json, data, lines, meta? }`. `src/main.js` wraps machine success as `{ schemaVersion, data, meta }`; commands never print to stdout themselves. Machine errors are structured JSON on stderr. Throw `UsageError` (exit 2) or `ApiError` (exit 1). Tests inject `fetchImpl`; keep schema-v1 fields and semantics stable.

Requirements:

- Node.js 20 or newer, as declared in `package.json`
- npm; do not introduce another package manager
- ESM (`"type": "module"`); use `import`/`export`, not CommonJS

## Commands

```sh
npm install             # install dependencies (wires lefthook hooks via postinstall)
npm test                # deterministic tests; no Entur network calls
npm run smoke           # ENTUR_SMOKE=1 npm test — live schema checks
npm run validate        # npm test && npm audit
npm run audit           # npm audit --include=dev --audit-level=high
npm run verify-pack     # validate contents and run the packed CLI
npm run security:local  # audit + betterleaks + shellcheck + actionlint
node bin/entur.js        # run CLI directly during development
npm link                # optional: expose local `entur` executable
```

There is no build, lint, format, or coverage command and none should be added. Releases are automated via `.github/workflows/release.yml` on `v*` tags; do not hand-publish.

## Source of Truth for Entur APIs

Entur documentation changes independently of this repository. Before implementing or changing an API command:

1. Start at <https://developer.entur.no/llms.txt> to locate current documentation.
2. Read endpoint-specific documentation linked from that index; confirm URL, method, parameters, response schema, authentication, environment, deprecations, and rate-limit behavior.
3. Prefer current API versions. Do not add new use of deprecated APIs such as Geocoder v1/v2 when v3 supports the use case.
4. Record API assumptions in tests. Never infer endpoint contracts from command names or stale examples.
5. The docs have drifted from the live API before: they implied geocoder paths `autocompleteV3`/`reverseV3` with a `size` parameter, but the live v3 endpoints are `/v3/autocomplete`, `/v3/reverse`, `/v3/place` with `limit`, and feature properties carry `names.display`/`names.default`, not `label`. Verify new endpoint contracts against the live API (`npm run smoke`).
6. Not every operator publishes to every API — e.g. RUT (Ruter) is absent from Vehicle Positions; query `{ codespaces { codespaceId } }` for the current list before assuming a filter is broken.

Core documentation:

- Catalogue: <https://developer.entur.no/apis/open>
- Getting started and client identification: <https://developer.entur.no/docs/getting-started>
- Partner API authentication: <https://developer.entur.no/docs/authentication>

## Entur Request Rules

- Send `ET-Client-Name` on every Entur request, including open APIs. Value must identify company and application, be lowercase, and contain no spaces (for example, `company-application`). Never silently use a fabricated production identity.
- Rate-limit quota is tracked per `ET-Client-Name`. The default identity is derived per user as `<os-username>-entur-cli` (`clientName()` in `src/http.js`; precedence `--client-name` > `ENTUR_CLIENT_NAME` > derived). Never auto-generate unique names to obtain extra quota — that is quota evasion and breaks Entur's attribution.
- Open APIs require client identification but no OAuth token. Partner APIs require both client identification and an Entur partnership with OAuth 2.0 Client Credentials.
- Keep API base URL, authentication URL, and credentials environment-specific. Never exchange credentials from one environment against another.
- Cache partner access tokens until reported expiry; do not request a token for every API call.
- Treat HTTP `429` according to endpoint headers and policy. For Journey Planner quota exhaustion, wait until `Rate-Limit-Expiry-Time`; do not blindly retry. Use conservative backoff only for retryable failures such as spike-arrest violations.
- Preserve Entur identifiers such as `NSR:StopPlace:337` verbatim. Do not parse IDs by assuming numeric-only values.
- Use time-zone-aware date handling and retain offsets from API responses. Do not assume local machine time zone.

## Implementation Conventions

- Keep `bin/entur.js` as a thin executable shim. Routing, rendering, and exit-code selection live at the `src/main.js` CLI boundary; reusable API and formatting logic lives elsewhere under `src/`.
- Use Node 20 built-ins, including native `fetch`, before adding dependencies. Add a package only when it removes meaningful complexity; verify its current API and commit resulting `package-lock.json`.
- Centralize HTTP behavior rather than duplicating headers, error mapping, authentication, and retry logic across commands.
- Default human-readable output goes to stdout. Diagnostics go to stderr. Return nonzero exit status for invalid input, network failures, and API failures.
- Offer deterministic machine-readable output when adding data-producing commands; keep its schema stable and write only data to stdout in that mode.
- Validate user input before network calls. Error messages must identify invalid option or failed operation without printing tokens, client secrets, authorization headers, or full credential-bearing URLs.
- Support cancellation with `AbortSignal` and bounded request timeouts; a CLI must not hang indefinitely.

## Tests

Use built-in `node:test` and `node:assert/strict`. Name tests `*.test.js` and place them under `test/`, mirroring source areas where practical.

- Add tests for every behavior change.
- Test CLI behavior through spawned processes when exit codes, stdout, or stderr matter.
- Unit tests must not call live Entur services. Inject or mock `fetch` and use fixtures for REST/GraphQL responses, errors, rate-limit headers, and malformed payloads.
- Cover success, invalid input, non-2xx responses, timeout/cancellation, and secret redaction for request code.
- Live smoke tests live in `test/smoke.test.js` and are skipped unless `ENTUR_SMOKE=1` is set. They verify schema assumptions (paths, parameters, field names) against the real APIs — run them after changing any query or endpoint: `npm run smoke`.
- `npm test` runs `test/*.test.js`; shared fixtures/helpers in `test/` must not use the `.test.js` suffix.

Before finishing a change, run:

```sh
npm run validate        # npm test && npm audit
npm run security:local  # betterleaks + shellcheck + actionlint + audit
node bin/entur.js --help
```

After changing any query or endpoint, also run `npm run smoke` against the live API.

Also run focused tests during development:

```sh
node --test test/path/to/file.test.js
node --test --test-name-pattern='pattern'
```

## CI and Security

CI runs on every pull request and push to `main` (`.github/workflows/`):

- `ci.yml` — reusable tests on Linux (Node 20/22/24/26), macOS and Windows (Node 26), package verification, full dependency audit, betterleaks, ShellCheck, actionlint and zizmor. Preserve protected job names. The required audit job also checks the matrix result.
- `codeql.yml` — GitHub CodeQL (`security-and-quality`), also available manually. No workflows use cron.
- `release.yml` — on `v*` tags, requires CI, a commit reachable from `main` and a matching package version. Publishes the checksummed tarball with provenance (configure npm trusted publishing for `release.yml`) and attaches it before publishing the immutable GitHub release.
- `live-smoke.yml` — manual `workflow_dispatch` that runs `npm run smoke` against the live Entur open APIs.

All workflows pin actions by SHA with version comments, set `permissions: contents: read` by default and escalate per job, pass `persist-credentials: false`, and bound `timeout-minutes`.

After changing action references, regenerate `.github/workflows/actions.lock` with `gh actions-lock --no-narrow` and check `gh actions-lock --verify` (extension `github/gh-actions-lock`). Never edit the generated file manually.

Aim for a median PR CI time under two minutes, including queue time. This is diagnostic, not a merge gate. The four most recent PR runs before the OS matrix took 17–18 seconds. After rollout, compare the last ten successful first attempts:

```sh
gh api 'repos/{owner}/{repo}/actions/workflows/ci.yml/runs?event=pull_request&status=success' \
  --jq '[.workflow_runs[] | select(.run_attempt == 1) | .id][:10][]' |
while read -r id; do
  gh api "repos/{owner}/{repo}/actions/runs/$id/jobs" \
    --jq '.jobs | (map(.completed_at | fromdateiso8601) | max) - (map(.created_at | fromdateiso8601) | min)'
done | jq -s 'sort | if length > 0 then (.[length/2 | floor] + .[(length-1)/2 | floor])/2 else null end'
```

Local equivalents (run before pushing): `npm run security:local`. Lefthook (`.lefthook.yml`) runs betterleaks on pre-commit and `npm run validate` on pre-push; install hooks with `npx lefthook install` (run automatically via the `postinstall` script). betterleaks is an external binary — install it separately for local secret scanning; the pre-commit hook and `npm run security:local` skip gracefully if it is absent (CI enforces it regardless).

Dependabot groups routine npm, GitHub Actions and Docker Compose scanner updates monthly; security updates are separate. Keep scanner images pinned by digest in `.github/compose.yml`. `package.json` `files` allowlists only `bin`, `src`, and `CHANGELOG.md` for publication; never add test fixtures, workflow files, or secrets to `files`.

## Secrets and Configuration

- Keep credentials in environment variables or OS-backed credential storage, never tracked files or command output. `.env` is ignored but must not be treated as secure storage.
- Tests and examples use conspicuously fake credentials.
- Sanitize snapshots, fixtures, debug logs, and thrown errors before committing.
- Do not persist OAuth tokens unless required; if persistence is added, use restrictive permissions and document storage and removal behavior.

## Change Discipline

- Keep changes scoped and avoid speculative abstractions while CLI surface is unsettled.
- Update `README.md` and `--help` together when commands, options, environment variables, defaults, or output formats change.
- Keep `package.json` `bin.entur` valid and preserve executable shebang in `bin/entur.js`.
- Run `npm run validate` before committing. Use imperative commit subjects.
- Keep `package.json` `files` allowlist limited to `bin`, `src`, and `CHANGELOG.md`; never ship tests, workflows, or secrets.
- Keep GitHub Actions workflows and `.lefthook.yml` in sync with `package.json` scripts; pin actions by SHA with version comments.
