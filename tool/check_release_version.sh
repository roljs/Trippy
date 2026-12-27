#!/usr/bin/env bash
# Stops a release whose version, as entered on GitHub, is not the one in
# pubspec.yaml: the title of the run would be wrong.
#
#   tool/check_release_version.sh "1.2.2 (39)"
set -euo pipefail

cd "$(dirname "$0")/.."
version="$(sed -nE 's/^version: *([0-9.]+)\+([0-9]+)[[:space:]]*$/\1 (\2)/p' pubspec.yaml)"
if [[ -z "$version" || "${1:-}" != "$version" ]]; then
  echo "::error::Entered \"${1:-}\", but pubspec.yaml has \"$version\"."
  exit 1
fi
echo "Releasing $version"
