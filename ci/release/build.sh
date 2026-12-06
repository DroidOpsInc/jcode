#!/bin/sh
# ci/release/build.sh -- build and package the fork's Linux x86_64 release (job release:build).
#
# On a fork release tag (vX.Y.Z-droidops.N) it builds that version; on a merge request it is a dry run
# of the same path as X.Y.Z-droidops.dryrun (Cargo.toml's version; a valid release identity that no tag
# can carry), so a change to the release path is proved before it merges. The tag's X.Y.Z must equal Cargo.toml's [package] version.
#
# JCODE_BUILD_SEMVER stamps the version. JCODE_RELEASE_BUILD is never set: it turns on upstream's
# self-updater, which checks github.com/1jehuang/jcode and would replace this signed fork binary with
# upstream's release. Fork hosts update by installing the next fork release.
set -eu

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "${here}/../.." && pwd)"
out_dir="${RELEASE_DIST_DIR:-${root}/dist}"

cargo_version="$(sed -n '/^\[package\]/,/^\[/{s/^version *= *"\(.*\)"/\1/p}' "${root}/Cargo.toml" | head -1)"
[ -n "${cargo_version}" ] || { echo "build.sh: no [package] version in Cargo.toml" >&2; exit 1; }

if [ -n "${CI_COMMIT_TAG:-}" ]; then
  version="$("${here}/version.sh" "${CI_COMMIT_TAG}")"
  case "${version}" in
    "${cargo_version}"-droidops.*) ;;
    *) echo "build.sh: tag ${CI_COMMIT_TAG} does not match Cargo.toml version ${cargo_version}" >&2; exit 1 ;;
  esac
else
  version="${cargo_version}-droidops.dryrun"
  echo "build.sh: no tag, dry run as ${version}"
fi

unset JCODE_RELEASE_BUILD
export JCODE_BUILD_SEMVER="${version}"
export JCODE_CI_BUILD=1
cd "${root}"
cargo build --release --locked --bin jcode
git diff --exit-code -- Cargo.lock

"${here}/package.sh" "${CARGO_TARGET_DIR:-${root}/target}/release/jcode" "${version}" "${out_dir}"
printf 'RELEASE_VERSION=%s\n' "${version}" > "${out_dir}/release.env"
