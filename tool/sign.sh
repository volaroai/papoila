#!/usr/bin/env bash
# Signs what tool/release.sh built. The only code that touches the key, on your
# own computer and on GitHub alike. See docs/release.md.
#
#   tool/sign.sh --check              is everything there to sign with?
#   tool/sign.sh <folder> <version>   sign papoila-unsigned.apk and .aab in it
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd -P)"

fail() { echo "Stopped: $*" >&2; exit 1; }

keystore="${PAPOILA_KEYSTORE:-$HOME/papoila-signing/papoila.p12}"
fingerprint_file="$here/tool/release-key.sha256"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"

[[ -f $keystore ]] || fail "there is no key at $keystore. docs/release.md says how to make one."
case "$(cd "$(dirname "$keystore")" && pwd -P)/" in
  "$here"/*) fail "the key is inside this repository. Move it out, so that it can't be published by mistake." ;;
esac
[[ -f $fingerprint_file ]] || fail "tool/release-key.sha256 is missing. docs/release.md says how to make it."
fingerprint=$(tr -d '[:space:]' < "$fingerprint_file")

apksigner=$(find "$sdk/build-tools" -name apksigner -type f 2>/dev/null | sort -V | tail -1)
[[ -n $apksigner ]] || fail "apksigner isn't in $sdk/build-tools. Set ANDROID_HOME."
aapt2="$(dirname "$apksigner")/aapt2"
# apksigner needs a Java on the PATH. A Mac with only Android Studio has one
# inside it. Better to know now than after building.
if ! java -version >/dev/null 2>&1; then
  export PATH="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin:$PATH"
fi
"$apksigner" --version >/dev/null 2>&1 || fail "apksigner can't run. It needs Java on the PATH."
command -v jarsigner >/dev/null && command -v keytool >/dev/null || fail "jarsigner and keytool, which come with Java, aren't on the PATH."

[[ ${1:-} == --check ]] && exit 0

[[ $# == 2 ]] || fail "usage: tool/sign.sh <folder> <version>"
dir=$1
version=$2
[[ -f $dir/papoila-unsigned.apk && -f $dir/papoila-unsigned.aab ]] || fail "there is nothing to sign in $dir."

# Only Papoila, in the version that was asked for, gets the signature.
badging=$("$aapt2" dump badging "$dir/papoila-unsigned.apk")
package=$(grep '^package:' <<< "$badging")
[[ $package == "package: name='ai.volaro.papoila' "* ]] || fail "the APK isn't ai.volaro.papoila: $package"
[[ $package == *" versionName='$version'"* ]] || fail "the APK isn't version $version: $package"
! grep -q '^application-debuggable' <<< "$badging" || fail "the APK can be debugged. It isn't a release build."

if [[ -z ${PAPOILA_KEYSTORE_PASSWORD:-} ]]; then
  read -rsp "Password of the key: " PAPOILA_KEYSTORE_PASSWORD
  echo
fi
export PAPOILA_KEYSTORE_PASSWORD

# A failure must not leave behind something that looks ready to publish.
done_signing=''
trap '[[ -n $done_signing ]] || rm -f "$dir/papoila.apk" "$dir/papoila.apk.sha256" "$dir/papoila.aab"' EXIT

"$apksigner" sign --ks "$keystore" --ks-key-alias papoila \
  --ks-pass env:PAPOILA_KEYSTORE_PASSWORD --v4-signing-enabled false \
  --out "$dir/papoila.apk" "$dir/papoila-unsigned.apk"
jarsigner -keystore "$keystore" -storetype PKCS12 -storepass:env PAPOILA_KEYSTORE_PASSWORD \
  -sigalg SHA256withRSA -digestalg SHA-256 \
  -signedjar "$dir/papoila.aab" "$dir/papoila-unsigned.aab" papoila >/dev/null

signed_by=$("$apksigner" verify --print-certs "$dir/papoila.apk" | sed -n 's/.*certificate SHA-256 digest: *//p' | sort -u)
bundle_by=$(keytool -J-Duser.language=en -printcert -jarfile "$dir/papoila.aab" |
  sed -n 's/.*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f' | sort -u)
[[ $signed_by == "$fingerprint" && $bundle_by == "$fingerprint" ]] ||
  fail "this isn't the key in tool/release-key.sha256. Phones that have Papoila would refuse the app."

sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
(cd "$dir" && sha papoila.apk > papoila.apk.sha256)
rm "$dir/papoila-unsigned.apk" "$dir/papoila-unsigned.aab"
done_signing=yes
