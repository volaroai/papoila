// English only: the code, its comments and its documents are too.
import { esc } from './art.mjs';
const pre = (s) => `<pre tabindex="0"><code>${esc(s.trim())}</code></pre>`;
const p = (...s) => s.map((x) => `<p>${x}</p>`).join('');
const map = (rows) => `<dl class="map">${rows.map(([a, b]) => `<dt>${a}</dt><dd>${b}</dd>`).join('')}</dl>`;

const wire = `<svg class="wire" viewBox="0 0 440 250" role="img" aria-label="At home the nursery phone and the parent phone talk directly over Wi-Fi. From outside home, a server you run introduces them."><g font-size="18" fill="#fbe3de" text-anchor="middle"><g fill="#38201f"><rect x="2" y="112" width="138" height="134" rx="22"/><rect x="300" y="112" width="138" height="134" rx="22"/></g><g font-weight="700"><text x="71" y="164">Nursery phone</text><text x="369" y="164">Parent phone</text><text x="220" y="160" font-size="17" fill="#f0998c">Direct Wi-Fi</text><text x="220" y="42">Your server</text></g><text x="71" y="190">microphone</text><text x="71" y="212">camera</text><text x="369" y="190">sound, screen</text><text x="369" y="212">alarm</text><path d="M150 176h140" stroke="#f0998c" stroke-width="8" stroke-linecap="round"/><text x="220" y="206" font-size="17">a heartbeat</text><text x="220" y="227" font-size="17">every 5 s</text><rect x="146" y="6" width="148" height="58" rx="20" fill="none" stroke="#c79e99" stroke-width="2"/><path d="M71 102q6-64 66-67M369 102q-6-64-66-67" fill="none" stroke="#c79e99" stroke-width="3" stroke-dasharray="3 9" stroke-linecap="round"/></g></svg>`;

export const dev = {
  title: 'For developers',
  description: 'How the two-phone baby monitor works, how to run it, and what is not proven yet.',
  intro: 'A Flutter app with native Kotlin and Swift, WebRTC between the phones, and an optional small server that you run yourself.',
  parts: [
    ['status', 'Where it stands', 'pink', p(
      'This is a test version. No full night has been completed and checked yet, and nobody independent has reviewed the security.',
      'All of the code is open, under the AGPL-3.0 licence: <a href="https://github.com/volaroai/papoila">github.com/volaroai/papoila</a>.')],
    ['how', 'How it works', 'dark', wire + p(
      'The nursery phone sends sound all the time, and the picture only to a phone that is looking. A heartbeat counts only if the microphone hears something and sound is really arriving.',
      'The parent phone shows “Checking” after 10 seconds without contact and sounds the alarm after 45. A second alarm, 2 to 3 minutes after the last heartbeat, is held by the phone’s system, so it doesn’t need the app to be running.',
      'Phones pair by QR code and then recognise each other’s keys, using the Noise Protocol Framework (<code>XXpsk3</code> to pair, <code>XX</code> after that). The WebRTC offer and answer travel inside that connection.',
      'Crying is labelled on the nursery phone by Google’s YAMNet model. It is only a label: loudness and lost-contact alarms are decided without it.')],
    ['run', 'Run it', '', p('You need Flutter 3.50.4 and an Android 16 phone. The iPhone code hasn’t been compiled yet.')
      + pre(`flutter run --release            # on a connected phone
flutter test                     # logic and screens
flutter test integration_test    # both ends of the real link on one device
flutter run -t lib/parent/preview.dart    # parent screens, pretend night`)
      + p('An older Android phone can be the nursery phone with a test build:')
      + pre(`flutter build apk --release --split-per-abi \\
  --target-platform android-arm64 -P testMinSdk=29`)],
    ['code', 'Find your way around', 'pink', map([
      ['<code>lib/link.dart</code>', 'Connection, heartbeats, and what counts as a good one'],
      ['<code>lib/pairing/</code>', 'Keys, handshakes, and who may listen'],
      ['<code>lib/night/</code>', 'Joins the screens to the link, the alarms and what the phone allows'],
      ['<code>lib/parent/</code>, <code>lib/nursery/</code>', 'The screens on each phone'],
      ['<code>lib/outside/</code>, <code>server/</code>', 'Listening from outside home'],
      ['<code>lib/l10n/</code>', 'Every word on screen, in English, French and Portuguese'],
      ['<code>android/</code>, <code>ios/</code>', 'Background service, alarms, and the backup alarm'],
      ['<code>docs/</code>', 'Pairing, video, crying, outside home, and the overnight test'],
      ['<code>site/</code>', 'This website'],
    ])],
    ['server', 'Host the server', '', p(
      'Only listening from outside home needs a server. It introduces the phones and can’t hear or see the nursery. It has only been tried on one computer, not yet with real phones or on Cloudflare.',
      'It runs on your own Cloudflare account, or on your machine with <code>workerd</code> and coturn:')
      + pre(`cd server
npm ci
npx wrangler login
npm run deploy
npm run code                        # makes your setup code
npx wrangler secret put SETUP_CODE  # until then it takes nobody`)
      + p('For mobile networks that refuse direct connections, add a TURN key as well. <code>server/README.md</code> has every step.')],
    ['limits', 'Not proven yet', 'pink', '<ul class="items">' + [
      ['A whole night', 'The alarm has worked in a 2-minute drill on one phone. Long nights, heat and battery are open.'],
      ['Security', 'The pairing was reviewed only by its author. It needs an independent review.'],
      ['Crying in a real nursery', 'On recordings it found 37 of 40 clear cries, and 338 of 457 clips recorded by parents. White noise hides crying from it.'],
      ['Several parents', 'Four phones at once worked on one computer, never yet with three real phones.'],
      ['Other networks', 'Without a Wi-Fi, the nursery phone can make its own network (Android only). It has only been tried on emulated phones. Many hotel and guest networks keep phones apart.'],
      ['Phone brands', 'Some close background apps, or drop alarms when an app is swiped away.'],
      ['iPhone and Mac', 'Postponed.'],
    ].map(([a, b]) => `<li><h3>${a}</h3><p>${b}</p></li>`).join('') + '</ul>'],
  ],
};
