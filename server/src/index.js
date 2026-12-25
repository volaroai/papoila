import { DurableObject } from 'cloudflare:workers';

// Lets a family's phones find each other from outside home, and gives them a
// relay for when they can't connect directly. It passes on bytes that the
// phones encrypted between themselves, and holds no key that could open them.
// docs/outside-home.md in the repository explains the whole design.

const MOST_CALLS = 8;
const MOST_GUESTS = 32;
const MOST_BYTES = 70_000; // one message of the app, 65,535 bytes, and its length
const RELAY_LIFE = 24 * 3600; // seconds that relay access lasts
const RELAY_LEFT = 14 * 3600; // a call gets access that lasts at least this long
const CLOUDFLARE_TURN = 'https://rtc.live.cloudflare.com/v1/turn/keys';

const base64 = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes)));
const base64Url = (bytes) =>
  base64(bytes).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const digest = (text) =>
  crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
const hash = async (text) => base64Url(await digest(text));
const same = async (a, b) =>
  crypto.subtle.timingSafeEqual(await digest(a), await digest(b));
const seconds = () => Math.floor(Date.now() / 1000);
const plainCode = (code) => (code ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === '/') return new Response('Baby monitor server\n');
    const family = pathname.match(/^\/v1\/family\/([\w-]{43})$/)?.[1];
    if (!family) return new Response('Not found\n', { status: 404 });
    if (request.headers.get('Upgrade') !== 'websocket')
      return new Response('WebSocket only\n', { status: 426 });
    const token = (request.headers.get('Authorization') ?? '').replace(/^Bearer /, '');
    const caller = await hash(token);
    // The family's id is the hash of the nursery phone's token, so nobody can
    // take over a family, not even one that is not connected.
    const isNursery = caller === family;
    if (isNursery) {
      // Without this code, anyone could use the relay at the owner's expense.
      const code = plainCode(env.SETUP_CODE);
      if (code.length < 16) return new Response('No SETUP_CODE set\n', { status: 503 });
      if (!(await same(plainCode(request.headers.get('X-Setup-Code')), code)))
        return new Response('Wrong setup code\n', { status: 401 });
    }
    const forward = new Request(request.url, { headers: { Upgrade: 'websocket' } });
    forward.headers.set('X-Caller', caller);
    if (isNursery) forward.headers.set('X-Nursery', '1');
    return env.FAMILY.get(env.FAMILY.idFromName(family)).fetch(forward);
  },
};

/** One family: its nursery phone, and the parent phones that are calling it. */
export class Family extends DurableObject {
  async fetch(request) {
    const caller = request.headers.get('X-Caller');
    return request.headers.has('X-Nursery') ? this.#nursery() : this.#guest(caller);
  }

