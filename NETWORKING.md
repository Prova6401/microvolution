# Rete

Un solo percorso di codice per tutte le modalità: `SimWorld` → `GameServer` → `Transport` → `GameClient`.

| Modalità | Server | Trasporto | Dati salvati da |
|---|---|---|---|
| Offline, Sandbox | nello stesso gioco | `TransportLocal` | `AccountBridgeLocal` |
| **Gioca** (partita aperta) | nel gioco di chi ospita; da soli se manca la rete | come "Tra amici" | come "Tra amici" |
| **Tra amici** | nel gioco di chi ospita | `TransportMux` (locale + ENet + punto di appoggio) | ogni giocatore sul proprio dispositivo (`AccountBridgeFriends`) |
| Online (rimandata) | server dedicato | ENet e WebSocket | backend (`AccountBridgeHttp`) |

Il server decide sempre movimento, morsi, crescita e ricompense; il client invia solo comandi.

## Gioca: partita aperta
1. `NetworkManager.start_play` chiede alla rubrica (`mv_play`) una partita aperta della stessa versione con posto libero. Se c'è si entra, altrimenti se ne apre una con un codice casuale. Le richieste passano una alla volta, così due persone che premono insieme finiscono nella stessa partita.
2. Se chi ospita non è raggiungibile si prova la partita successiva; dopo due tentativi falliti se ne apre una nuova. Una partita che nessuno riesce a raggiungere smette di essere proposta.
3. Il collegamento è lo stesso delle partite tra amici, compreso il passaggio dell'host. Si gioca ognuno per sé, al massimo in 8, insieme ai bot.
4. Senza rete, senza rubrica o con "Partita aperta" spenta si gioca da soli, con gli stessi bot. Se la rete non risponde la ricerca dura al massimo circa 6 secondi.

Chi ospita è uno sconosciuto: il gioco controlla il mondo ricevuto (`GameClient._world_ok`) e limita le ricompense (`AccountBridgeFriends.clean_reward`, `relay_*` in `data/balance.json`). Chi entra può vedere l'indirizzo Internet di chi ospita: le Impostazioni lo dicono.

## Partite tra amici

1. Tutti inseriscono lo stesso codice (4–12 lettere o numeri). `FriendsRoom` chiede alla rubrica su Supabase chi ospita: il primo che arriva diventa host, gli altri ricevono il suo indirizzo.
2. `NatProbe` scopre con STUN l'indirizzo Internet della porta di gioco. ENet riusa la stessa porta locale.
3. L'host invia piccoli pacchetti a chi sta entrando (ogni 1,5 s) per aprire il passaggio nel proprio router. `PortOpener` prova anche UPnP, disattivabile nelle Impostazioni e mai su iPhone, dove iOS non lascia cercare il router.
4. Chi entra prova gli indirizzi: rete locale se l'IP pubblico coincide, altrimenti UPnP, IP pubblico e infine rete locale (utile con Radmin VPN, Hamachi, Tailscale).
5. Se una delle due reti cambia porta a ogni destinazione (i dati mobili) e l'altra no, si cerca un passaggio (qui sotto).
6. Se dopo 1,2 s non risponde nessuno e c'è un punto di appoggio, parte in parallelo il punto di appoggio; dopo 4 s (6 se si cerca un passaggio) si usa quello. Per i 10 minuti seguenti si va subito lì.
7. Se l'host esce, la partita passa a un altro (qui sotto).

### Dati mobili (`HostFinder`, `PortFan`)
Una rete cellulare dà al telefono una porta esterna diversa per ogni destinazione: quella scoperta con STUN non serve a nessun altro. Il router di casa invece ne usa sempre una sola.
- Il telefono apre 110 passaggi insieme verso l'indirizzo di casa. L'altro bussa a circa 400 porte del telefono al secondo, alternando quelle vicine alle ultime viste (`seen`) ad altre a caso, finché ne trova una aperta. Al massimo 9 secondi.
- Trovato il passaggio, il gioco usa proprio quella porta: nessun servizio in mezzo. Funziona in entrambi i versi, anche con il telefono che ospita.
- Tra **due** reti di questo tipo non c'è strada diretta, salvo IPv6 o UPnP: serve il punto di appoggio. La rubrica non propone queste partite (`mv_play`), e il gioco non fa aspettare per niente.
- iPhone: prima di cercare, `LocalNet` manda un pacchetto nella rete di casa, così la domanda "Rete locale" compare subito e non a metà ricerca. Se è negata il gioco spiega dove riattivarla.

