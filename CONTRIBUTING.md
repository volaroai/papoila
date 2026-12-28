# Contributing

Thank you for helping. Papoila is an early test version, so the most useful
thing is often not code.

## Without writing code

- **Run a night** with two spare phones and tell us what happened, good or bad:
  [docs/overnight-test.md](docs/overnight-test.md). Say which phones and Android
  versions. Keep using the baby monitor you trust.
- **Read the words** in French or Portuguese. No native speaker has checked them.
- **Report a bug** as an issue. Security problems go [another way](SECURITY.md).
- **Suggest an idea** as an issue, starting with the problem it solves.

Please be kind to each other. The [code of conduct](CODE_OF_CONDUCT.md) is short.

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

1. **Talk first about anything larger than a fix.** Open an issue, so that we
   agree before you spend your evening on it. Small fixes can come straight away.
2. **Fork the repository** and make a branch in your fork. The
   [README](README.md#develop) says how to run the app and where things are.
3. **Keep it to one change**, and add a test if the behaviour changes.
4. **Run the checks** below and [sign your commits off](#sign-your-commits-off).
5. **Open a pull request** to `main`. A draft is welcome if you want an early
   opinion.

```sh
flutter pub get
flutter analyze
flutter test
```

Say in the pull request what you checked, on which phone, and what you did not
check. The tests compare pictures of the screens. If you changed one on purpose,
run `flutter test --update-goldens` on Linux and look at the new pictures.

GitHub runs them again on your pull request, and builds the Android app. For a
first contribution it waits until the maintainer lets it run.

You may use AI tools, as this project does. Say so in the pull request, and send
only what you have read, understood and tested yourself.

## Who decides

| Who | Can |
| --- | --- |
| Anyone | Open issues, review and comment, and send pull requests from a fork |
| Reviewers | Also sort issues and review by request. There are none yet. People who have helped well for a while are invited |
| The maintainer | Accept or decline, merge, and release |

The maintainer is named in [CODEOWNERS](.github/CODEOWNERS), and for now is the
only one who merges. Every change to `main` goes through a pull request, the
maintainer's own too. We squash each one into a single commit.

This is a spare-time project, so an answer can take a while. After two weeks of
silence, a friendly reminder is fine. A "no" is about the change and not about
you, and it comes with the reason. As the licence says, you may always go your
own way in a fork.

## Changes that need extra care

A mistake in these can leave a parent asleep, or let a stranger listen:

- **Alarms and lost contact:** `lib/link.dart`, `lib/night/`, and the services
  and alarms in `android/` and `ios/`
- **Pairing, encryption and the server:** `lib/pairing/`, `lib/outside/`, `server/`

Open an issue before you start, and keep the change free of anything else. It is
merged only after:

1. it has tests for what happens when things go wrong;
2. someone has tried it on two real phones, with the matching steps of the
   [overnight test](docs/overnight-test.md), and wrote down the result;
3. for pairing, encryption and the server, the pull request says what an attacker
   could try, and [docs/pairing.md](docs/pairing.md) or
   [docs/outside-home.md](docs/outside-home.md) still tells the truth.

No two phones? Send it anyway and say so. It waits until somebody has tried it.

## Versions

The title of each commit that reaches `main` decides the next version. Each pull
request is squashed into one commit, so write its title (and, if it has only one
commit, that commit's title) like this ([Conventional Commits](https://www.conventionalcommits.org)):

| Title starts with | Meaning | Next version after 0.9.0 |
| --- | --- | --- |
| `fix:` | Something was broken | 0.9.1 |
| `feat:` | Something new | 0.10.0 |
| `feat!:` or `fix!:` | Phones must be set up or updated together | 0.10.0 |
| `docs:`, `test:`, `ci:`, `chore:`, `refactor:` | Nothing a user would notice | No release |

The titles under `feat:` and `fix:` become [CHANGELOG.md](CHANGELOG.md), so
write them for the person testing the app. Changes to the website alone have no
version.

A release pull request collects what has changed since the last version. Merging
it raises the version and build number in `pubspec.yaml`, tags the code and
drafts the release. GitHub then builds the app and signs it once that is approved,
but publishes nothing: [docs/release.md](docs/release.md) says how that is done. Version 1.0.0 means people can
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
6. **No trackers**, and nothing is sent anywhere that the family didn't set up or say
   yes to.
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
