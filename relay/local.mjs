// Punto di appoggio locale per le prove: stesse regole (room.js) su un piccolo server WebSocket, senza dipendenze.
//   node relay/local.mjs [porta] [tetto messaggi]      stampa "RELAY <porta>"
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { Budget, CLOSED, Room, roomOf } from "./room.js";

class Socket {      // l'essenziale di RFC 6455, lato server
  constructor(raw, head) { this.raw = raw; this.buf = head; this.parts = []; this.kind = 0; this.open = true; this.code = 1006; raw.setNoDelay(true); raw.on("data", (d) => { this.buf = Buffer.concat([this.buf, d]); this.read(); }); raw.on("error", () => {}); raw.on("close", () => this.done()); }
  frame(op, body) { const n = body.length, h = n < 126 ? Buffer.from([128 | op, n]) : n < 65536 ? Buffer.from([128 | op, 126, n >> 8, n & 255]) : Buffer.alloc(10); if (h.length === 10) { h[0] = 128 | op; h[1] = 127; h.writeBigUInt64BE(BigInt(n), 2); } this.raw.write(Buffer.concat([h, body])); }
  send(d) { if (this.open) typeof d === "string" ? this.frame(1, Buffer.from(d)) : this.frame(2, Buffer.from(d.buffer, d.byteOffset, d.byteLength)); }
  close(code) { if (!this.open) return; const b = Buffer.alloc(2); b.writeUInt16BE(code); this.frame(8, b); this.raw.end(); this.done(); }
  done() { if (this.open) { this.open = false; this.onclose?.(this.code); } }
  read() {
    for (;;) {
      const b = this.buf; if (b.length < 2) return;
      let n = b[1] & 127, at = 2;
      if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); at = 4; } else if (n === 127) { if (b.length < 10) return; n = Number(b.readBigUInt64BE(2)); at = 10; }
      if (b.length < at + 4 + n) return;
      const key = b.subarray(at, at + 4), body = Buffer.from(b.subarray(at + 4, at + 4 + n)); for (let i = 0; i < n; i++) body[i] ^= key[i & 3];
      const op = b[0] & 15, fin = b[0] & 128; this.buf = b.subarray(at + 4 + n);
      if (op === 8) { this.code = n >= 2 ? body.readUInt16BE(0) : 1005; if (this.open) this.frame(8, body.subarray(0, 2)); this.raw.end(); this.done(); return; }
      if (op === 9) { this.frame(10, body); continue; }
      if (op === 10) continue;
      if (op) this.kind = op; this.parts.push(body);
      if (!fin) continue;
      const all = Buffer.concat(this.parts); this.parts = [];
      if (this.kind === 1 && all.toString() === "p") this.send("o"); else this.onmessage?.(this.kind === 1 ? all.toString() : all.buffer.slice(all.byteOffset, all.byteOffset + all.length));
    }
  }
}

export function start(port = 0, cap = undefined) {
  const rooms = new Map(), budget = new Budget({ cap, joins: 100000 }), srv = createServer((_, res) => res.end("MICROVOLUTION relay\n"));
  srv.on("upgrade", async (req, raw, head) => {
    const m = req.url.match(/^\/([hg])\/([0-9a-f]{32})$/); if (!m) return raw.destroy();
    raw.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64") + "\r\n\r\n");
    const ws = new Socket(raw, head), no = budget.enter("locale"); if (no) return ws.close(CLOSED[no]);
    const id = m[1] === "h" ? await roomOf(m[2]) : m[2];
    if (!rooms.has(id)) rooms.set(id, new Room({ spend: async (n) => budget.spend(n) }));
    const room = rooms.get(id), who = room.join(m[1], ws); if (!who) return;
    ws.onmessage = (d) => room.message(who, ws, d); ws.onclose = (c) => room.leave(who, ws, c === 1000);
    ws.read();
  });
  return new Promise((ok) => srv.listen(port, "127.0.0.1", () => ok({ port: srv.address().port, budget, rooms, stop: () => { srv.close(); srv.closeAllConnections?.(); } })));
}

if (process.argv[1]?.endsWith("local.mjs")) { const s = await start(Number(process.argv[2]) || 0, Number(process.argv[3]) || undefined); console.log("RELAY " + s.port); }