### Punto di appoggio
Alcune reti mobili, VPN e reti d'ufficio rifiutano ogni collegamento diretto, e il browser non può farne. `TransportRelay` passa allora da un WebSocket sulla porta 443 (cartella `relay/`, su Cloudflare). Chi ospita tiene aperti tutti e due gli ingressi, quindi nella stessa partita qualcuno è collegato direttamente e qualcuno no.
- Il server della partita resta il gioco di chi ospita: il punto di appoggio inoltra i pacchetti senza leggerli e non conserva nulla.
- Ogni invio dice quanti ne sono arrivati dall'altra parte: su una rete lenta si saltano gli stati del mondo invece di accumularli.
- Il servizio gratuito ha un tetto al giorno. Finito quello restano i collegamenti diretti, e il gioco lo dice (`ERR_RELAY_SPENT`).
- L'indirizzo si può scrivere nella tabella `mv.config` (chiave `relay`, solo `wss://`): il gioco lo chiede all'avvio (`mv_net`), quindi si accende senza una versione nuova. In alternativa sta nel campo `relay` di `data/rooms.json`. Vuoto: solo collegamento diretto, e dal browser si gioca da soli.

### Passaggio dell'host (partite aperte e tra amici)
- Durante la partita chi ospita tiene una graduatoria degli eredi: prima chi ha una buona linea e non è un telefono, poi chi è entrato prima. Ognuno sa il proprio posto (`_line_up`, evento `heir`).
- Quando l'host esce, mette il telefono in tasca o sparisce, il primo erede apre la stanza con un codice di successione che solo i presenti conoscono; gli altri entrano da lui, in ordine. Se il primo non riesce, tocca al secondo.
- Il nuovo host ricrea lo stesso mondo (stesso seme) e rimette ciascuno dov'era, con la massa che aveva. La massa dichiarata è accettata solo se sta entro quella che gli altri avevano visto poco prima. Intorno al nuovo host ricompaiono le stesse creature; il resto della popolazione, il cibo e gli eventi ripartono.
- Sullo schermo resta l'ultima immagine con un avviso. Interruzione misurata su un solo PC: 0,5–1,4 s quando l'host esce, circa 6 s quando viene chiuso di colpo.
- Chi ospitava e torna rientra come ospite.

### Telefono, Windows e Mac insieme
- La rubrica fa incontrare solo giochi con lo stesso `net/meets` e lo stesso protocollo (`data/balance.json`). `meets` cambia quando cambiano le regole, non a ogni versione.
- Il mondo è calcolato da ogni dispositivo a partire dal seme. Il server ne manda l'impronta: se un dispositivo ottiene un risultato anche di poco diverso, chiede la geometria esatta e usa quella (`WorldDef.pack`, messaggio `GEOMETRY`).
- Oltre all'indirizzo IPv4 ognuno pubblica quello IPv6, se ce l'ha: sulle reti cellulari spesso è l'unico raggiungibile.

### Chi c'è in partita, amicizia e party
- Una volta al secondo parte la classifica unica di tutti i mondi, con l'elenco delle persone e la loro posizione (`GameServer._board`): da lì vengono i pallini blu della mappa.
- Chi è negli stadi successivi viaggia a parte (`above`), solo per disegnarlo sullo sfondo.
- `ask` chiede amicizia o party a una persona, `answer` risponde. Il server consegna solo risposte a domande davvero fatte, valide 45 secondi, e fa aspettare 20 secondi prima di ripetere la stessa.
- Il party ha un identificativo casuale (`Protocol.team_id`): dopo un cambio di host ognuno riporta il proprio e ci si ritrova insieme. L'amicizia passa dal codice amico e vale solo tra chi ha un account.

### Specie in rete (protocollo 11)
`INFO` porta `s`, l'animale vero a cui la creatura appartiene o somiglia ("" se nessuno). Chi sono i simili lo ricava il client da stirpe e specie; se si può colpirli lo decide solo il server. Se un giocatore colpisce un simile riceve l'evento `kin`.

