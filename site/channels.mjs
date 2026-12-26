// Where people can get the app. A channel that is empty doesn't exist yet, and
// the site doesn't mention it. With both empty there is no "Get" section at all.
//
// Merging a change here publishes it. docs/release.md says when.
export const channels = {
  // https://play.google.com/store/apps/details?id=<the app's ID>
  play: '',
  // https://github.com/volaroai/papoila/releases/latest/download/papoila.apk
  direct: 'https://github.com/volaroai/papoila/releases/latest/download/papoila.apk',
};

// The oldest Android that the published app installs on. Matches minSdk.
export const android = 16;
