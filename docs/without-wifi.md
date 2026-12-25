# Without any Wi-Fi around

In a holiday house without a router, or with one that keeps phones apart, the
nursery phone makes a small Wi-Fi of its own. It leads nowhere but to that
phone, and needs no internet, no mobile data and no server.

Only Android can do this. On an iPhone the screens suggest a phone's hotspot.

## What a parent does

1. On the nursery phone, tap **Use without Wi-Fi** where it says that the phone
   isn't on Wi-Fi. The code appears. The first time, Android asks for a
   permission: location up to Android 12, nearby devices from Android 13.
   Papoila never looks up the location.
2. On the parent phone, scan the code. Say yes when Android asks to connect to
   `DIRECT-xx-Papoila`.

Both phones need Wi-Fi switched on, although there is none to join.

On later nights, open the app on both phones and start. The nursery phone makes
the same network again, and the parent phone goes back to it. Phones that were
paired at home don't need the scan either, once they have connected there with
this version on both: tap **Use without Wi-Fi** on each.

Back on a shared Wi-Fi, the phones find each other there, and the next night
starts without the private network.

## How it works

- The nursery phone starts a Wi-Fi Direct group (`OwnNetwork.kt`) and other
  phones join it as if it were a router (`JoinedNetwork.kt`). Unlike Android's
  local hotspot, this lets the app choose the name and password. They are random,
  are kept for as long as the phone is paired, and travel in the QR code
  or over the encrypted connection between paired phones.
- It tries 2.4 GHz first, which gets through more walls, then any band.
- On the parent phone only Papoila uses this network. Everything else keeps
  its mobile data.
- WebRTC ignores networks without internet when there is another one.
  `LocalNetworks.kt` tells it about every local network instead, which should
  also help where a phone's ordinary hotspot is used.

## When it goes away

The nursery phone looks every 5 seconds and makes the network again if the
system has taken it down. The parent phone asks to join again 5 seconds after
losing it. Neither touches the alarm. Only heartbeats from the
nursery phone hold it back, so a network that stays away means a yellow screen
and an alarm after 45 seconds, like any other lost contact.

If Wi-Fi is switched off, a permission is refused or the phone can't make a
network, the screen says which, and offers one next step.

## Security

Being on this network doesn't let anyone listen. Every connection still needs a
paired key, exactly as on a home Wi-Fi. See [pairing.md](pairing.md).

Known and accepted:

- **A removed phone still knows the network's password.** It can join, but is
  turned away and hears nothing. Removing every phone makes a new password.
- **Anyone nearby can see the name** `DIRECT-xx-Papoila`, and so that somebody
  is using a baby monitor.
- **Whoever photographs the code** learns the password as well as the code.

## What was tried

On an emulated Android 10, with mobile data on and no Wi-Fi to join:

- One tap and the permission made the network and showed the code.
- With the screen off, the network was back within 10 seconds of the system's
  Wi-Fi being switched off and on.
- After the app was closed by force, starting again made the same network
  without a question.
- As the parent phone, with a simulated router in place of the nursery phone: it
  scanned, asked once, joined and paired. The rest of the phone stayed on mobile
  data. After the network went and came back, the app asked to join again by
  itself, but Android 10 put its question up again, and it joined after a yes.

Sound and picture over this network have not been tried anywhere yet.

Not tried on real phones yet: how far it reaches, whether it lasts a full
night, heat and battery, phones that restrict Wi-Fi Direct, and whether Android
asks again on later nights. In its source code, Android 16 remembers the answer for
this network's name. Android 10 remembers it only for the exact access point.
