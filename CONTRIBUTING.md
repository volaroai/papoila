# Contributing

Thank you for helping. Papoila is an early test version, so the most useful
thing is often not code.

## Without writing code

- **Run a night** with two spare phones and tell us what happened, good or bad:
  [docs/overnight-test.md](docs/overnight-test.md). Say which phones and Android
  versions. Keep using the baby monitor you trust.
- **Read the words** in French or Portuguese. No native speaker has checked them.
- **Report a bug** as an issue. Security problems go [another way](SECURITY.md).

## Everything here is public

Strangers can read every commit, pull request, issue and picture, and old
versions stay readable after an edit. So leave out:

- sound, pictures or video of a child, yours or anybody else's
- other people's names, addresses, and what you know about their homes or phones
- passwords, keys, setup links, pairing codes, and night logs you haven't read
- links that only some people can open, such as private chats and documents
- paths from your own computer

Write so that somebody new can follow without knowing any earlier conversation.
The model of a phone is fine when it matters to a bug.

## Code

For anything larger than a fix, open an issue first, so that we agree before you
spend your evening on it. The [README](README.md#develop) says how to run the app
and where things are.

```sh
flutter pub get
flutter analyze
flutter test
```

Say in the pull request what you checked, on which phone, and what you did not
check. The tests compare pictures of the screens. If you changed one on purpose,
run `flutter test --update-goldens` on Linux and look at the new pictures.

GitHub does not run the tests on its own yet, so please run them yourself.

## Versions

The title of each commit that reaches `main` decides the next version, so write
it like this ([Conventional Commits](https://www.conventionalcommits.org)):

| Title starts with | Meaning | Next version after 0.8.0 |
| --- | --- | --- |
| `fix:` | Something was broken | 0.8.1 |
| `feat:` | Something new | 0.9.0 |
| `feat!:` or `fix!:` | Phones must be set up or updated together | 0.9.0 |
| `docs:`, `test:`, `ci:`, `chore:`, `refactor:` | Nothing a user would notice | No release |

The titles under `feat:` and `fix:` become [CHANGELOG.md](CHANGELOG.md), so
write them for the person testing the app. Changes to the website alone have no
version.

A release pull request collects what has changed since the last version. Merging
it raises the version and build number in `pubspec.yaml`, tags the code and
publishes the release. It does not build the app. Version 1.0.0 means people can
rely on Papoila, so it is only ever set on purpose, by adding `Release-As: 1.0.0`
to a commit message.

## Rules that keep a night safe

1. **Never say that all is well without proof.** The state on screen comes only
   from how long ago the nursery was last heard.
2. **No alarm may depend on anything clever.** Crying detection is a label.
   Loudness and lost contact are decided without it.
3. **Yellow means lost contact**, and nothing else.
4. **An error says what is wrong and one thing to do next.**
5. **Home works without internet**, an account or a server.
6. **No trackers**, and nothing is sent anywhere that the family didn't set up.
7. Every new word goes into all three files in `lib/l10n/`.
8. Don't claim more than was measured, in the app, the documents or the website.

## Sign your commits off

There is no contributor agreement to sign, and you keep the copyright of your
work. Add `Signed-off-by: Your Name <you@example.org>` to each commit, which
`git commit -s` does for you. It says that you may contribute the work under this
project's [licence](LICENSE) and its [app store permission](LICENSE-APP-STORES.md),
as set out in the [Developer Certificate of Origin](https://developercertificate.org).
The address becomes public. GitHub can
[give you a private one](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address).
