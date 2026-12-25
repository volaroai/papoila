# Video

What the picture costs, why it is sent the way it is, and how that was measured.

## When it is sent

- Only to a parent phone that is looking. The others get sound alone.
- Not while the parent's app is closed or its screen is locked. **Look** stays
  open, so the picture is back when the app is. Pulling down the notifications
  doesn't pause it.
- Sound, crying detection and alarms don't depend on the picture.

## How it is sent

| | Size | Limit per phone |
|---|---|---|
| One phone looks | 960×540 | 300 kbit/s |
| Two or more look | 640×360 | 150 kbit/s |

- **15 pictures a second.** With a limit on the data, 10 a second saved a
  little work and no data.
- **VP9 first.** It needs about half the data of VP8 for the same picture. A
  phone that can't show VP9 gets the next one both know.
- **On a bad connection** a phone that looks alone gets fewer pictures a second
  rather than coarser ones.

Netflix also uses AV1. It scored better still, but it took the most encoding
work at 960×540, and Netflix encodes each film once, ahead of time. Here an old
phone does it live. H.264 is out for many of them: WebRTC on Android only
encodes it in hardware, and only on Qualcomm and Samsung chips.

## Measured

Real WebRTC on a Linux computer, 2026-12-24. The scene is drawn: a cot in dim
light with camera grain, and the same cot well lit with little grain. Video data
received, without network overhead. Sound was about 44 kbit/s throughout.

| | Before | After |
|---|---|---|
| One looks, dim | 1,833 kbit/s | 316 kbit/s |
| One looks, lit | 1,782 kbit/s | 320 kbit/s |
| Two look, dim, together | 4,828 kbit/s | 315 kbit/s |
| Two look, lit, together | 3,174 kbit/s | 320 kbit/s |
| App closed with Look open | as above | 0 |

"Before" had no limit and was still climbing when one phone looked.

Encoding work, in milliseconds per second of video on that computer. "Before"
had itself dropped to 960×540 at the time:

| | Before | VP8, 600 kbit/s | VP9, 300 kbit/s | AV1, 300 kbit/s |
|---|---|---|---|---|
| One looks, dim | 88 | 70 | 103 | 117 |
| Each of two, dim | 79 | 47 | 47 | 45 |

For two, the limits were half of those in the heading.

Likeness to the scene without grain (SSIM, 1 is identical), encoded with ffmpeg:

| | Dim | Lit |
|---|---|---|
| VP8, 1280×720, 2,500 kbit/s | 0.908 | 0.978 |
| VP8, 960×540, 600 kbit/s | 0.960 | 0.974 |
| VP8, 960×540, 300 kbit/s | 0.968 | 0.970 |
| VP9, 960×540, 300 kbit/s | 0.962 | 0.978 |
| AV1, 960×540, 300 kbit/s | 0.972 | 0.980 |

In the dark, more data went into the grain and made the picture worse.

## Brightening a dark picture

**Brighten picture**, under **Look**, is off until a parent turns it on. The
nursery phone remembers the choice, and it holds for every parent who looks. It
only runs while somebody looks. No phone camera sees in total darkness, so the
app doesn't call it night vision.

Two things happen on the nursery phone (Android only so far):

1. **The camera gathers more light** (`NurseryCamera.kt`). A phone with Android
   15's Low Light Boost uses that; Google lists the Pixel 10. Any other gets the
   slowest picture rate it offers, down to 5 a second, so that each picture can
   take longer. The app treats a picture as stopped after 2 seconds, so 5 a
   second still counts as live.
2. **The picture is cleaned, then brightened** (`NightEnhancer.kt`). Where
   nothing moves, each picture is averaged with those before it. Where something
   moves, the new picture is used as it is. Then the shadows are lifted, by up to
   16 times, and only as far as the room needs. A lit room stays as it is.

It works at 640×360 for everybody, because finer detail is lost to grain anyway.
One picture goes in and one comes out, so a camera that stops still looks
stopped. If either part fails, the other still works, and the plain picture is
the last resort. Above 30 ms a picture it shrinks to 480 and then 320 wide.
At 42 °C, or when the phone slows itself down from heat, it turns off and the
parent phone says why.

Measured on 2026-12-24 with a drawn cot and simulated grain, encoded with
ffmpeg's VP9 at 300 kbit/s. Likeness is the correlation with the scene without
grain, which ignores plain brightness (1 is identical). "Moving" is the area
around an arm while it lifts.

| | Brightened only | Cleaned and brightened |
|---|---|---|
| Dark, still | 0.967 | 0.979 |
| Dark, moving | 0.967 | 0.979 |
| Very dark, still | 0.896 | 0.977 |
| Very dark, moving | 0.853 | 0.955 |

The arithmetic took about 3 ms a picture on that computer. A real camera has
other grain than the simulated one.

The night log says what really happened: `night_camera` has the exposure and
sensitivity the camera chose, and `night_picture` the time each picture took and
how far the shadows were lifted.

## Not known yet

- How much **Brighten picture** shows in a real dark nursery, on old and
  new phones, and how much warmer it makes them.
- How it looks with a real camera, and during a lot of movement.
- How warm an old nursery phone gets. It most likely encodes in software, and VP9 took
  17% more work than before for one dim picture. If it gets too warm, make VP8
  the first choice again (`_codec` in `lib/link.dart`) and raise the limits.
