# DroidOpsInc fork of jcode

This is a vendored fork of upstream **`1jehuang/jcode`** (MIT, GitHub).

It is the default agent-harness engine for **`DroidOpsInc/hypercraft`**.

## Upstream

| Field | Value |
|---|---|
| Upstream URL | <https://github.com/1jehuang/jcode> |
| Upstream license | MIT (preserved) |
| Upstream maintainer | Jeremy Huang (`1jehuang`) |
| Upstream default branch | `master` |

The `upstream` git remote is configured locally as fetch-only (push URL is `no-push`).

## Branch model

| Branch | Purpose | Direct commits? |
|---|---|---|
| `master` | Exact mirror of upstream `master`. Synced via scheduled CI. | No |
| `droidops/*` | Our integration branches. Targets `master`. | Yes, via MR |
| `feature/*` | Patches we plan to send upstream as PRs. Branched off `master`. | Yes, via MR |

`master` is protected. All changes land via merge requests.

## Outbound contribution flow (PRs back to upstream)

1. Branch `feature/<topic>` from `master`.
2. Implement, push, open MR against `master`. Land it once reviewed.
3. Push the same commits to a public GitHub fork of `1jehuang/jcode`.
4. Open a PR upstream from the GitHub-side fork.
5. Track Jeremy's response in the MR description.

## Inbound sync (upstream → us)

A scheduled GitLab CI job (`upstream-sync`) runs daily with the schedule
variable `UPSTREAM_SYNC=true`. The fork carries local commits (CI, telemetry
opt-in port), so `master` is not a pure mirror: the job needs full history (a
shallow clone produces spurious conflicts), but a full clone from GitLab is cut
off at 10 minutes, so it skips the runner clone (`GIT_STRATEGY: none`), fetches
`upstream/master` from GitHub first and then only the fork's own commits from
`origin/master`, merges it into `master` (never rebase or force-push) and pushes `origin/master`.
If the merge conflicts, the job aborts the merge, opens (or reuses) a
`upstream-sync: merge conflict` issue and fails; reconcile by merging
`upstream/master` locally, keeping the fork's intentional changes, and landing it
through an MR.

To enable the schedule:

1. Create a project access token with `write_repository` scope.
2. Store it as the masked CI variable `UPSTREAM_SYNC_TOKEN`.
3. Create a daily pipeline schedule with variable `UPSTREAM_SYNC=true`.

Renovate-style auto-rebase of long-lived feature branches against the new
`master` tip is a follow-up — see the `chore/renovate-config` issue.

## Releases

Fork releases come only from our GitLab pipeline on the cluster; no fork release depends on GitHub
Actions (DroidOpsInc/jcode#11, CEO order DroidOpsInc/launch-sequence#389). The `.github/workflows`
files are upstream's, carried by the sync; the `github-actions-guard` keeps them off on the mirror.

**What we ship:** one Linux x86_64 (glibc) binary, `jcode-linux-x86_64.tar.gz`, with a `SHA256SUMS`
manifest and its Notation signature (`SHA256SUMS.cose.sig`, Azure Key Vault key, launch-sequence
`blob-sign`). Fleet hosts that run jcode are Linux x86_64.

**What we do not need from this fork** (upstream keeps publishing them for its own users): macOS,
Windows (including the companion, transport and Authenticode signing), Linux aarch64, FreeBSD, iOS
TestFlight, the v1 preview channel, Homebrew, AUR, Discord announcements, the downloads badge and the
cloud acceptance run. Add one here, with its consumer, before building it.

**How to release:**

1. Land the version on `master` (usually through upstream-sync); its `master` pipeline must be green.
2. Tag that commit `vX.Y.Z-droidops.N`, where `X.Y.Z` is the `[package]` version in `Cargo.toml` and
   `N` counts our releases of it from 1, and push the tag. The `v*-droidops.*` tags are protected (Maintainers
   create them; declared in FocusApiary/infrastructure `gitlab-ci-baseline/jcode-tag-protection.tf`).
3. The tag pipeline runs `release:build` -> `release:sign` -> `release:publish` -> `release:create`:
   the files land in this project's Generic Package Registry as package `jcode`, version = the tag,
   and a GitLab Release links them. Upstream's own tags (`vX.Y.Z`, previews) never match and start nothing.

**Install and verify:** download the three files from the release, run
`notation blob verify --signature SHA256SUMS.cose.sig SHA256SUMS`, then `sha256sum -c SHA256SUMS`,
and unpack `jcode` onto `PATH`.

**Updates:** fork binaries are built without `JCODE_RELEASE_BUILD`, so upstream's self-updater (which
reads github.com/1jehuang/jcode releases) stays off and never replaces a signed fork binary with
upstream's. Hosts update by installing the next fork release. The release path's tests are
`tests/ci/gitlab_release_test.sh` (CI job `release-contract`); a merge request that changes the
release path also runs `release:build` as a dry run.

## Why we forked

- The hypercraft platform requires an agent-harness engine that supports
  semantic-vector memory, native swarm collaboration, soft interrupts with
  an editable message queue, and OpenAI-compatible local-model endpoints
  (Qwen 3.6-27B via vLLM).
- Upstream jcode is the only harness shipping all of these as first-class
  features in April 2026.
- Vendoring as a private fork preserves our supply-chain posture: telemetry
  scrubbed, releases signed via launch-sequence, dependencies pinned, all
  subject to our policy gates.

See `DroidOpsInc/hypercraft` for the engine-adapter design and the broader
multi-engine strategy (jcode default, ForgeCode + Claude Code + Codex CLI
fallbacks).
