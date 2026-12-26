// Punto di appoggio: consegna, isolamento tra stanze, furto del posto di chi ospita, limiti e tetto giornaliero.
//   node tests/unit/relay.mjs [wss://indirizzo]      senza indirizzo usa la copia locale
import { Budget, LIMITS, roomOf } from "../../relay/room.js";
import { start } from "../../relay/local.mjs";
const live = process.argv[2]; let failed = 0, n = 0;
const ok = (t, c, i = "") => { n++; if (!c) failed++; console.log(c ? "PASS" : "FAIL", t, i); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const key = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
const srv = live ? null : await start(), base = live || "ws://127.0.0.1:" + srv.port;
const open = (path, to = base) => { const w = new WebSocket(to + path); w.binaryType = "arraybuffer"; w.got = []; w.code = 0; w.onmessage = (e) => w.got.push(typeof e.data === "string" ? (e.data === "o" ? "o" : JSON.parse(e.data)) : new Uint8Array(e.data)); w.onclose = (e) => { w.code = e.code; }; w.onerror = () => {}; return w; };
const until = async (f, ms = 5000) => { const end = Date.now() + ms; while (Date.now() < end) { if (f()) return true; await wait(10); } return false; };
const bytes = (w) => w.got.filter((x) => x instanceof Uint8Array), msgs = (w, t) => w.got.filter((x) => x.t === t);
const pack = (...list) => new Uint8Array(Buffer.concat(list.flatMap(([id, b]) => { const h = Buffer.alloc(6); h.writeUInt16LE(id); h.writeUInt32LE(b.length, 2); return [h, Buffer.from(b)]; })));

const k = key(), room = await roomOf(k);
const early = open("/g/" + room); await until(() => early.code); ok("senza chi ospita non si entra", early.code === 4404, early.code);
const h = open("/h/" + k); await until(() => msgs(h, "hi").length); ok("chi ospita apre la stanza", msgs(h, "hi")[0]?.ids.length === 0);
const a = open("/g/" + room), b = open("/g/" + room); await until(() => msgs(h, "join").length === 2 && msgs(a, "ok").length && msgs(b, "ok").length);
const ids = msgs(h, "join").map((x) => x.id); ok("due ospiti con numeri diversi", ids.length === 2 && ids[0] !== ids[1], ids);
a.send(new Uint8Array([7, 8, 9])); await until(() => bytes(h).length === 1); const first = bytes(h)[0]; const ida = first[0] | first[1] << 8, idb = ids.find((x) => x !== ida);
ok("ospite -> chi ospita, con il suo numero", ids.includes(ida) && first.slice(2).join() === "7,8,9");
h.send(pack([ida, [1, 2]], [idb, [3]], [ida, [4, 5, 6]])); await until(() => bytes(a).length === 2 && bytes(b).length === 1);
ok("un messaggio di chi ospita arriva a ciascuno la sua parte", bytes(a).map((x) => x.join()).join("|") === "1,2|4,5,6" && bytes(b)[0]?.join() === "3");
const big = new Uint8Array(200000).map((_, i) => i * 7); h.send(pack([idb, big])); await until(() => bytes(b).length === 2); ok("200 KB intatti", bytes(b)[1]?.length === big.length && bytes(b)[1].every((x, i) => x === big[i]));
h.send("p"); await until(() => h.got.includes("o")); ok("segnale di vita", h.got.includes("o"));
const thief = open("/h/" + room); await until(() => msgs(thief, "hi").length || thief.code); a.send(new Uint8Array([1])); await until(() => bytes(h).length === 2);
ok("chi conosce solo la stanza non prende il posto di chi ospita", bytes(h).length === 2 && !bytes(thief).length && !h.code); thief.close();
a.send(JSON.stringify({ t: "kick", id: idb })); await wait(200); ok("un ospite non può cacciare un altro", !b.code);
h.send(new Uint8Array([1, 0, 255, 255, 255, 255, 1])); await wait(100); ok("messaggio malformato ignorato", !h.code && !a.code);
h.send(JSON.stringify({ t: "kick", id: idb })); await until(() => b.code && msgs(h, "left").length); ok("chi ospita può cacciare", b.code === 4003 && msgs(h, "left")[0]?.id === idb, b.code);
const h2 = open("/h/" + k); await until(() => msgs(h2, "hi").length && h.code); ok("chi ospita rientra e ritrova gli ospiti", msgs(h2, "hi")[0]?.ids.join() === String(ida) && h.code === 4001, h.code);
a.send(new Uint8Array([5])); await until(() => bytes(h2).length); ok("dopo il rientro si continua", bytes(h2)[0]?.slice(2).join() === "5");
for (let i = 0; i < LIMITS.burst + 200; i++) a.send(new Uint8Array([1])); await until(() => a.code); ok("chi manda troppo viene staccato", a.code === 4429, a.code);
const c = open("/g/" + room); await until(() => msgs(c, "ok").length); h2.close(1000); await until(() => c.code); ok("partita chiusa: gli ospiti lo sanno subito", c.code === 4404, c.code);
if (!live) {
  const s2 = await start(0, 1050), kk = key(), to = "ws://127.0.0.1:" + s2.port, hh = open("/h/" + kk, to); await until(() => msgs(hh, "hi").length); const g = open("/g/" + await roomOf(kk), to); await until(() => msgs(g, "ok").length);
  for (let i = 0; i < 13 && !g.code; i++) { for (let j = 0; j < 90; j++) (j & 1 ? g : hh).send(new Uint8Array([0])); await wait(450); } await until(() => g.code && hh.code, 1000); ok("tetto del giorno finito: si chiude con il motivo", g.code === 4503 && hh.code === 4503, [g.code, hh.code]);
  const late = open("/h/" + key(), to); await until(() => late.code); ok("e non si riapre", late.code === 4503, late.code);
  const bu = new Budget({ cap: 100, joins: 2 }), day = Date.UTC(2026, 0, 1, 23, 59); ok("il giorno dopo si riparte", !bu.spend(200, day) && bu.spend(50, day + 120000)); ok("troppi ingressi dallo stesso indirizzo", new Budget({ joins: 1 }).enter("x", 1e12) === "" && (() => { const q = new Budget({ joins: 1 }); q.enter("x", 1e12); return q.enter("x", 1e12) === "tooMuch"; })());
}
console.log(`RELAY: ${n} verifiche, ${failed} fallite`); process.exit(failed ? 1 : 0);
