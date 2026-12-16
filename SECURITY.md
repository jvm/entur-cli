# Security Policy

## Reporting A Vulnerability

Do not open a public issue for a suspected vulnerability.

Use GitHub's private vulnerability reporting:

https://github.com/jvm/entur-cli/security/advisories/new

Include the affected command or component, reproduction steps, impact, and any suggested mitigation. Do not include real Entur credentials, OAuth client secrets, access tokens, `ET-Client-Name` values, authorization headers, or account data.

You should receive an acknowledgment within seven days. A fix and disclosure timeline will depend on severity and reproducibility.

## Supported Versions

Security fixes are provided for the latest released version.

## Entur credentials and identity

- Open Entur APIs require an `ET-Client-Name` but no token. This CLI derives a per-user default (`<os-username>-entur-cli`); override with `ENTUR_CLIENT_NAME` or `--client-name`. Never fabricate unique client names to obtain extra quota — that is quota evasion and breaks Entur's attribution.
- Partner APIs require an Entur partnership and OAuth 2.0 Client Credentials. Keep client secrets in environment variables or OS-backed credential storage, never in tracked files, logs, fixtures, or command output.
- Treat HTTP `429` according to Entur's rate-limit headers; wait until `Rate-Limit-Expiry-Time` rather than retrying in a tight loop.

## Security checks

GitHub Actions runs these checks on every pull request and push to `main`:

- betterleaks working-tree secret scanning with redacted output;
- GitHub CodeQL static analysis (`security-and-quality`);
- `npm audit` including development dependencies, failing at high severity or above;
- ShellCheck for shell scripts;
- actionlint + zizmor auditing for GitHub Actions workflows.

Dependabot alerts and security updates monitor known vulnerabilities independently of the monthly npm, GitHub Actions and scanner image updates. There are no scheduled Actions runs. To rescan unchanged code with newer CodeQL queries, run CodeQL manually.

CI runs betterleaks, actionlint and zizmor from digest-pinned upstream images in `.github/compose.yml`. The scanners have read-only access to the checkout and no network access. Dependabot proposes image updates in a grouped PR. To reproduce a check with Docker Compose, run `docker compose -f .github/compose.yml run --rm -T betterleaks` (or substitute `actionlint` or `zizmor`).

All four workflows use SHA-pinned actions and the generated `.github/workflows/actions.lock`. On a release tag, the Linux Node 26 test job uploads the tarball it inspected and executed. The publishing job downloads that artifact from the same run, fails on a digest mismatch and publishes without checking out or repacking the source.

Run the local equivalents before pushing:

```sh
npm run security:local
```
