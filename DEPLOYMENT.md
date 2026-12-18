# Deployment & QA verification

What this repo ships, how a release ties to a merge SHA, the smoke steps
to verify a merge, and the auth each needs. For what the tool is and
day-to-day usage, see [README.md](README.md); for the plan of record, see
[PLAN.md](PLAN.md).

## Where this runs

**No hosted deployment — local/self-hosted only.** Spanners Data is a
desktop SQL client; PLAN.md §9 settles the deployment decision as
"Desktop only; no local-server/browser mode". The shipped surface is the
`spanners` CLI (`crates/cli`); the egui/Tauri apps under `apps/` are
throwaway shell spikes, parked on the M-1 shell decision. There is no
server to deploy to, no endpoint to health-check, and no staging host.

The artifact QA verifies is the CLI binary, distributed through GitHub
Releases (`.github/workflows/release.yml`): linux-x64 and windows-x64,
built on every merge to main and on `v*` tags.

## How a release ties to a merge SHA

`release.yml` has three triggers:

| Trigger | Result |
| --- | --- |
| `workflow_run`: a CI run completing on `main` | rolling prerelease, tag `main-build` |
| `push` of a `v*` tag | stable release `vX.Y.Z` |
| `workflow_dispatch` | manual; the `dry_run` input builds and packages without publishing — a dry run produces no release |

The merge-to-main path is gated on CI:

- `workflow_run` fires when a CI run on `main` completes, pass or fail;
  the `ci-gate` job proceeds only when the CI run's
  `conclusion == 'success'`. A red run cannot publish.
- A `workflow_run` trigger only sees runs on the default branch, and
  this is the only main trigger in the workflow, so one merge produces
  exactly one release run.
- Build and publish check out `workflow_run.head_sha` — the exact commit
  the green CI run proved — not whatever `main` points at now.

A green CI run means: fmt, clippy, rustdoc (`-D warnings`) and workspace
tests on ubuntu-22.04 and windows-latest, a no-keychain build of
`spanners-app`, the driver-integration job against real Postgres 16
and MySQL 8.4 service containers, and release builds of the two
throwaway UI spikes (`spike-egui`, `spike-tauri`)
(`.github/workflows/ci.yml`).

### Confirming a release for a given merge SHA

1. Find the CI run for the merge SHA (Actions → CI, filtered by the
   commit). It must be green.
2. A Release run is then triggered for that same SHA. Open it and read
   the `version` job: the version comes from
   `.github/scripts/release-version.sh` — the workspace version
   (`[workspace.package] version` in `Cargo.toml` at that SHA) plus, for
   a main build, `-dev.<run number>`; e.g. `0.1.0-dev.123`.
3. The published release is the rolling prerelease tagged `main-build`
   (marked prerelease; the tag is reused on every merge). Its assets are
   `spanners-<version>-linux-x64`, `spanners-<version>-linux-x64.tar.gz`,
   `spanners-<version>-windows-x64.exe`,
   `spanners-<version>-windows-x64.zip`, each with a matching `.sha256`.
   No other signing is configured in the workflow.
4. The binary reports the version it was built as: `spanners --version`.
   The workflow fails the build if the reported version does not contain
   the expected one, so asset names and binary can never disagree.
5. Because `main-build` rolls forward — previous assets are pruned on
   each merge — the tag alone does not pin a SHA. To tie a download to a
   specific merge, match the asset's `-dev.<run number>` suffix to the
   Release run number triggered by that SHA, or verify the `.sha256`
   against that run's build artifacts.

Alternate path — stable releases: pushing a `vX.Y.Z` tag publishes that
version as a non-prerelease release. `release-version.sh` fails the run
if the tag does not match the workspace version in `Cargo.toml`, so a
tagged release is always version-consistent.

## Smoke steps

Scope: a disposable local database. There is no staging host to write
to; every write step below runs against a throwaway SQLite file you
create and destroy. The tool's own safety model is the guard for real
environments: a `production` connection is read-only at the server and
writes need a type-the-name unlock (`--unlock-writes`); a `staging`
connection requires writes inside an explicit transaction. Do not point
smoke steps at real servers.

Build the CLI — **read-only-safe** (compiles only, touches no data):

```bash
cargo build --release -p spanners-cli
S=target/release/spanners
```

Keep QA state away from your real state dir. Config and history default
to `~/.config/dev.spanners.data/` (`config.toml` plus a `spanners.db`
history store); the global `--home <dir>` flag or `SPANNERS_HOME`
relocates both:

