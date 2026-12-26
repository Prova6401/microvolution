// Punto di appoggio di MICROVOLUTION su Cloudflare (Workers + Durable Objects, piano gratuito). Vedi relay/README.md.
import { DurableObject } from "cloudflare:workers";
import { Budget, CLOSED, Room, roomOf } from "./room.js";

/** Rifiuto leggibile: con un errore HTTP il browser non direbbe il motivo. */
function refuse(code) {
  const { 0: client, 1: server } = new WebSocketPair();
  server.accept(); server.close(code, "mv");
  return new Response(null, { status: 101, webSocket: client });
}

export default {
  async fetch(req, env) {
    const m = new URL(req.url).pathname.match(/^\/([hg])\/([0-9a-f]{32})$/);
    if (!m) return new Response("MICROVOLUTION relay\n", { status: new URL(req.url).pathname === "/" ? 200 : 404 });
    if ((req.headers.get("Upgrade") || "").toLowerCase() !== "websocket") return new Response("WebSocket\n", { status: 426 });
    const no = await env.BUDGET.get(env.BUDGET.idFromName("oggi")).enter(await roomOf(req.headers.get("CF-Connecting-IP") || "-"));
    if (no) return refuse(CLOSED[no]);
    const room = m[1] === "h" ? await roomOf(m[2]) : m[2];
    return env.ROOMS.get(env.ROOMS.idFromName(room)).fetch(new Request("https://stanza/" + m[1], req));
  },
};

export class RelayRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    // La stanza vuota dorme e non consuma: ai "p" risponde Cloudflare da solo.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("p", "o"));
    const list = ctx.getWebSockets().map((ws) => ({ ws, ...ws.deserializeAttachment() })).filter((p) => p.role);
    this.room = new Room({ list, spend: (n) => env.BUDGET.get(env.BUDGET.idFromName("oggi")).spend(n) });
  }
  async fetch(req) {
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    const who = this.room.join(new URL(req.url).pathname.slice(1), server);
    server.serializeAttachment(who || {});
    return new Response(null, { status: 101, webSocket: client });
  }
  webSocketMessage(ws, data) { const who = ws.deserializeAttachment(); if (who && who.role) this.room.message(who, ws, data); }
  webSocketClose(ws, code) { this.gone(ws, code === 1000); try { ws.close(code === 1005 || code === 1006 ? 1000 : code, "mv"); } catch { /* già chiuso */ } }
  webSocketError(ws) { this.gone(ws, false); }
  gone(ws, clean) { const who = ws.deserializeAttachment(); if (who && who.role) this.room.leave(who, ws, clean); }
}

export class RelayBudget extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.blockConcurrencyWhile(async () => { this.b = new Budget({ cap: Number(env.DAILY_MESSAGES) || undefined, ...(await ctx.storage.get("b")) }); });
  }
  keep() { this.ctx.storage.put("b", { day: this.b.day, used: this.b.used }); }
  enter(who) { const r = this.b.enter(who); this.keep(); return r; }
  spend(n) { const r = this.b.spend(n); this.keep(); return r; }
}
