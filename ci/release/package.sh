#!/bin/sh
# ci/release/package.sh BINARY VERSION OUT_DIR -- package a built jcode binary for a fork release.
#
# Writes OUT_DIR/jcode-linux-x86_64.tar.gz (one file, "jcode") and OUT_DIR/SHA256SUMS. The manifest is
# what release:sign signs (launch-sequence blob-sign), so one signature covers the archive. Refuses a
# binary whose --version does not name VERSION: a release must never ship a binary built for another.
set -eu

[ "$#" -eq 3 ] || { echo "usage: $0 BINARY VERSION OUT_DIR" >&2; exit 2; }
binary="$1"
version="$2"
out_dir="$3"
archive="jcode-linux-x86_64.tar.gz"

[ -f "${binary}" ] && [ -x "${binary}" ] || { echo "package.sh: ${binary} is not an executable file" >&2; exit 1; }
[ -n "${version}" ] || { echo "package.sh: empty version" >&2; exit 1; }

reported="$("${binary}" --version 2>&1)" || { echo "package.sh: ${binary} --version failed: ${reported}" >&2; exit 1; }
case "${reported}" in
  *"v${version} "* | *"v${version}" | *" ${version} "* | *" ${version}") ;;
  *) echo "package.sh: ${binary} reports '${reported}', the release is ${version}" >&2; exit 1 ;;
esac

stage="$(mktemp -d)"
trap 'rm -rf "${stage}"' EXIT
cp "${binary}" "${stage}/jcode"
chmod 0755 "${stage}/jcode"

mkdir -p "${out_dir}"
tar -C "${stage}" -czf "${out_dir}/${archive}" jcode
(cd "${out_dir}" && sha256sum "${archive}" > SHA256SUMS && sha256sum -c SHA256SUMS >/dev/null && cat SHA256SUMS)
echo "package.sh: jcode ${version} packaged in ${out_dir}"
