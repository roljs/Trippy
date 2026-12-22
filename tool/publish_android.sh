#!/usr/bin/env bash
# Builds the Android app bundle and uploads it to Google Play (macOS).
# On Windows use tool/publish_android.ps1. Setup and options: docs/android-release.md
#
#   tool/publish_android.sh [--track internal|alpha|beta|production]
#                           [--dry-run] [--skip-build]
#   tool/publish_android.sh --save-key /path/to/key.json
#   tool/publish_android.sh --forget-key
set -euo pipefail

# The key is kept in the login Keychain under this name.
service=trippy-google-play
track=internal
dry_run=false
skip_build=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --track) track="$2"; shift 2 ;;
    --dry-run) dry_run=true; shift ;;
    --skip-build) skip_build=true; shift ;;
    --save-key)
      grep -q '"type": *"service_account"' "$2" ||
        { echo "$2 is not a Google service account key." >&2; exit 1; }
      # Through stdin, so that the key never shows up in the process list.
      printf 'add-generic-password -U -a %s -s %s -w %s\n' \
        "$USER" "$service" "$(base64 < "$2" | tr -d '\n')" | security -i
      echo "Key stored in the Keychain. You can now delete $2."
      exit 0 ;;
    --forget-key)
      security delete-generic-password -a "$USER" -s "$service" >/dev/null 2>&1 || true
      echo "Stored key removed."
      exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if key="$(security find-generic-password -a "$USER" -s "$service" -w 2>/dev/null)"; then
  # Only for this run and the programs it starts; never written to disk.
  ANDROID_PUBLISHER_CREDENTIALS="$(printf '%s' "$key" | base64 --decode)"
  export ANDROID_PUBLISHER_CREDENTIALS
  unset key
elif ! grep -q '^playServiceAccountKey=' android/key.properties 2>/dev/null &&
     [[ -z "${PLAY_SERVICE_ACCOUNT_KEY:-}" ]]; then
  echo "No Google Play key. Store one first: tool/publish_android.sh --save-key /path/to/key.json" >&2
  exit 1
fi

if [[ "$skip_build" == false ]]; then
  flutter build appbundle --release
fi

# --rerun: otherwise Gradle skips the upload after an interrupted run
args=(publishReleaseBundle --rerun --artifact-dir "$root/build/app/outputs/bundle/release" --track "$track")
[[ "$dry_run" == true ]] && args+=(-PplayCommit=false)
(cd android && ./gradlew "${args[@]}")
