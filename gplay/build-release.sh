#!/usr/bin/env bash
#
# Build and sign a release .aab for Google Play with jarsigner.
#
# Usage:
#   ./gplay/build-release.sh [--skip-build]
#
# The keystore defaults to gplay/release-key.jks and the alias to "guemaps".
# They can be overridden with GPLAY_KEYSTORE and GPLAY_KEY_ALIAS.
#
# Passwords are never written to disk or passed on the command line:
#   GPLAY_KEYSTORE_PASSWORD  keystore password. If unset, the script prompts.
#   GPLAY_KEY_PASSWORD       private key password, only needed when it differs
#                            from the keystore password.
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

KEYSTORE="${GPLAY_KEYSTORE:-$SCRIPT_DIR/release-key.jks}"
KEY_ALIAS="${GPLAY_KEY_ALIAS:-guemaps}"
AAB="$PROJECT_ROOT/app/build/outputs/bundle/release/app-release.aab"

usage() {
    sed -n '3,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

BUILD=true
for arg in "$@"; do
    case "$arg" in
        --skip-build)
            BUILD=false
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if ! command -v jarsigner >/dev/null 2>&1; then
    echo "Error: jarsigner was not found. Install a JDK and make sure it is on PATH." >&2
    exit 1
fi

if [[ ! -f "$KEYSTORE" ]]; then
    echo "Error: keystore not found at $KEYSTORE" >&2
    echo "Place release-key.jks in $SCRIPT_DIR or set GPLAY_KEYSTORE to its path." >&2
    exit 1
fi

if $BUILD; then
    echo "==> Building release bundle..."
    (cd "$PROJECT_ROOT" && ./gradlew :app:bundleRelease)
fi

if [[ ! -f "$AAB" ]]; then
    echo "Error: bundle not found at $AAB" >&2
    echo "Run without --skip-build first so Gradle can build it." >&2
    exit 1
fi

if [[ -z "${GPLAY_KEYSTORE_PASSWORD:-}" ]]; then
    if [[ ! -t 0 ]]; then
        echo "Error: GPLAY_KEYSTORE_PASSWORD is not set and stdin is not a terminal." >&2
        exit 1
    fi
    read -r -s -p "Keystore password: " GPLAY_KEYSTORE_PASSWORD
    echo
    if [[ -z "$GPLAY_KEYSTORE_PASSWORD" ]]; then
        echo "Error: password cannot be empty." >&2
        exit 1
    fi
fi
export GPLAY_KEYSTORE_PASSWORD

JARSIGNER_ARGS=(
    -verbose
    -sigalg SHA256withRSA
    -digestalg SHA-256
    -keystore "$KEYSTORE"
    -storepass:env GPLAY_KEYSTORE_PASSWORD
)

if [[ -n "${GPLAY_KEY_PASSWORD:-}" ]]; then
    export GPLAY_KEY_PASSWORD
    JARSIGNER_ARGS+=(-keypass:env GPLAY_KEY_PASSWORD)
fi

echo "==> Signing $AAB with alias '$KEY_ALIAS'..."
jarsigner "${JARSIGNER_ARGS[@]}" "$AAB" "$KEY_ALIAS"

echo "==> Verifying signature..."
jarsigner -verify "$AAB" >/dev/null

echo "==> Done. Signed bundle: $AAB"
