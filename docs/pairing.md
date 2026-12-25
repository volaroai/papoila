# How phones pair and stay paired

One nursery phone serves several parent phones. Each of them is paired once, by
scanning a code. After that they find each other on the home Wi-Fi and connect by themselves, without internet
and without a server.

From outside home they can use a server that the family runs itself. It is off
until somebody sets it up, and `outside-home.md` explains it.

## What survives what

| Event | Still paired? |
| --- | --- |
| The app or the phone restarts | Yes. Open the app and start, with no scan |
| The nursery phone gets a new address | Yes, also in the middle of a night |
| The app is updated | Yes |
| The app is deleted and installed again, or its data is cleared | No. Scan again, and remove the old entry on the nursery phone |
| A new phone is set up from the old one | No. A pairing belongs to one phone |
| A phone that was paired with version 0.2.0 or earlier | No. Those had no keys, so scan once more |

Neither system lets an app switch on a microphone by itself after a restart, so
a person always has to open the app on the nursery phone.

## Pairing

1. Each phone makes its own Curve25519 key pair. The private half stays in the
   system's protected storage: the Android Keystore or the
   iPhone Keychain.
2. The nursery phone shows a QR code with its addresses, its public key and a
   random code of 80 bits. The code lasts 10 minutes. Without a Wi-Fi it also
   holds the network that the nursery phone made.
3. The parent phone calls, and both run the handshake `Noise_XXpsk3`. The parent
   phone checks the nursery phone's key against the QR code. The nursery phone
   checks that the caller knows the code.
4. The first phone to use the code uses it up. The nursery screen shows its
   name, and only "Start listening" there makes the nursery phone remember it.

Someone who can't scan can type the address and the code. Then the code alone
proves that both phones are the right ones.

## Every connection after that

1. The parent phone tries the last address, asks with multicast DNS, and after
   4 seconds tries every address of the home network, at most once a minute.
   None of these is trusted. They only say where to call.
2. Both run `Noise_XX` and prove their keys. The parent phone hangs up on any
   key but the nursery phone's, before it says who it is. The nursery phone
   turns away any key it doesn't remember.
3. The WebRTC offer and answer travel inside that connection. They carry the
   fingerprints of the certificates that encrypt sound and picture, so nobody
   on the Wi-Fi can put themselves in between.

## Several parents

Any number of parent phones can be paired, and four can listen at once. A fifth
is told so, and does not push anyone out.

Every parent phone has its own connection, its own heartbeats and its own
alarms. Stopping, silencing or losing one says nothing to the others. What
belongs to the room is shared: the camera in use and the light.

The picture goes only to the phones that are looking. Each needs an encoder of
its own on the nursery phone, so from two on each gets a smaller
picture. `docs/video.md` has the sizes and what they cost.

### Letting in another phone

A paired phone vouches for the new one:

1. On a paired phone, **Who can listen** and **Add another phone** ask the
   nursery phone for a code, over a connection that proves both keys. The code
   is made on the nursery phone and holds that phone's key and addresses.
2. The new phone scans it and calls the nursery phone, exactly as above.
3. The paired phone shows who scanned it. **Done** makes the nursery phone
   remember it. Going back, or losing contact before that, cuts it off.

There is one code at a time. A new one ends the one before.

### Who may do what

The nursery phone keeps the list and decides. Every paired phone is equal: it
can see the list, and add, rename and remove phones. The nursery phone can do
the same on its own screen, also during a night.

## Forgetting a phone

**Who can listen** lists the paired phones, on the nursery phone and on every
paired parent phone. Removing one deletes its key on the nursery phone and ends
its sound, picture and every other connection at once. From then on it is turned
away. This is what to do after losing a parent phone.

The removed phone's own alarm rings 45 seconds later, as for any lost contact,
because somebody may be relying on it. Its screen says that it was removed.

Removing the nursery phone on a parent phone also deletes the parent phone's
own key, so what the nursery phone still remembers opens nothing.

## Security review, 2026-12-23

It covers pairing and connecting. Adding and removing phones from a parent phone
came a day later, with tests but without a second review.

Done by the author of the code, the AI model Claude. **It is not an independent audit**, and
one is needed before the app promises security to strangers.

The handshakes follow the Noise Protocol Framework, revision 34, and reproduce
its published test vectors. Curve25519 and ChaCha20-Poly1305 come from
`package:cryptography`, SHA-256 from `package:crypto`. The roughly 290 lines
that put them together are ours, in `lib/pairing/noise.dart`.

Found and fixed in the review:

- The 10 minutes of a code were only counted by its screen, which can sleep.
- A caller with any key could keep a connection open for ever.
- Strangers on the Wi-Fi could fill the night log.
- A damaged record would have put the private key in the night log, which people
  share.
- Announcements on the Wi-Fi could make the parent phone call any address on
  the internet.

Known and accepted:

- **Whoever photographs the code and is faster gets in.** The nursery screen
  then shows a phone, and your own phone is told that the code was not accepted.
  Go back on the nursery phone, and that phone is not remembered.
- **Whoever unlocks a paired phone can listen**, until it is removed. They can
  also let in another phone or remove the others. Every new phone shows up in the
  list, and the alarm of a removed one rings.
- **Someone on the Wi-Fi can stop the monitor**, by jamming the Wi-Fi or
  flooding the nursery phone. They hear nothing, and the parent phone's alarm
  rings.
- **Someone on the Wi-Fi can tell that a nursery phone is there**, and recognise
  it again by its public key.
- The Curve25519 code is written in Dart, which cannot promise that every
  calculation takes the same time. We know of no practical attack over Wi-Fi.
- On a rooted or jailbroken phone, nothing here can protect the key.

## When it doesn't work

The causes a parent can do something about are in `lib/trouble.dart`, and the
words for them in `lib/l10n`, under `trouble` and `setup`. Each says what is
wrong and one thing to do, with a button where the system allows one.

- **No Wi-Fi.** A phone on mobile data alone has no address that the other phone
  could use, so there is no code to show. The code screen and the scan screen
  look every two seconds: the code appears by itself on a Wi-Fi, and is replaced
  when the phone moves to another one, because the code names the old place.
- **Different networks.** The scanning phone compares the first three numbers of
  its own address with those in the code. That is how homes nearly always work,
  but not a proof, so the screen says "seem to be".
- **Same network, no answer.** The code is gone, or the Wi-Fi keeps its guests
  apart, as in hotels. The app can't tell which.
- **No Wi-Fi anywhere.** The nursery phone can make a network of its own, and the
  code then carries its name and password. See [without-wifi.md](without-wifi.md).
- **A phone's hotspot** counts as a Wi-Fi. It is suggested where a phone can't
  make its own network, but had not been tried on real phones when this was
  written.

A phone that can listen through the family's server is never told that it needs
Wi-Fi to listen. Pairing always needs one, or the nursery phone's own network.
