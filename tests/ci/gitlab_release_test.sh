#!/bin/sh
# tests/ci/gitlab_release_test.sh -- contract and behaviour tests for the fork's GitLab release path
# (DroidOpsInc/jcode#11, DroidOpsInc/launch-sequence#389). Runs in the release-contract CI job and
# locally; needs POSIX sh, yq (mikefarah v4), tar, gzip and sha256sum.
#
# What it proves:
#   * fork release tags (vX.Y.Z-droidops.N) are told apart from upstream's tags, which the daily
#     upstream-sync pushes into this repo and which must never start a release;
#   * the package step writes jcode-linux-x86_64.tar.gz and a SHA256SUMS manifest that verifies, and
#     refuses a binary that reports a different version;
#   * .gitlab-ci.yml builds, signs (launch-sequence blob-sign), publishes and releases only on a
#     protected fork tag, with the same tag pattern as ci/release/version.sh;
#   * nothing in the release path calls GitHub (no Actions, no gh, no GitHub API or downloads);
#   * the build never sets JCODE_RELEASE_BUILD: that flag turns on upstream's self-updater, which would
#     replace the signed fork binary with upstream's GitHub release.
set -eu

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CI_FILE="${ROOT}/.gitlab-ci.yml"
RELEASE_DIR="${ROOT}/ci/release"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
FAILS=0
PASSES=0

pass() { PASSES=$((PASSES + 1)); echo "ok   $1"; }
fail() { FAILS=$((FAILS + 1)); echo "FAIL $1" >&2; }
check() { # check NAME COMMAND...
  name="$1"; shift
  if "$@" >"${TMP}/out" 2>&1; then pass "${name}"; else fail "${name}"; sed 's/^/     /' "${TMP}/out" >&2; fi
}
check_not() { # check_not NAME COMMAND... (the command must fail)
  name="$1"; shift
  if "$@" >"${TMP}/out" 2>&1; then fail "${name}"; sed 's/^/     /' "${TMP}/out" >&2; else pass "${name}"; fi
}

command -v yq >/dev/null || { echo "yq (mikefarah v4) is required" >&2; exit 2; }

# --- version.sh: which tags are fork releases -------------------------------------------------
VERSION_SH="${RELEASE_DIR}/version.sh"
check "version.sh exists and is executable" test -x "${VERSION_SH}"
check "fork tag v0.99.1-droidops.1 -> 0.99.1-droidops.1" \
  sh -c '[ "$("$0" v0.99.1-droidops.1)" = 0.99.1-droidops.1 ]' "${VERSION_SH}"
check "fork tag v1.2.3-droidops.12 accepted" "${VERSION_SH}" v1.2.3-droidops.12
for tag in v0.99.1 v1.0.0-preview.424 mobile-appstore-1794811219 v0.99.1-droidops v0.99.1-droidops.1x v0.99.1-droidops.0 v0.99.1-droidops.01 0.99.1-droidops.1 "v0.99.1-droidops.1 " ""; do
  check_not "non-fork tag '${tag}' rejected" "${VERSION_SH}" "${tag}"
done

# --- package.sh: archive and checksum manifest ------------------------------------------------
PACKAGE_SH="${RELEASE_DIR}/package.sh"
check "package.sh exists and is executable" test -x "${PACKAGE_SH}"
mkdir -p "${TMP}/bin"
# Like the real binary: --version names the dev line unless JCODE_RELEASE_BUILD was set at build time;
# "jcode version" reports the stamped semver and whether upstream's self-updater is on.
cat >"${TMP}/bin/jcode" <<'EOF'
#!/bin/sh
case "${1:-}" in
  --version) echo "jcode v0.99.1-dev (deadbee)" ;;
  version) printf 'version\tv0.99.1-dev (deadbee)\nsemver\t%s\nrelease_build\t%s\n' "${FAKE_VERSION}" "${FAKE_RELEASE_BUILD:-false}" ;;
  *) exit 2 ;;
esac
EOF
chmod +x "${TMP}/bin/jcode"
check "package.sh packages a binary that reports the release version" \
  env FAKE_VERSION=0.99.1-droidops.1 "${PACKAGE_SH}" "${TMP}/bin/jcode" 0.99.1-droidops.1 "${TMP}/dist"
check "archive jcode-linux-x86_64.tar.gz holds exactly the jcode binary" \
  sh -c '[ "$(tar -tzf "$0/jcode-linux-x86_64.tar.gz")" = "jcode" ]' "${TMP}/dist"
check "SHA256SUMS lists the archive and verifies" \
  sh -c 'cd "$0" && grep -Eq "^[0-9a-f]{64}  jcode-linux-x86_64.tar.gz$" SHA256SUMS && [ "$(wc -l < SHA256SUMS | tr -d " ")" = 1 ] && sha256sum -c SHA256SUMS' "${TMP}/dist"
check "packaged binary is executable" \
  sh -c 'mkdir -p "$0/x" && tar -xzf "$0/dist/jcode-linux-x86_64.tar.gz" -C "$0/x" && test -x "$0/x/jcode"' "${TMP}"
check_not "package.sh refuses a binary that reports another version" \
  env FAKE_VERSION=0.99.0 "${PACKAGE_SH}" "${TMP}/bin/jcode" 0.99.1-droidops.1 "${TMP}/dist-wrong"
check_not "package.sh refuses a binary with upstream's self-updater on" \
  env FAKE_VERSION=0.99.1-droidops.1 FAKE_RELEASE_BUILD=true "${PACKAGE_SH}" "${TMP}/bin/jcode" 0.99.1-droidops.1 "${TMP}/dist-updater"
