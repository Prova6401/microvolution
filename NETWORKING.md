# Rete

Un solo percorso di codice per tutte le modalità: `SimWorld` → `GameServer` → `Transport` → `GameClient`.

| Modalità | Server | Trasporto | Dati salvati da |
|---|---|---|---|
| Offline, Sandbox | nello stesso gioco | `TransportLocal` | `AccountBridgeLocal` |
| **Gioca** (partita aperta) | nel gioco di chi ospita; da soli se manca la rete | come "Tra amici" | come "Tra amici" |
| **Tra amici** | nel gioco di chi ospita | `TransportMux` (locale + ENet) | ogni giocatore sul proprio dispositivo (`AccountBridgeFriends`) |
| Online (rimandata) | server dedicato | ENet e WebSocket | backend (`AccountBridgeHttp`) |

Il server decide sempre movimento, morsi, crescita e ricompense; il client invia solo comandi.

## Gioca: partita aperta
1. `NetworkManager.start_play` chiede alla rubrica (`mv_play`) una partita aperta della stessa versione con posto libero. Se c'è si entra, altrimenti se ne apre una con un codice casuale. Le richieste passano una alla volta, così due persone che premono insieme finiscono nella stessa partita.
2. Se chi ospita non è raggiungibile si prova la partita successiva; dopo due tentativi falliti se ne apre una nuova. Una partita che nessuno riesce a raggiungere smette di essere proposta.
3. Il collegamento è lo stesso delle partite tra amici, compreso il passaggio dell'host. Si gioca ognuno per sé, al massimo in 8, con 34 bot.
4. Senza rete, senza rubrica o con "Partita aperta" spenta si gioca da soli, con gli stessi bot. Se la rete non risponde la ricerca dura al massimo circa 6 secondi.

Chi ospita è uno sconosciuto: il gioco controlla il mondo ricevuto (`GameClient._world_ok`) e limita le ricompense (`AccountBridgeFriends.clean_reward`, `relay_*` in `data/balance.json`). Chi entra può vedere l'indirizzo Internet di chi ospita: le Impostazioni lo dicono.

## Partite tra amici

1. Tutti inseriscono lo stesso codice (4–12 lettere o numeri). `FriendsRoom` chiede alla rubrica su Supabase chi ospita: il primo che arriva diventa host, gli altri ricevono il suo indirizzo.
2. `NatProbe` scopre con STUN l'indirizzo Internet della porta di gioco. ENet riusa la stessa porta locale.
3. L'host invia piccoli pacchetti a chi sta entrando (ogni 1,5 s) per aprire il passaggio nel proprio router. `PortOpener` prova anche UPnP, disattivabile nelle Impostazioni.
4. Chi entra prova gli indirizzi: rete locale se l'IP pubblico coincide, altrimenti UPnP, IP pubblico e infine rete locale (utile con Radmin VPN, Hamachi, Tailscale).
5. Se l'host esce, si toglie dalla rubrica e avvisa: gli altri rientrano con lo stesso codice, il primo ospita, con lo stesso seme del mondo, lo stadio (goccia o mare) e la massa di ciascuno. Se sparisce di colpo, la stanza scade dopo 12 secondi. Bot, cibo ed eventi ripartono da zero.

### Limiti e sicurezza
- Con un router "simmetrico" (tipico delle reti cellulari) il collegamento diretto può fallire: il gioco lo dice. Non c'è un server di rilancio.
- Chi conosce il codice può vedere l'indirizzo Internet dell'host. Gli indirizzi spariscono quando la stanza chiude; quelle abbandonate sono eliminate al successivo ingresso di chiunque.
- L'host verifica la creatura con le regole complete, ma parti possedute, livello e massa iniziale (max 400) sono dichiarati da ciascuno, e un host modificato potrebbe falsare le ricompense. È una modalità tra persone che si fidano; per l'account in rete valgono i limiti descritti qui sotto.
- La chiave in `data/rooms.json` è quella pubblica: può soltanto chiamare le funzioni di `backend/sql/supabase_*.sql`. Le tabelle sono in uno schema non raggiungibile.
- Dal browser non è disponibile (niente UDP).

## Account in rete
`CloudAccount` tiene su Supabase una copia del profilo di questo dispositivo (`backend/sql/supabase_accounts.sql`). Si gioca sempre sul profilo locale, che funziona anche senza rete.

- La password non lascia il dispositivo: parte un'impronta SHA-256, che il database protegge di nuovo con bcrypt. Del codice di recupero e delle sessioni il database conserva solo l'impronta.
- La copia parte 3 secondi dopo una modifica nel menu, ogni 2 minuti in partita, e alla fine della partita. Ogni salvataggio indica la revisione da cui parte: se un altro dispositivo ha salvato nel frattempo, il gioco tiene da solo i progressi più completi oppure chiede quali tenere.
- Il servizio rifiuta profili in cui il registro del DNA non torna con il saldo, il bonus iniziale è ripetuto o DNA ed esperienza crescono più in fretta del possibile. Riduce i trucchi, non li esclude: le partite le calcola il dispositivo di un giocatore.
- Tentativi limitati per nome e per indirizzo.

### Variabili per le prove
`MV_ROOMS_URL`, `MV_ROOMS_KEY`, `MV_ROOMS_STUN` (ip:porta, separati da virgola), `MV_NO_UPNP`.
