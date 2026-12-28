# The website

A front page for parents, a how-to and a privacy policy, all in English, French
and Portuguese,
and a page for developers in
English. Plain files, no dependencies, no trackers,
no cookies, and nothing loaded from other sites.

```sh
node build.mjs              # writes dist/
node build.mjs --preview    # also writes preview.html, every page in one file,
                            # before and after there is something to download
```

| File | Holds |
| --- | --- |
| `site.mjs` | The app's name and the site's address. Fill in the address before going live |
| `channels.mjs` | Where people can get the app: one address per channel, empty until it exists |
| `words/` | Every word parents read, one file per language |
| `developers.mjs` | The page for developers |
| `art.mjs`, `style.css` | Drawings and look, taken from the app |
| `night.js` | The pretend night on the front page |

Without an address, the pages ask search engines to stay away. Without a name,
they also show a dashed placeholder.

## Rules for the words

- Nothing about reliability, safety, encryption or health that hasn't been shown.
- No reviews, ratings or numbers of users that aren't real.
- The privacy policy says what the code does. When the app starts to keep or send
  something else, change it, its date and the answers in `docs/google-play.md`.
- Yellow means lost contact, as in the app, and nothing else.
- Button names match `lib/l10n/`. Change both together.

## Going live

Cloudflare Pages builds this folder from `main`, so merging a change here publishes it.
Look at the preview first. This is separate from the app's own server in `server/`.
