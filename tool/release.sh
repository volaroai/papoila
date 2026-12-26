#!/usr/bin/env bash
# Builds and signs what gets published: papoila.apk for the website and
# papoila.aab for Google Play. Publishes nothing. See docs/release.md.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Stopped: $*" >&2; exit 1; }

keystore="${PAPOILA_KEYSTORE:-$HOME/papoila-signing/papoila.p12}"
fingerprint_file=tool/release-key.sha256
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
out=build/release

[[ -f $keystore ]] || fail "there is no key at $keystore. docs/release.md says how to make one."
case "$(cd "$(dirname "$keystore")" && pwd -P)/" in
  "$(pwd -P)"/*) fail "the key is inside this repository. Move it out, so that it can't be published by mistake." ;;
esac
[[ -f $fingerprint_file ]] || fail "$fingerprint_file is missing. docs/release.md says how to make it."
grep -q 'applicationId = "ai.volaro.papoila"' android/app/build.gradle.kts ||
  fail "the app's ID isn't ai.volaro.papoila. Phones that have Papoila would see another app."
[[ -z $(git status --porcelain) ]] || fail "there are changes that aren't committed. People must be able to find the exact source."

version=$(sed -n 's/^version: *//p' pubspec.yaml)
name=${version%+*}
code=${version#*+}
[[ $name =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $code =~ ^[0-9]+$ ]] || fail "the version in pubspec.yaml should look like 1.2.0+20, not $version."
# The tag may be there already, as long as it marks exactly this source.
git fetch --quiet --tags origin || fail "the tags on GitHub couldn't be read."
tagged=$(git rev-parse -q --verify "refs/tags/v$name^{commit}" || true)
[[ -z $tagged || $tagged == "$(git rev-parse HEAD)" ]] ||
  fail "v$name marks other source than this. Check out that tag, or raise both numbers in pubspec.yaml."
last_tag=$(git tag --list 'v*' --sort=-v:refname | awk -v this="v$name" '$0 != this && !found { print; found = 1 }')
if [[ -n $last_tag ]]; then
  last_code=$(git show "$last_tag:pubspec.yaml" | sed -n 's/^version:.*+//p')
  ((code > last_code)) || fail "the number after the + must be higher than $last_code, the one in $last_tag."
fi

apksigner=$(find "$sdk/build-tools" -name apksigner -type f 2>/dev/null | sort -V | tail -1)
[[ -n $apksigner ]] || fail "apksigner isn't in $sdk/build-tools. Set ANDROID_HOME."
# apksigner needs a Java on the PATH. A Mac with only Android Studio has one
# inside it. Better to know now than after building.
if ! java -version >/dev/null 2>&1; then
  export PATH="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin:$PATH"
fi
"$apksigner" --version >/dev/null 2>&1 || fail "apksigner can't run. It needs Java on the PATH."

if [[ -z ${PAPOILA_KEYSTORE_PASSWORD:-} ]]; then
  read -rsp "Password of the key: " PAPOILA_KEYSTORE_PASSWORD
  echo
fi
export PAPOILA_KEYSTORE="$keystore" PAPOILA_KEYSTORE_PASSWORD

if [[ ${1:-} != --skip-tests ]]; then
  flutter analyze
  flutter test
fi

# Without the last option the APK would get a higher version code than the same
# version on Google Play, and Google Play could never update it.
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --dart-define=CHANNEL=direct -P force-version-code-ignoring-abi=true
# For every kind of processor. The libraries the app uses come for all of them, so
# with fewer Google Play would offer the app to phones where it can't start.
flutter build appbundle --release

rm -rf "$out"
mkdir -p "$out"
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$out/papoila.apk"
cp build/app/outputs/bundle/release/app-release.aab "$out/papoila.aab"

signed_by=$("$apksigner" verify --print-certs "$out/papoila.apk" | sed -n 's/.*certificate SHA-256 digest: *//p' | sort -u)
[[ $signed_by == "$(tr -d '[:space:]' < "$fingerprint_file")" ]] || {
  rm -rf "$out"
  fail "the APK isn't signed with the key in $fingerprint_file. Phones that have Papoila would refuse it."
}

sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
(cd "$out" && sha papoila.apk > papoila.apk.sha256)

cat <<END

Papoila $name ($code) is in $out. Nothing has been published.

  papoila.apk          for the website, through GitHub Releases
  papoila.apk.sha256   goes next to it
  papoila.aab          for Google Play only

docs/release.md says what to do next.
END
