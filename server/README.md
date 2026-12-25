# The server for listening from outside home

A family runs this itself, on its own Cloudflare account or its own machine. It
lets the phones find each other when the parent is away, and never hears or sees
the nursery. `docs/outside-home.md` explains how and why.

Monitoring at home never needs it.

## On Cloudflare

Needs a Cloudflare account and Node 22. One family fits in the free allowances.

1. Get the tools and sign in:

   ```sh
   cd server
   npm ci
   npx wrangler login
   ```

2. Deploy. This prints the address, such as
   `https://baby-monitor.your-name.workers.dev`:

   ```sh
   npm run deploy
   ```

3. Make a setup code, and store it. Until this is done the server takes nobody:

   ```sh
   npm run code
   npx wrangler secret put SETUP_CODE
   ```

4. In the Cloudflare dashboard, find the TURN service under **Realtime** and
   create a key. Store its ID and its token:

   ```sh
   npx wrangler secret put TURN_KEY_ID
   npx wrangler secret put TURN_KEY_TOKEN
   ```

   Without a key, phones can still connect directly, which some mobile networks
   don't allow.

5. Your setup link is the address, then `/#`, then the code:
   `https://baby-monitor.your-name.workers.dev/#ABCD-EFGH-JKLM-NPQR`.

   Start listening on the nursery phone. On any paired phone open **Who can
   listen**, tap **From outside home** and paste the link.

Keep the link to yourself. Whoever has it can use your server for their own
nursery phone, at your cost. It doesn't let them listen to yours. For a new code,
repeat step 3 and paste the new link.

`RELAY_GB_A_MONTH` in `wrangler.json` is where the relay stops for a family, 500
unless changed. Cloudflare charges after 1,000 GB a month. The parent phones do
the counting, so also set a billing alert in the dashboard.

## On your own machine

The same code runs on `workerd`, Cloudflare's open-source runtime, with coturn as
the relay. The machine must be reachable from the internet, and the app only
takes an `https` address, so put a proxy with a certificate in front.

1. Write `.dev.vars` in this folder:

   ```
   SETUP_CODE=the code from "npm run code"
   TURN_URLS=turn:relay.example.org:3478?transport=udp,turns:relay.example.org:5349?transport=tcp
   TURN_SECRET=the static-auth-secret of your coturn
   ```

2. Run it with a folder for its data:

   ```sh
   npm ci
   npx workerd serve . -s http=127.0.0.1:8787 --env-file .dev.vars --data-dir /var/lib/baby-monitor
   ```

3. In coturn, set `use-auth-secret` and `static-auth-secret`, and deny relaying
   to your own network with `denied-peer-ip`.

`workerd` waits for open lines when it is asked to stop, so give its service a
short stop timeout.

## Testing

`npm ci` here, and then `flutter test test/outside` in the repository runs the
app's own code against this server on your machine.

`integration_test/outside_test.dart` sends real sound through it. It needs a
running server, a microphone and:

```sh
flutter test integration_test/outside_test.dart \
  --dart-define=SERVER_LINK=http://127.0.0.1:8787/#YOURCODE
```

Add `--dart-define=RELAY_ONLY=true` to allow nothing but the relay.
