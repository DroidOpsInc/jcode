#!/bin/sh
# ci/release/version.sh TAG -- print the release version of a fork release tag, or fail.
#
# Fork releases are tagged vX.Y.Z-droidops.N on master: X.Y.Z is the upstream version in Cargo.toml,
# N counts the fork's own releases of it. Upstream's tags (vX.Y.Z, v1.0.0-preview.N, ...) reach this
# repo through the daily upstream-sync and must never start a release, so anything else is refused.
# The .gitlab-ci.yml release rules use the same pattern (tests/ci/gitlab_release_test.sh checks both).
set -eu

# N starts at 1: jcode-build-meta (release_semver) refuses a numeric identifier 0 or one with a leading
# zero, and would then stamp a dev version instead of the release.
TAG_PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+-droidops\.[1-9][0-9]*$'

[ "$#" -eq 1 ] || { echo "usage: $0 TAG" >&2; exit 2; }
tag="$1"
# printf | grep -x would accept a tag with a newline in it; refuse any whitespace first.
case "${tag}" in
  *[[:space:]]* | "") echo "version.sh: '${tag}' is not a fork release tag (vX.Y.Z-droidops.N)" >&2; exit 1 ;;
esac
if ! printf '%s\n' "${tag}" | grep -Eq "${TAG_PATTERN}"; then
  echo "version.sh: '${tag}' is not a fork release tag (vX.Y.Z-droidops.N)" >&2
  exit 1
fi
printf '%s\n' "${tag#v}"