check_not "package.sh ignores a runtime version override" \
  env FAKE_VERSION=0.99.0 JCODE_RUNTIME_RELEASE_SEMVER=0.99.1-droidops.1 "${PACKAGE_SH}" "${TMP}/bin/jcode" 0.99.1-droidops.1 "${TMP}/dist-override"
check "build.sh dry-runs as X.Y.Z-droidops.dryrun (jcode-build-meta refuses a numeric 0)" \
  grep -qF 'version="${cargo_version}-droidops.dryrun"' "${RELEASE_DIR}/build.sh"
check_not "package.sh refuses a missing binary" "${PACKAGE_SH}" "${TMP}/bin/nope" 0.99.1-droidops.1 "${TMP}/dist-missing"

# --- .gitlab-ci.yml contract -------------------------------------------------------------------
TAG_RULE='$CI_COMMIT_TAG =~ /^v[0-9]+\.[0-9]+\.[0-9]+-droidops\.[1-9][0-9]*$/ && $CI_COMMIT_REF_PROTECTED == "true"'
MR_RULE='$CI_PIPELINE_SOURCE == "merge_request_event"'
export TAG_RULE MR_RULE
check "version.sh uses the same tag pattern as the CI rules" \
  grep -qF "TAG_PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+-droidops\.[1-9][0-9]*\$'" "${VERSION_SH}"
for f in /jobs/blob-sign.yml /jobs/release-create.yml; do
  check "launch-sequence ${f} is included" \
    sh -c 'yq -e ".include[] | select(.project == \"DroidOpsInc/launch-sequence\") | .file[] | select(. == \"$1\")" "$0"' "${CI_FILE}" "${f}"
done
for job in release:build release:sign release:publish release:create; do
  check "${job} runs on a protected fork release tag" \
    sh -c 'yq -e ".\"$1\".rules[] | select(.if == strenv(TAG_RULE))" "$0"' "${CI_FILE}" "${job}"
done
check "release:build runs as a dry run on MRs that change the release path" \
  sh -c 'yq -e ".\"release:build\".rules[] | select(.if == strenv(MR_RULE)) | .changes[] | select(. == \"ci/release/**/*\")" "$0"' "${CI_FILE}"
for job in release:sign release:publish release:create; do
  check "${job} never runs outside a protected fork tag" \
    sh -c '[ "$(yq ".\"$1\".rules | length" "$0")" = 1 ]' "${CI_FILE}" "${job}"
done
check "release:sign extends .blob:sign over dist/SHA256SUMS" \
  sh -c '[ "$(yq ".\"release:sign\".extends" "$0")" = ".blob:sign" ] && [ "$(yq ".\"release:sign\".variables.BLOB_SIGN_FILE" "$0")" = "dist/SHA256SUMS" ]' "${CI_FILE}"
check "release:sign needs the build artifacts" \
  sh -c 'yq -e ".\"release:sign\".needs[] | select(.job == \"release:build\" and .artifacts == true)" "$0"' "${CI_FILE}"
check "release:publish needs build and signature" \
  sh -c 'yq -e ".\"release:publish\".needs[] | select(.job == \"release:build\")" "$0" && yq -e ".\"release:publish\".needs[] | select(.job == \"release:sign\")" "$0"' "${CI_FILE}"
check "release:create extends .release:create after publish, without a Harbor link" \
  sh -c '[ "$(yq ".\"release:create\".extends" "$0")" = ".release:create" ] && yq -e ".\"release:create\".needs[] | select(. == \"release:publish\" or .job == \"release:publish\")" "$0" && [ "$(yq ".\"release:create\".variables.RELEASE_HARBOR_LINK" "$0")" = "false" ]' "${CI_FILE}"
check "release:create links the archive, manifest and signature" \
  sh -c 'links="$(yq ".\"release:create\".variables.RELEASE_ASSETS_LINKS" "$0")"; for f in jcode-linux-x86_64.tar.gz SHA256SUMS SHA256SUMS.cose.sig; do echo "${links}" | grep -qF "packages/generic/jcode/\${CI_COMMIT_TAG}/${f}" || { echo "no link for ${f}"; exit 1; }; done' "${CI_FILE}"
check "every stage a job names is declared, release-create included" \
  sh -c 'for s in $(yq ".[] | select(tag == \"!!map\") | .stage | select(. != null)" "$0" | sort -u); do yq -e ".stages[] | select(. == \"${s}\")" "$0" >/dev/null || { echo "undeclared stage ${s}"; exit 1; }; done; yq -e ".stages[] | select(. == \"release-create\")" "$0"' "${CI_FILE}"

# --- no GitHub in the release path ------------------------------------------------------------
check_not "release path does not call GitHub" \
  grep -rnE 'gh release|api\.github\.com|github\.com/[^ ]*/releases|GITHUB_TOKEN|actions/' "${RELEASE_DIR}"
check_not "release build never sets JCODE_RELEASE_BUILD (upstream self-updater)" \
  grep -rnE '^[^#]*JCODE_RELEASE_BUILD *[:=]' "${RELEASE_DIR}" "${CI_FILE}"
check "build.sh clears an inherited JCODE_RELEASE_BUILD" grep -q 'unset JCODE_RELEASE_BUILD' "${RELEASE_DIR}/build.sh"

echo "${PASSES} passed, ${FAILS} failed"
[ "${FAILS}" -eq 0 ]