```bash
export SPANNERS_HOME=$(mktemp -d)
```

Checklist. Each step is marked **read-only-safe** or **write**.

Read-only steps:

1. **read-only-safe** — list connections (empty on a fresh home):
   `$S connections list`
2. **read-only-safe** — add a connection to a throwaway SQLite file.
   The profile defaults to `local`; the file is created on first connect
   and lives only where you point it. The connection record is written
   to `$SPANNERS_HOME/config.toml` — never to a server, never into the
   repo: `$S connections add qa --driver sqlite --host ./qa-smoke.db`
3. **read-only-safe** — show the rules that will actually apply (profile
   preset plus this connection's overrides):
   `$S connections show qa`
4. **read-only-safe** — test the connection without running anything:
   `$S connections test -c qa`
5. **read-only-safe** — a SELECT:
   `$S query -c qa --sql "SELECT 1 AS smoke"`
6. **read-only-safe** — browse the schema:
   `$S schema -c qa --columns`
7. **read-only-safe** — classify a statement without running it. The
   verdict follows the connection's profile: on `qa` (local) both
   statements are allowed:
   `$S check -c qa --sql "SELECT 1; DROP TABLE users"`
   To see the guard, add a throwaway production connection and run the
   same check against it — exit code 2, DDL blocked:
   `$S connections add prod --driver sqlite --host ./prod-smoke.db --profile production`
   `$S check -c prod --sql "SELECT 1; DROP TABLE users"`
8. **read-only-safe** — what you have run on this connection, and when:
   `$S history -c qa`
9. **read-only-safe** — preview a DBeaver import without saving anything
   (skip if no DBeaver export exists on the machine; the command exits
   with a "could not find" message when it does not):
   `$S connections import --from dbeaver --dry-run`

Write steps — **all scoped to the disposable `qa` connection above**:

10. **write** — CREATE/INSERT in one buffer. The `local` profile allows
    writes and DDL outright:
    `$S query -c qa --sql "CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT); INSERT INTO t (name) VALUES ('a'); SELECT * FROM t"`
11. **write** — run a script (multi-statement). `--sql -` reads the
    buffer from stdin; first write the throwaway script — it inserts a
    second row into `t` from step 10 and selects the table back:
    `printf "INSERT INTO t (name) VALUES ('b');\nSELECT * FROM t;\n" > script.sql`
    `$S query -c qa --sql - < script.sql`
12. **write** — export streams a SELECT to a file. The query itself is
    read-only; this writes the output file to your disk:
    `$S export -c qa --sql "SELECT * FROM t" --out t.csv`
13. **write** — save a query and run it. `saved add` writes to the
    `$SPANNERS_HOME` state store, not to the target database; the SELECT
    it runs is read-only:
    `$S saved add "smoke rows" --sql "SELECT * FROM t"` then
    `$S saved run "smoke rows" -c qa`

Cleanup: delete the temp home, the SQLite file and the scratch files
(`rm -rf "$SPANNERS_HOME" qa-smoke.db t.csv script.sql`). Nothing else
was touched.

The README's staging and production examples
(`--transaction` writes, `--unlock-writes`) need a real server for each
profile; they are not part of this smoke and the repo provides no
staging host to run them against.

## Auth requirements

- **Downloading a release**: the repository is public, so release assets
  need no GitHub credentials. Verify integrity with the attached
  `.sha256`.
- **Database passwords** (Postgres/MySQL connections): never stored in
  `config.toml` — config holds connection metadata only. A password
  reaches the tool in one of these ways:
  1. the OS keychain — a password supplied at `connections add` (or via
     `--password`) is remembered there when a keychain exists;
  2. `SPANNERS_PASSWORD` in the environment — read by `query`,
     `schema`, `explain` and `saved run` only; `export`,
     `connections add` and `connections test` take `--password` but do
     not read the variable, so pass it explicitly to those;
  3. `--password` on the command line;
  4. failing all of these, the CLI prompts for the password the first
     time a command needs it — on a terminal only; a non-interactive
     shell gets an error instead of a prompt.
  Never commit a password; the repo carries no config file that could
  hold one. (CI uses dummy passwords like `pass` for its throwaway
  service containers — test fixtures, not credentials.)
- **SQLite** connections need no password.
- **Publishing** (context, not a QA requirement): the Release workflow
  acts with the run's own `GITHUB_TOKEN` (`permissions: contents:
  write`); no long-lived credential is stored for it.