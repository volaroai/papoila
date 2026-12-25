# Listening from outside home

A parent phone that can't find the nursery phone on the Wi-Fi can call it through
a server that the family runs itself. `server/README.md` says how to set one up.
Without one, nothing leaves the home network.

## In what order

1. The home network, as in `pairing.md`.
2. On the mobile network at once, and on any Wi-Fi after 5 seconds: the server.
   It introduces the two phones, and then sound and picture go straight between
   them.
3. When both networks refuse a direct connection: a TURN relay, which carries
   what the phones encrypted.

A call that has begun doesn't need the server any more. If the server or its
internet connection fails, those who are listening go on listening.

## What the server is told

The nursery phone keeps one line open to the server, and tells it which phones
may call. Those phones are known to it only by the hash of a token.

- The family's name is the hash of a token that only the nursery phone has, so
  nobody can pose as the nursery phone.
- Each parent phone has a token of its own. All of them come from the nursery
  phone's private key, so there is no second list to keep.
- A parent phone gets its token from the nursery phone, over their encrypted
  connection. It has to connect once at home after the server was set up.
- Removing a phone ends its token, its calls and its relay access at once. While
  it is away it sees lost contact, and not that it was removed.

## What the server can't do

A token opens a line and nothing more. Over that line both phones run the same
`Noise_XX` handshake as at home, and the certificates of the sound and picture
travel inside it.

- **Listen or watch:** it sees encrypted bytes.
- **Pose as the nursery phone:** the parent phone hangs up on any other key.
- **Let a phone in:** the nursery phone refuses a key that it doesn't remember.
- **Pair a phone:** the nursery phone takes no pairing over this line.

`test/outside/server_test.dart` checks each of these but the first, for which
`test/pairing/secure_link_test.dart` stands.

## What it can do, or learn

- It can stop calls from outside home. The parent phone's alarm then rings.
- It sees when phones connect, from which internet address, and how many there
  are.
- The relay sees how much data passes. Sound normally takes more when it is loud,
  which would give away crying, so calls through the server ask for sound of a
  constant size. The size of the picture may still hint at movement.

## The relay's limit

Parent phones count what was relayed and tell the server every 2 minutes. At
`RELAY_GB_A_MONTH` the server gives out no more relay access, and only direct
connections work until the next month. Calls under way go on. The server can't
check the count, which is fine for one family and not for a public service.

Relay access lasts 24 hours, and a call always starts with at least 14 left.

## Not done

- No independent review. The AI model Claude wrote this and checked it.
- Not tried on real phones, on a mobile network or on Cloudflare itself. It was
  tested on one Linux computer, with real sound, and with coturn as the relay.
- No push messages. The parent phone's own alarm notices lost contact.
- iPhone: never compiled.
