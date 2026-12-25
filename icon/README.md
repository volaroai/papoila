# App icon

The full pink circle that means "listening", holding a small one. Yellow
is left out because it means lost contact.

`make_icons.js` draws every file from that one shape. Change it there, then run
`node icon/make_icons.js` (needs Playwright with Chromium).

- Android: `android/app/src/main/res`, including the single-colour version for
  themed icons and the two notification icons. The alarm uses a broken ring.
- iPhone: `ios/Runner/Assets.xcassets/AppIcon.appiconset`, with dark and tinted
  versions.
- Mac: `macos/AppIcon.appiconset` here, because there is no Mac app yet. When
  there is, copy it into `macos/Runner/Assets.xcassets/`.

Neither the iPhone nor the Mac files have been compiled in Xcode.
