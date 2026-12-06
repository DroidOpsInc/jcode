#!/bin/sh
# ci/release/package.sh BINARY VERSION OUT_DIR -- package a built jcode binary for a fork release.
#
# Writes OUT_DIR/jcode-linux-x86_64.tar.gz (one file, "jcode") and OUT_DIR/SHA256SUMS. The manifest is
# what release:sign signs (launch-sequence blob-sign), so one signature covers the archive.
#
# Reads the binary's own "jcode version" report and refuses it unless its semver is VERSION (a release
# must never ship a binary built for another) and release_build is false (upstream's self-updater, which
# would replace the fork binary from GitHub, is off). --version is not used: without JCODE_RELEASE_BUILD
# it names the dev line (vX.Y.Z-dev), by upstream's design. A JCODE_RUNTIME_RELEASE_SEMVER in the
# environment would override the report, so it is cleared, and HOME is a scratch directory.
set -eu

[ "$#" -eq 3 ] || { echo "usage: $0 BINARY VERSION OUT_DIR" >&2; exit 2; }
binary="$1"
version="$2"
out_dir="$3"
archive="jcode-linux-x86_64.tar.gz"

[ -f "${binary}" ] && [ -x "${binary}" ] || { echo "package.sh: ${binary} is not an executable file" >&2; exit 1; }
[ -n "${version}" ] || { echo "package.sh: empty version" >&2; exit 1; }

stage="$(mktemp -d)"
trap 'rm -rf "${stage}"' EXIT

report="$(env -u JCODE_RUNTIME_RELEASE_SEMVER HOME="${stage}" "${binary}" version 2>&1)" \
  || { echo "package.sh: ${binary} version failed: ${report}" >&2; exit 1; }
field() { printf '%s\n' "${report}" | sed -n "s/^$1	//p" | head -1; }
semver="$(field semver)"
release_build="$(field release_build)"
[ "${semver}" = "${version}" ] \
  || { echo "package.sh: ${binary} reports semver '${semver}', the release is ${version}" >&2; exit 1; }
[ "${release_build}" = "false" ] \
  || { echo "package.sh: ${binary} has release_build '${release_build}': upstream's self-updater must be off" >&2; exit 1; }
mkdir -p "${stage}/pkg"
cp "${binary}" "${stage}/pkg/jcode"
chmod 0755 "${stage}/pkg/jcode"

mkdir -p "${out_dir}"
tar -C "${stage}/pkg" -czf "${out_dir}/${archive}" jcode
(cd "${out_dir}" && sha256sum "${archive}" > SHA256SUMS && sha256sum -c SHA256SUMS >/dev/null && cat SHA256SUMS)
echo "package.sh: jcode ${version} packaged in ${out_dir}"
