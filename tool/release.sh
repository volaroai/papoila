#!/usr/bin/env bash
# Builds and signs what gets published: papoila.apk for the website and
# papoila.aab for Google Play. Publishes nothing. See docs/release.md.
#
#   --unsigned     build only. GitHub does this, and signs in a job of its own.
#   --skip-tests   don't run the analyser and the tests
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Stopped: $*" >&2; exit 1; }

out=build/release
unsigned='' skip_tests=''
for arg in "$@"; do
  case $arg in
    --unsigned) unsigned=yes ;;
    --skip-tests) skip_tests=yes ;;
    *) fail "unknown option $arg" ;;
  esac
done
# Better to know now than after building that there is nothing to sign with.
[[ -n $unsigned ]] || tool/sign.sh --check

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

if [[ -z $unsigned && -z ${PAPOILA_KEYSTORE_PASSWORD:-} ]]; then
  read -rsp "Password of the key: " PAPOILA_KEYSTORE_PASSWORD
  echo
  export PAPOILA_KEYSTORE_PASSWORD
fi

if [[ -z $skip_tests ]]; then
  flutter analyze
  flutter test
fi

# Gradle and the libraries never see the key: they build without a signature.
export PAPOILA_UNSIGNED=true
# Without the last option the APK would get a higher version code than the same
# version on Google Play, and Google Play could never update it.
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --dart-define=CHANNEL=direct -P force-version-code-ignoring-abi=true
# For every kind of processor. The libraries the app uses come for all of them, so
# with fewer Google Play would offer the app to phones where it can't start.
flutter build appbundle --release

rm -rf "$out"
mkdir -p "$out"
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$out/papoila-unsigned.apk"
cp build/app/outputs/bundle/release/app-release.aab "$out/papoila-unsigned.aab"

if [[ -n $unsigned ]]; then
  echo "Papoila $name ($code) is in $out, not signed."
  exit 0
fi
tool/sign.sh "$out" "$name"

cat <<END

Papoila $name ($code) is in $out. Nothing has been published.

  papoila.apk          for the website, through GitHub Releases
  papoila.apk.sha256   goes next to it
  papoila.aab          for Google Play only

docs/release.md says what to do next.
END
