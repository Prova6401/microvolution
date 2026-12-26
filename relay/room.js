// Una stanza del punto di appoggio: passa i pacchetti tra chi ospita e i suoi ospiti, senza leggerli né conservarli.
// Non dipende da Cloudflare: worker.js la usa dentro un Durable Object, local.mjs in un normale server Node per le prove.
//
// Messaggi di testo (JSON), rari:
//   verso chi ospita  {t:"hi", ids:[...]}  {t:"join", id}  {t:"left", id}      da chi ospita  {t:"kick", id}
//   verso l'ospite    {t:"ok"}
// Messaggi binari (numeri little endian):
//   ospite -> chi ospita   il contenuto arriva preceduto dal numero dell'ospite (u16)
//   chi ospita -> ospiti   sequenza di [numero u16][lunghezza u32][contenuto]
export const LIMITS = { guests: 16, bytes: 512 * 1024, perSecond: 90, burst: 240, report: 1000 };
export const CLOSED = { replaced: 4001, kicked: 4003, noHost: 4404, full: 4409, tooMuch: 4429, spent: 4503 };

/** La stanza si ricava dalla chiave segreta di chi ospita: chi conosce solo la stanza può entrare ma non prenderne il posto. */
export async function roomOf(key) {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key)));
  return [...h.slice(0, 16)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export class Room {
  /** list: collegamenti già aperti [{ws, role, id}], quando la stanza si risveglia. spend(n): n messaggi ricevuti; false se il tetto del giorno è finito. */
  constructor({ list = [], spend = async () => true, now = () => Date.now() } = {}) {
    this.host = null; this.guests = new Map(); this.meters = new Map(); this.next = 1; this.count = 0;
    this.spend = spend; this.now = now;
    for (const p of list) {
      if (p.role === "h") { this.host = p.ws; this.next = Math.max(this.next, p.next || 1); } else { this.guests.set(p.id, p.ws); this.next = Math.max(this.next, p.id + 1); }
    }
  }

  /** Restituisce i dati da tenere insieme al collegamento, oppure null se è stato rifiutato (e chiuso). */
  join(role, ws) {
    if (role === "h") {
      if (this.host) this.shut(this.host, CLOSED.replaced);
      this.host = ws;
      this.tell(ws, { t: "hi", ids: [...this.guests.keys()] });
      return { role, id: 0, next: this.next };
    }
    if (!this.host) { this.shut(ws, CLOSED.noHost); return null; }
    if (this.guests.size >= LIMITS.guests) { this.shut(ws, CLOSED.full); return null; }
    const id = this.next; this.next = id >= 65000 ? 1 : id + 1;
    this.guests.set(id, ws);
    this.tell(ws, { t: "ok" }); this.tell(this.host, { t: "join", id });
    return { role, id };
  }

  /** who: ciò che join ha restituito per questo collegamento. data: stringa o ArrayBuffer. */
  message(who, ws, data) {
    if (!this.allowed(ws)) { this.shut(ws, CLOSED.tooMuch); return; }
    if (++this.count >= LIMITS.report) { const n = this.count; this.count = 0; this.spend(n).then((ok) => { if (!ok) this.end(CLOSED.spent); }, () => {}); }
    if (typeof data === "string") {
      if (who.role !== "h" || ws !== this.host || data.length > 200) return;
      let m; try { m = JSON.parse(data); } catch { return; }
      if (m && m.t === "kick" && this.guests.has(m.id)) this.shut(this.guests.get(m.id), CLOSED.kicked);
      return;
    }
    const size = data.byteLength;
    if (size > LIMITS.bytes) { this.shut(ws, CLOSED.tooMuch); return; }
    if (who.role !== "h") {
      if (!this.host || this.guests.get(who.id) !== ws) return;
      const out = new Uint8Array(size + 2); out[0] = who.id & 255; out[1] = who.id >> 8; out.set(new Uint8Array(data), 2);
      this.pass(this.host, out);
      return;
    }
    if (ws !== this.host) return;
    const v = new DataView(data);
    for (let at = 0; at + 6 <= size;) {
      const id = v.getUint16(at, true), len = v.getUint32(at + 2, true); at += 6;
      if (at + len > size) return;
      const to = this.guests.get(id);
      if (to) this.pass(to, new Uint8Array(data, at, len));
      at += len;
    }
  }

  /** clean: chi ospitava ha chiuso la partita. Se invece gli è caduta la rete gli ospiti restano: può rientrare. */
  leave(who, ws, clean) {
    this.meters.delete(ws);
    if (who.role === "h") {
      if (this.host !== ws) return;
      this.host = null;
      if (clean) for (const g of this.guests.values()) this.shut(g, CLOSED.noHost);
    } else if (this.guests.get(who.id) === ws) {
      this.guests.delete(who.id);
      if (this.host) this.tell(this.host, { t: "left", id: who.id });
    }
  }

  end(code) { for (const ws of [this.host, ...this.guests.values()]) if (ws) this.shut(ws, code); }

  allowed(ws) {
    const t = this.now(); let m = this.meters.get(ws);
    if (!m) this.meters.set(ws, m = { left: LIMITS.burst, at: t });
    m.left = Math.min(LIMITS.burst, m.left + (t - m.at) * LIMITS.perSecond / 1000); m.at = t;
    return --m.left >= 0;
  }

  tell(ws, msg) { this.pass(ws, JSON.stringify(msg)); }
  pass(ws, data) { try { ws.send(data); } catch { /* si sta chiudendo */ } }
  shut(ws, code) { try { ws.close(code, "mv"); } catch { /* già chiuso */ } }
}

/** Tetto giornaliero: il piano gratuito è condiviso con gli altri progetti dell'account, quindi qui se ne usa solo una parte. */
export class Budget {
  /** cap: messaggi al giorno. joins: ingressi ogni dieci minuti dallo stesso indirizzo. */
  constructor({ cap = 1200000, joins = 60, day = "", used = 0 } = {}) { Object.assign(this, { cap, joins, day, used, seen: new Map(), since: 0 }); }
  spend(n, t = Date.now()) {
    const d = new Date(t).toISOString().slice(0, 10);
    if (d !== this.day) { this.day = d; this.used = 0; }
    this.used += n;
    return this.used <= this.cap;
  }
  /** "" se può entrare. Un ingresso costa quanto venti messaggi. */
  enter(who, t = Date.now()) {
    if (t - this.since > 600000) { this.since = t; this.seen.clear(); }
    const n = (this.seen.get(who) || 0) + 1; this.seen.set(who, n);
    if (n > this.joins) return "tooMuch";
    return this.spend(40, t) ? "" : "spent";
  }
}
