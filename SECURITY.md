# Security

A baby monitor is a microphone in a bedroom, so reports are very welcome.

## Report a problem

Please don't open a public issue. Use **Report a vulnerability** on this
repository's **Security** tab, which only the maintainers can read. Say which
version you used, what an attacker could do, and how to repeat it.

Papoila is a small project without a bug bounty. We answer as soon as we can and
will tell you when a fix is out. Only the newest version gets fixes.

## What to expect of it today

- **Nobody independent has reviewed the security.** The pairing was reviewed only
  by its author. Its design, that review and the accepted weaknesses are in
  [docs/pairing.md](docs/pairing.md).
- The app is a test version. Don't rely on it for privacy or safety yet.

Most useful to look at: `lib/pairing/`, which holds the handshake and the list of
phones that may listen, `lib/link.dart`, and `lib/outside/` with `server/`.
[docs/outside-home.md](docs/outside-home.md) says what the server can and can't
learn.

If you share a night log, look through it first. It holds times, battery levels
and what the app heard about loudness, but should never hold sound or keys. If it
does, that is a problem to report.