### Genoma in rete (protocollo 10)
- I caratteri di ogni creatura viaggiano una volta sola, con il suo aspetto (`genes`, un numero per passaggio). Lo stato del momento è un campo di segni (`signs`): avvelenato, agganciato, mimetizzato, in filtrazione…
- Chi gioca riceve i propri effetti del momento con l'evento `bio`, solo quando cambiano: servono a prevedere bene velocità e virata e a mostrare gli indicatori.
- La scelta passa dal server (`choose_trait`): controlla razza, passaggio, mondo raggiunto e che il posto sia libero. Chi entra con scelte arretrate le fa prima di nuotare (`ERR_GENES_MISSING`).
- L'agguato non viene mai segnalato agli altri. La mimetizzazione inganna i concorrenti del computer, non le persone: sullo schermo la creatura è solo più tenue.
- Tra amici il genoma è dichiarato da ciascuno, come parti e livello, e chi ospita ne controlla la validità.

### Limiti e sicurezza
- Tra due reti cellulari senza IPv6 il collegamento diretto non è possibile: si passa dal punto di appoggio.
- Chi conosce il codice può vedere l'indirizzo Internet dell'host. Gli indirizzi spariscono quando la stanza chiude; quelle abbandonate sono eliminate al successivo ingresso di chiunque.
- L'host verifica la creatura con le regole complete, ma parti possedute, livello, cammino verso il mondo successivo e taglia di partenza sono dichiarati da ciascuno. Nelle partite aperte la taglia non può superare quella con cui si lascia quel mondo. Un host modificato potrebbe falsare le ricompense. È una modalità tra persone che si fidano; per l'account in rete valgono i limiti descritti qui sotto.
- La chiave in `data/rooms.json` è quella pubblica: può soltanto chiamare le funzioni di `backend/sql/supabase_*.sql`. Le tabelle sono in uno schema non raggiungibile.
- Dal browser si passa sempre dal punto di appoggio. Una scheda nascosta si ferma: il gioco la tratta come un telefono in tasca e lascia la partita a un altro.

## Account in rete
Il genoma sta nel profilo, un gruppo di quattro posti per essere (`genetics`). Un carattere scelto non può cambiare. Se due dispositivi hanno fatto scelte diverse per lo stesso passaggio, il gioco chiede quale profilo tenere e non le mescola mai. Il servizio rimette i caratteri già salvati se un salvataggio li modifica o li toglie (`mv_acc_save`, da aggiornare sul progetto Supabase, vedi [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)).

`CloudAccount` tiene su Supabase una copia del profilo di questo dispositivo (`backend/sql/supabase_accounts.sql`). Si gioca sempre sul profilo locale, che funziona anche senza rete.

- La password non lascia il dispositivo: parte un'impronta SHA-256, che il database protegge di nuovo con bcrypt. Del codice di recupero e delle sessioni il database conserva solo l'impronta.
- La copia parte 3 secondi dopo una modifica nel menu, ogni 2 minuti in partita, e alla fine della partita. Ogni salvataggio indica la revisione da cui parte: se un altro dispositivo ha salvato nel frattempo, il gioco tiene da solo i progressi più completi oppure chiede quali tenere.
- Il servizio rifiuta profili in cui il registro del DNA non torna con il saldo, il bonus iniziale è ripetuto o DNA ed esperienza crescono più in fretta del possibile. Riduce i trucchi, non li esclude: le partite le calcola il dispositivo di un giocatore.
- Tentativi limitati per nome e per indirizzo.

## Amici
Servono un account e `backend/sql/supabase_friends.sql`. In `CloudFriends`:
- Ogni account ha un codice amico di 8 caratteri, mostrato alla creazione e sempre visibile in Profilo → Account e in Amici. Non è un segreto e non è il codice di recupero della password.
- Con il codice si manda una richiesta; l'amicizia vale quando l'altro accetta. Al massimo 20 tentativi ogni 10 minuti.
- Solo gli amici vedono se si è in linea e in partita. "Raggiungi" entra nella loro partita se c'è posto. La presenza si aggiorna ogni 30–60 secondi e scade da sola dopo 75.

### Variabili per le prove
`MV_ROOMS_URL`, `MV_ROOMS_KEY`, `MV_ROOMS_STUN` (ip:porta, separati da virgola), `MV_NO_UPNP`.
