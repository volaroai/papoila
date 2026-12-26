# Publishing a version

The app is built and published by hand, on your own computer, without GitHub Actions. Nothing here has been done
yet: no version has been published.

There is one app with one ID, `ai.volaro.papoila`, and one signing key everywhere.
Android lets one copy replace another only if both are the same. That is how somebody
can move from the direct download to Google Play and keep their pairing.

| | Direct download | Google Play |
| --- | --- | --- |
| File | `papoila.apk`, on GitHub Releases | `papoila.aab` |
| Updates | By hand, with a notice in the app if the family wants one | By Google Play |
| Signed by | The key below | Google, with a copy of the same key |

## Once, before the first version

The ID and the key can't be changed once people have the app: they would have to
remove it, install another one and pair again.

1. **The ID is chosen**: `applicationId` in `android/app/build.gradle.kts`. `namespace`
   only names the code, and may differ. Test versions up to 0.8.0 had another ID. They
   stay on a phone as a separate app and don't hand over their pairing, so remove them.
2. **Make the key**, outside this folder:

   ```sh
   mkdir -m 700 ~/papoila-signing
   keytool -genkeypair -storetype PKCS12 -keystore ~/papoila-signing/papoila.p12 \
     -alias papoila -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Papoila"
   ```

   `keytool` comes with Java, and with Android Studio. On a Mac where the command isn't
   found, or says there is no Java, first run
   `export PATH="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin:$PATH"`.
   It asks for a password: let a
   password manager make a long one. The name in the last line is public, in every copy.
3. **Back it up now**, as [below](#keeping-the-key).
4. **Write down its fingerprint**, which is public, and get it into `main` through a
   pull request, **before the release pull request is merged**. The version's tag must
   hold it, because the release script reads it from the source it builds, and refuses
   to finish if a version was signed with anything else.

   ```sh
   keytool -list -v -keystore ~/papoila-signing/papoila.p12 -alias papoila |
     sed -n 's/.*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f' > tool/release-key.sha256
   ```
5. **Verify who you are with Google.** Android has started to
   [ask this of developers outside Google Play too](https://developer.android.com/developer-verification/guides),
   in a few countries first and everywhere from 2027. A Google Play developer account
   covers both ways of publishing, so a second account isn't needed. Register the ID
   and the key there.
6. **Show the licences of others in the app.** Theirs ask for it, and there is no page
   for it yet.
7. **Open this repository.** The download, the notice in the app and the source code
   that the [licence](../LICENSE) promises all need it to be public.
8. **Finish a full night** on real phones, and check its log.

## Keeping the key

Whoever has the file and its password can publish an "update" to every phone. Whoever
loses them can never update the direct download again.

- Keep three copies of `papoila.p12`: on your computer, in a password manager as an
  attachment, and on a USB stick in another building.
- Keep the password in the password manager, and on paper apart from the USB stick.
- Try the copies once: run the `keytool -list` command from step 4 on each, and compare
  the result with `tool/release-key.sha256`.
- Never put the file or the password in this repository, a chat, an email or a build
  service. The script takes the password from the keyboard and doesn't store it.

Google Play keeps its own copy and can go on updating its copies of the app, but it
won't give the key back.

## Each version

1. Merge the release pull request. It raises both numbers in `pubspec.yaml`, updates
   [CHANGELOG.md](../CHANGELOG.md), tags the source as `v1.2.0` and drafts the release
   ([Versions](../CONTRIBUTING.md#versions)). Merging it runs one short GitHub Actions
   job, which builds nothing.
2. On the newest `main`, run `tool/release.sh`. If `main` has moved on since the release
   was drafted, check out its tag first. It checks the key, the ID and the
   version, runs the tests, builds and signs, and puts the files in `build/release/`. It
   publishes nothing. It needs Flutter and the Android SDK.
3. Install `papoila.apk` over the last version on two phones. They must still be paired,
   and the [alarm drill](overnight-test.md) must ring.
4. Add the files to the draft release:

   ```sh
   gh release upload v1.2.0 build/release/papoila.apk build/release/papoila.apk.sha256
   ```

   A release without `papoila.apk` must never be the latest one, because the website's
   button would lead nowhere.

   Keep the tag in the form `v1.2.0` and the file name `papoila.apk`. The app and the
   website look for exactly those.
5. Read the draft on GitHub and publish it as the **latest** release. A pre-release is
   invisible to the website's button and to the app.
6. Download it from the website with a phone, and install it.

If a version is bad, publish a new one with higher numbers. Android refuses to go back
to an older one. Until it is ready, mark the bad one as a pre-release, so that the
button gives people the version before.

## The website

`site/channels.mjs` holds one address per channel. Fill one in only when it works: the
"Get Papoila" section then appears, in all languages. **Merging a change to `site/`
publishes the website.** For the first version, also correct the places that say there
is nothing to download, such as the [README](../README.md).

## Google Play

1. Create the app in Play Console with the same ID.
2. **Before the first release on any track, testing included**, open the Play app
   signing page, choose **Change key**, and provide a copy of your own key by following
   the instructions there. Otherwise Google makes a different key, and its copies can't
   replace the direct download. This choice
   [closes with the first open test or production release](https://support.google.com/googleplay/android-developer/answer/9842756).
   Android's guide says the same about
   [one key for several stores](https://developer.android.com/studio/publish/app-signing).
3. Compare the SHA-256 fingerprint on that page with `tool/release-key.sha256`.
4. Upload `papoila.aab`. The same key signs the upload. Google recommends a separate
   upload key, which guards the real one when it is kept away from the build computer.
   Here it can't be, because it also signs the direct download.
5. Say in the store text where the source code is. The
   [app store permission](../LICENSE-APP-STORES.md) needs that.
6. A new personal account first needs
   [a closed test with 12 people for 14 days](https://support.google.com/googleplay/android-developer/answer/14151465).
7. Install a test copy from Google Play over the direct download. It must keep its
   pairing. Only then fill in the address in `site/channels.mjs`.

Don't accept a **key upgrade** in Play Console later without planning for the direct
download. Google Play would sign with a new key, and the two kinds of copy would drift
apart.

Not tried yet: handing the key to Play Console, and one kind of copy replacing the other
on a real phone.

## The notice about a new version

Only `papoila.apk` has it, because it is built with `--dart-define=CHANNEL=direct`.
Google Play [doesn't allow](https://support.google.com/googleplay/android-developer/answer/16559646)
an app to update itself any other way, so its copy is built without.

- **It asks first.** Until somebody says yes, nothing is sent.
- **It looks at most once a day**, when the page a phone opens on is in front. Never while
  a phone is listening or being set up, and never with a notification or a sound.
- **It asks GitHub one public question**: what is the latest release of Papoila? GitHub
  sees the internet address of the home, the time, and that Papoila asked. The question
  holds no version, no name, no number for the phone, and nothing about the family.
- **It installs nothing.** It opens the website, which explains how. Whatever GitHub
  answers, only three numbers from it can reach the screen.
- **Without internet it stays quiet** and tries again another day.
