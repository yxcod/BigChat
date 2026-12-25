#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
# ARM64 split versionCode is read from the signed artifact, never inferred.
"$HOME/BigChatKeys/bigchat-sign" build --build-name="${1:-1.0.1}" --build-number="${2:-2}"
