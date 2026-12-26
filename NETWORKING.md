# Rete

Un solo percorso di codice per tutte le modalità: `SimWorld` → `GameServer` → `Transport` → `GameClient`.

| Modalità | Server | Trasporto | Dati salvati da |
|---|---|---|---|
| Offline, Sandbox | nello stesso gioco | `TransportLocal` | `AccountBridgeLocal` |
| **Tra amici** | nel gioco di chi ospita | `TransportMux` (locale + ENet) | ogni giocatore sul proprio dispositivo (`AccountBridgeFriends`) |
| Online (rimandata) | server dedicato | ENet e WebSocket | backend (`AccountBridgeHttp`) |

Il server decide sempre movimento, morsi, crescita e ricompense; il client invia solo comandi.

## Partite tra amici

1. Tutti inseriscono lo stesso codice (4–12 lettere o numeri). `FriendsRoom` chiede alla rubrica su Supabase chi ospita: il primo che arriva diventa host, gli altri ricevono il suo indirizzo.
2. `NatProbe` scopre con STUN l'indirizzo Internet della porta di gioco. ENet riusa la stessa porta locale.
3. L'host invia piccoli pacchetti a chi sta entrando (ogni 1,5 s) per aprire il passaggio nel proprio router. `PortOpener` prova anche UPnP, disattivabile nelle Impostazioni.
4. Chi entra prova gli indirizzi: rete locale se l'IP pubblico coincide, altrimenti UPnP, IP pubblico e infine rete locale (utile con Radmin VPN, Hamachi, Tailscale).
5. Se l'host esce, si toglie dalla rubrica e avvisa: gli altri rientrano con lo stesso codice, il primo ospita, con lo stesso seme del mondo, lo stadio (goccia o mare) e la massa di ciascuno. Se sparisce di colpo, la stanza scade dopo 12 secondi. Bot, cibo ed eventi ripartono da zero.

### Limiti e sicurezza
- Con un router "simmetrico" (tipico delle reti cellulari) il collegamento diretto può fallire: il gioco lo dice. Non c'è un server di rilancio.
- Chi conosce il codice può vedere l'indirizzo Internet dell'host. Gli indirizzi spariscono quando la stanza chiude; quelle abbandonate sono eliminate al successivo ingresso di chiunque.
- L'host verifica la creatura con le regole complete, ma parti possedute, livello e massa iniziale (max 400) sono dichiarati da ciascuno, e un host modificato potrebbe falsare le ricompense. È una modalità tra persone che si fidano; i profili locali restano separati dalla futura economia online.
- La chiave in `data/rooms.json` è quella pubblica: può soltanto chiamare le tre funzioni di `backend/sql/supabase_rooms.sql`. Le tabelle sono in uno schema non raggiungibile.
- Dal browser non è disponibile (niente UDP).

### Variabili per le prove
`MV_ROOMS_URL`, `MV_ROOMS_KEY`, `MV_ROOMS_STUN` (ip:porta, separati da virgola), `MV_NO_UPNP`.