  get #sql() {
    return this.ctx.storage.sql;
  }

  /** Rows, or none in a family that never had a nursery phone. */
  #rows(query, ...values) {
    try {
      return this.#sql.exec(query, ...values).toArray();
    } catch (error) {
      if (`${error}`.includes('no such table')) return [];
      throw error;
    }
  }

  #open(tag, ...tags) {
    const [client, server] = Object.values(new WebSocketPair());
    // Accepted this way, a family with a quiet line sleeps and costs nothing.
    this.ctx.acceptWebSocket(server, [tag, ...tags]);
    return [server, new Response(null, { status: 101, webSocket: client })];
  }

  get #atNursery() {
    return this.ctx.getWebSockets('nursery').find((it) => it.readyState === 1);
  }

  #nursery() {
    // Only here, so that calls to made-up families store nothing.
    this.#sql.exec(`
      CREATE TABLE IF NOT EXISTS guests (hash TEXT PRIMARY KEY);
      CREATE TABLE IF NOT EXISTS relay (hash TEXT PRIMARY KEY, until INTEGER, servers TEXT);
      CREATE TABLE IF NOT EXISTS used (month TEXT PRIMARY KEY, bytes INTEGER);
    `);
    // The new line knows nothing about calls on the old one.
    for (const old of this.ctx.getWebSockets()) old.close(4000, 'Replaced');
    const [, response] = this.#open('nursery');
    return response;
  }

  async #guest(caller) {
    const invited = () =>
      this.#rows('SELECT 1 FROM guests WHERE hash = ?', caller).length > 0;
    if (!invited()) return new Response('Not invited\n', { status: 403 });
    if (!this.#atNursery) return new Response('Nursery phone not here\n', { status: 503 });
    const relay = await this.#relayFor(caller);
    // Things may have changed while the relay was being asked.
    const nursery = this.#atNursery;
    if (!invited() || !nursery) return new Response('Gone\n', { status: 503 });
    if (this.ctx.getWebSockets('guest').length >= MOST_CALLS)
      return new Response('Too many calls\n', { status: 429 });
    // Never reused: a late "close" for an old call would end the new one.
    const call = crypto.getRandomValues(new Uint32Array(1))[0];
    const [server, response] = this.#open('guest', `call ${call}`);
    server.serializeAttachment({ call, caller });
    server.send(JSON.stringify({ iceServers: relay }));
    nursery.send(JSON.stringify({ open: call, iceServers: relay }));
    return response;
  }

  webSocketMessage(line, message) {
    if (message.byteLength > MOST_BYTES || message.length > MOST_BYTES)
      return line.close(1009, 'Too long');
    const guest = line.deserializeAttachment();
    if (typeof message === 'string') {
      let news;
      try {
        news = JSON.parse(message);
      } catch {
        return line.close(1003, 'Not JSON');
      }
      return guest ? this.#relayed(news.relayed) : this.#told(line, news);
    }
    if (guest) {
      const out = new Uint8Array(message.byteLength + 4);
      new DataView(out.buffer).setUint32(0, guest.call);
      out.set(new Uint8Array(message), 4);
      this.#atNursery?.send(out);
    } else if (message.byteLength >= 4) {
      const call = new DataView(message).getUint32(0);
      this.ctx.getWebSockets(`call ${call}`)[0]?.send(message.slice(4));
    }
  }

  webSocketClose(line) {
    const guest = line.deserializeAttachment();
    if (guest) {
      this.#atNursery?.send(JSON.stringify({ closed: guest.call }));
    } else if (!this.#atNursery) {
      for (const it of this.ctx.getWebSockets('guest')) it.close(4000, 'Nursery phone gone');
    }
  }

  webSocketError(line) {
    this.webSocketClose(line);
  }

  /** The nursery phone alone says who may call. */
  #told(line, { guests, close }) {
    if (Number.isInteger(close))
      for (const it of this.ctx.getWebSockets(`call ${close}`)) it.close(1000);
    if (!Array.isArray(guests)) return;
    const list = guests.filter((it) => /^[\w-]{43}$/.test(it)).slice(0, MOST_GUESTS);
    const before = this.#rows('SELECT hash FROM guests').map((it) => it.hash);
    this.ctx.storage.transactionSync(() => {
      this.#sql.exec('DELETE FROM guests');
      for (const it of list) this.#sql.exec('INSERT OR IGNORE INTO guests VALUES (?)', it);
    });
    for (const it of this.ctx.getWebSockets('guest'))
      if (!list.includes(it.deserializeAttachment().caller)) it.close(4003, 'Removed');
    for (const it of before) if (!list.includes(it)) this.#revoke(it);
    line.send(JSON.stringify({ guests: list.length }));
  }

  /** Relayed bytes that a parent phone counted since it last said so. */
  #relayed(bytes) {
    if (!Number.isInteger(bytes) || bytes <= 0) return;
    const month = new Date().toISOString().slice(0, 7);
    this.#sql.exec(
      'INSERT INTO used VALUES (?1, ?2) ON CONFLICT (month) DO UPDATE SET bytes = bytes + ?2',
      month,
      bytes,
    );
  }

  /** Whether this month's relaying has reached RELAY_GB_A_MONTH. */
  #usedUp() {
    const month = new Date().toISOString().slice(0, 7);
    const used = this.#rows('SELECT bytes FROM used WHERE month = ?', month)[0]?.bytes ?? 0;
    return used >= Number(this.env.RELAY_GB_A_MONTH ?? 500) * 1e9;
  }

  /** What WebRTC calls ICE servers. One access per phone, kept for hours, so a
   *  phone that reconnects all night doesn't collect a pile of them. */
  async #relayFor(caller) {
    const stun = { urls: [this.env.STUN_URL ?? 'stun:stun.cloudflare.com:3478'] };
    if (this.#usedUp()) return [stun];
    const kept = this.#rows('SELECT * FROM relay WHERE hash = ?', caller)[0];
    if (kept && kept.until - seconds() > RELAY_LEFT) return JSON.parse(kept.servers);
    try {
      const servers = await this.#newRelay();
      if (!servers) return [stun];
      this.#sql.exec(
        'INSERT OR REPLACE INTO relay VALUES (?, ?, ?)',
        caller,
        seconds() + RELAY_LIFE,
        JSON.stringify(servers),
      );
      return servers;
    } catch (error) {
      // A direct connection may still work.
      console.error('relay', `${error}`);
      return [stun];
    }
  }

  async #newRelay() {
    const { TURN_KEY_ID, TURN_KEY_TOKEN, TURN_URLS, TURN_SECRET } = this.env;
    if (TURN_KEY_ID && TURN_KEY_TOKEN) {
      const answer = await fetch(
        `${CLOUDFLARE_TURN}/${TURN_KEY_ID}/credentials/generate-ice-servers`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${TURN_KEY_TOKEN}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ ttl: RELAY_LIFE }),
          signal: AbortSignal.timeout(3000),
        },
      );
      if (!answer.ok) throw new Error(`Cloudflare said ${answer.status}`);
      return (await answer.json()).iceServers;
    }
    if (TURN_URLS && TURN_SECRET) {
      // coturn's "use-auth-secret": the name is when it ends, signed.
      const username = `${seconds() + RELAY_LIFE}`;
      const key = await crypto.subtle.importKey(
        'raw',
        new TextEncoder().encode(TURN_SECRET),
        { name: 'HMAC', hash: 'SHA-1' },
        false,
        ['sign'],
      );
      const signed = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(username));
      return [{ urls: TURN_URLS.split(','), username, credential: base64(signed) }];
    }
    return null;
  }

  /** Ends the relay access of a phone that was removed. coturn has no way to,
   *  but the phone has nobody to call through it any more. */
  #revoke(caller) {
    const kept = this.#rows('SELECT servers FROM relay WHERE hash = ?', caller)[0];
    if (!kept) return;
    this.#sql.exec('DELETE FROM relay WHERE hash = ?', caller);
    const { TURN_KEY_ID, TURN_KEY_TOKEN } = this.env;
    const username = JSON.parse(kept.servers).find((it) => it.username)?.username;
    if (!TURN_KEY_ID || !TURN_KEY_TOKEN || !username) return;
    this.ctx.waitUntil(
      fetch(`${CLOUDFLARE_TURN}/${TURN_KEY_ID}/credentials/${username}/revoke`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${TURN_KEY_TOKEN}` },
      }).catch((error) => console.error('revoke', `${error}`)),
    );
  }
}
