#!/bin/sh
# ci/release/publish.sh -- upload a fork release to this project's Generic Package Registry (job
# release:publish). Package "jcode", version = the tag (vX.Y.Z-droidops.N), files: the archive, the
# SHA256SUMS manifest and its Notation signature from release:sign. release:create links these URLs.
# The manifest is checked against the archive and against the signed copy before anything is uploaded.
set -eu

here="$(cd "$(dirname "$0")" && pwd)"
tag="${CI_COMMIT_TAG:?publish runs on fork release tags only}"
"${here}/version.sh" "${tag}" >/dev/null
: "${CI_API_V4_URL:?}" "${CI_PROJECT_ID:?}" "${CI_JOB_TOKEN:?}"
dist="${RELEASE_DIST_DIR:-dist}"
signing="${RELEASE_SIGNING_DIR:-signing}"
base="${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/packages/generic/jcode/${tag}"

[ -s "${signing}/SHA256SUMS.cose.sig" ] || { echo "publish.sh: ${signing}/SHA256SUMS.cose.sig is missing (release:sign artifacts)" >&2; exit 1; }
(cd "${dist}" && sha256sum -c SHA256SUMS) || { echo "publish.sh: ${dist}/SHA256SUMS does not match the archive" >&2; exit 1; }
cmp -s "${dist}/SHA256SUMS" "${signing}/SHA256SUMS" || { echo "publish.sh: the signed manifest differs from the built one" >&2; exit 1; }

for file in "${dist}/jcode-linux-x86_64.tar.gz" "${dist}/SHA256SUMS" "${signing}/SHA256SUMS.cose.sig"; do
  name="$(basename "${file}")"
  curl --fail-with-body --silent --show-error --retry 3 --retry-all-errors \
    --header "JOB-TOKEN: ${CI_JOB_TOKEN}" \
    --upload-file "${file}" "${base}/${name}" >/dev/null
  echo "publish.sh: uploaded ${name}"
done
echo "publish.sh: jcode ${tag} published to ${base}"
