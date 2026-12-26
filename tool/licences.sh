#!/usr/bin/env bash
# Fetches the licence texts of the native libraries in the Android app, which
# Flutter doesn't collect. Run it after changing a version below, once the app
# has been built. See THIRD_PARTY.md.
set -euo pipefail
cd "$(dirname "$0")/.."

litert=2.5.0
# Which webrtc-sdk/android commit WEBRTC.md is taken from, for this AAR version.
webrtc=150.7871.10
webrtc_licences=bb65bd8b5e8289b86cbbb322c9825d682caed918
# The branch of WebRTC that the version is built from.
webrtc_branch=m150_release

out=assets/licences
cache="${GRADLE_USER_HOME:-$HOME/.gradle}/caches/modules-2/files-2.1"
aar=$(find "$cache/com.google.ai.edge.litert/litert/$litert" -name "litert-$litert.aar" | head -1)
[[ -n $aar ]] || { echo "Build the Android app first: LiteRT $litert isn't in $cache." >&2; exit 1; }

mkdir -p "$out"
unzip -p "$aar" LICENSE | gzip -9n > "$out/litert.txt.gz"
unzip -p "$aar" THIRD_PARTY_NOTICE.txt | gzip -9n > "$out/litert-third-party.txt.gz"
curl -fsSL "https://raw.githubusercontent.com/webrtc-sdk/android/$webrtc_licences/Licenses/WEBRTC.md" |
  gzip -9n > "$out/webrtc.md.gz"
curl -fsSL "https://raw.githubusercontent.com/webrtc-sdk/android/$webrtc_licences/LICENSE" > "$out/webrtc-android.txt"
curl -fsSL "https://raw.githubusercontent.com/webrtc-sdk/webrtc/$webrtc_branch/PATENTS" > "$out/webrtc-patents.txt"
printf 'litert %s\nwebrtc %s\n' "$litert" "$webrtc" > "$out/versions.txt"
