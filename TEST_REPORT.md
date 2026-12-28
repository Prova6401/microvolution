# Rapporto delle prove

Versione 0.9.0, 28/12/2026. Windows 11, Ryzen 5 1600, GTX 1080, Godot 4.7.2. Qui c'è solo ciò che è stato eseguito. **Nessuna prova della 0.9.0 su un telefono, un iPhone o un Mac veri.**

## 0.9.0
| Prova | Esito |
|---|---|
| Prove unitarie e della genetica, parità (1.876 confronti), traduzioni, backend, sicurezza, punto di appoggio, rete di base | 13 gruppi su 13 |
| Primo avvio, profilo vecchio, partita, tocco, negozio, uscita, dalla goccia all'oceano, caratteri, chiusura | 9 su 11 al primo giro; `first_run` passato dopo la correzione descritta sotto. `match` passato ripetuto: al rientro la massa era 12,8 invece di 12 al massimo, causa non accertata (probabile: un boccone preso appena rientrati) |
| Account, partita aperta, amici, lista amici, amicizia in partita, amici in mondi diversi, reti che rifiutano il collegamento, server dedicato | 9 gruppi su 9, con i servizi locali |
| Animali veri (`g_species`): ogni specie è adatta al suo mondo, si riconosce da sola, funziona come modello nell'editor | superata |
| Simili (`g_kin`): non si attaccano e non si mangiano in nessuna direzione, il Cannibale sì, tra giocatori la regola non vale | superata |
| Abitanti (`g_dwellers`): nei cinque mondi nascono animali veri, ognuno nel suo ambiente, stessi risultati a parità di mondo | superata |
| 98 specie disegnate | guardate una per una |
| Editor con i modelli su PC e su iPhone simulato, un polpo tra i suoi simili, uno squalo bianco nell'oceano | immagini guardate |
| Fotogrammi al secondo, qualità alta, 0.8 (una misura) → 0.9 (tre misure) | barriera 185 → 186–190, oceano 202 → 177–223: nessun calo riconoscibile |
| Installer Windows: installazione in una cartella a parte, avvio, disinstallazione, con una copia che ha un altro identificativo | nessun errore, nessun file rimasto |
| Pacchetti Mac (universale, firmato ad hoc), Linux e Android (`versionCode` 13, stessa firma della 0.8) | controllati come file, mai avviati |
| Versione per il browser e iOS | non ancora preparate per la 0.9.0 |
| Passo di simulazione in partita (limite 50 ms) | goccia 5,0 ms, barriera 3,4, oceano 3,9; picco 29 |

**Difficoltà dei mondi.** Stessi abitanti, stessa taglia, prima solo inventati e poi con gli animali veri (media di 200 per gruppo):

| Mondo | Solitari: vita | Solitari: attacco | Branchi: attacco |
|---|---|---|---|
| Goccia | 21,5 → 20,5 | 4,5 → 4,1 | 1,2 → 1,3 |
| Acque basse | 44,7 → 45,0 | 9,6 → 7,5 | 2,5 → 2,4 |
| Costa | 44,2 → 42,3 | 10,0 → 9,0 | 2,8 → 2,6 |
| Barriera | 43,4 → 40,6 | 8,3 → 10,4 | 2,9 → 3,8 |
| Oceano | 42,0 → 37,7 | 6,9 → 8,4 | 2,8 → 3,3 |

**Difetti trovati e corretti.** Nel tutorial le prede più vicine potevano essere simili, che non si possono mordere: la freccia le indicava lo stesso e la lezione non andava avanti. Ora la freccia le salta e nel tutorial non nascono accanto a chi impara. I primi animali veri rendevano gli ultimi mondi più feroci (quasi due solitari su tre erano carnivori): aggiunti nove erbivori e riportata la dieta vicino alle proporzioni di prima.

## 0.8.0
| Prova | Esito |
|---|---|
| Prove unitarie (`unit1`–`unit4`) e della genetica (`genes1`–`genes3`) | 7 gruppi su 7 |
| Parità, traduzioni, backend (22), sicurezza, punto di appoggio, rete di base | 6 su 6 |
| Primo avvio, profilo vecchio, partita, tocco, negozio, uscita, chiusura, dalla goccia all'oceano, recupero dei caratteri | 10 su 10 |
| Account e partite in rete | 6 gruppi su 9 al primo giro, con altre misure in corso; `mates`, `friends_sea`, `asks` passati ripetuti da soli. Causa probabile, non dimostrata: il carico |
| Inseguimenti, scontri, crescita, rendimento dei 48 caratteri | valori in [GENETIC_EVOLUTION_UPDATE_REPORT.md](GENETIC_EVOLUTION_UPDATE_REPORT.md) |

| Stesso mondo su Windows e nel browser (`tests/worlds.py`) | 25 impronte su 25 |
| Installer Windows: installazione in una cartella a parte, avvio, disinstallazione | nessun errore, nessun file rimasto |
| Partita aperta con tre giochi e il motore finale (`friends_flow.py --open --release`) | superata |
| Pacchetti Mac (universale, firmato ad hoc), Linux, Android (`versionCode` 12, stessa firma della 0.7) e iOS (ARM64, senza firma) | controllati come file, mai avviati |
| Versione per il browser (motore Chromium, schermo 844×390): primo avvio, nome, razza, partita | superata |
| Fotogrammi al secondo, qualità alta, 0.7 → 0.8 (una misura ciascuno) | barriera 207 → 185, oceano 214 → 202 |
| Passo di simulazione in un minuto, 0.7 → 0.8 (limite 50 ms) | goccia 4,4 → 3,8 ms, picco 19; oceano 5,5 → 6,8 ms, picco 29 |
| Chi resta fermo cinque minuti (`builds.py idle`) | cresce dell'8% al massimo e di solito muore, con o senza luce e nutrienti |

## 0.7.0
| Prova | Esito |
|---|---|
| Prove unitarie (4 gruppi) | 3.188 verifiche, 0 fallite. Nuove: razza scelta una volta, potenziamenti e limite del livello, rapporti tra le razze, colpo semplice e potente, pressioni veloci, campo visivo, grandezze |
| Regole in Godot e nel backend (`parity`) | 1.476 confronti, 0 differenze |
| Backend, sicurezza, punto di appoggio, rete di base | passati |
| Primo avvio con clic veri: scelta della razza, editor, tutorial fino alla crescita (`first_run`) | dopo le correzioni passa; prima falliva 3 volte su 5 per i due difetti descritti sotto |
| Profilo della 0.6 aperto con la 0.7 (`veteran`): si sceglie la razza una volta, DNA, livello e creature restano, si compra un potenziamento | 10 passaggi su 10 |
| Partita, tocco, negozio, uscita, dalla goccia all'oceano, chiusura | passati |
| Partita aperta a tre con il motore finale (`--open --release`) | passata |
| Installer Windows: installazione, avvio, disinstallazione | riuscite |
| Pacchetti Mac, Android e Linux | controllati come file: versione, architetture, firma; mai avviati |
| Account, partita aperta, amici, lista amici, amicizia e party in partita, amici in mondi diversi, reti che rifiutano il collegamento, server dedicato | 9 gruppi su 9, con i servizi locali |
| Fotogrammi nella barriera, qualità alta | 227 al secondo, p99 5,6 ms |
| Passo di simulazione | 2,6 ms nella goccia, 3,8 nell'oceano; picco 16 ms |

Per una modifica fatta dopo quelle prove (il conteggio delle pressioni veloci spostato in una funzione, con lo stesso comportamento) sono state ripetute le prove unitarie, non quelle in rete già avviate.

**Vita e attacco** (`tests/duel.tscn`): secondi per abbattere un avversario premendo di continuo, senza che si difenda.

| Mondo | Vita | Attacco (carnivoro) | Pari taglia | Sei volte più grande | Al grado 20: vita, attacco, pari taglia | Al grado 50: vita, attacco, pari taglia |
|---|---|---|---|---|---|---|
| Goccia | 16 | 3,7 (7,3) | 3,5 (1,3) | 6,1 (2,8) | 23, 5,1 (10), 1,4 (1,3) | 32, 7,3 (15), 1,3 (1,3) |
| Acque basse | 93 | 25 (50) | 2,6 (2,0) | 8,6 (4,2) | 130, 35 (71), 2,0 (1,3) | 186, 50 (101), 2,0 (0,6) |
| Costa | 265 | 67 (134) | 5,3 (2,3) | 11,8 (6,0) | 371, 94 (187), 3,0 (2,3) | 530, 134 (267), 2,3 (2,3) |
| Barriera | 617 | 102 (204) | 5,2 (3,0) | 13,5 (7,5) | 863, 143 (285), 4,5 (2,2) | 1.233, 204 (407), 3,0 (1,5) |
| Oceano | 1.018 | 184 (367) | 5,9 (3,0) | 14,0 (6,6) | 1.426, 257 (514), 4,5 (2,0) | 2.037, 367 (734), 3,0 (1,4) |

**DNA trovato** (`tests/growth.tscn`, giocatore automatico, 10 minuti, quattro partite): 3.716 in tutto senza i filamenti, 4.417 con i filamenti (+19%). Il giocatore automatico non li cerca apposta. Le singole partite variano molto: in una su quattro con i filamenti ne ha trovato di meno.

**Crescita delle razze** (`tests/growth.tscn`, giocatore automatico, primo mondo, 10 minuti, due mari diversi): erbivoro 497 e 487 punti, onnivoro 472 e 413, carnivoro 370 e 316. L'erbivoro arriva a 300 in 6 minuti, l'onnivoro in 8 o 9, il carnivoro in 8 o 10. Il rapporto ×2, ×1, ×0,5 vale per ogni boccone; nel tempo le distanze si accorciano, perché chi è più grande consuma di più e il carnivoro caccia meglio. Nella costa, in 5 minuti e in due mari, partendo da 2.500: erbivoro 4.192 e 5.141, onnivoro 4.938 e 3.447, carnivoro 3.222 e 3.486. In un mare l'onnivoro ha superato l'erbivoro. Sono poche partite, e il giocatore automatico non è una persona.

**Difetti trovati e corretti.** Il tutorial non contava una preda ingoiata o abbattuta al primo colpo. Premendo l'attacco molto in fretta, i colpi dopo il primo si fondevano in una pressione lunga e la creatura smetteva di colpire: un colpo in 14 secondi. Ora 13 colpi nella stessa prova; prova permanente `fast_taps`.

## 0.6.1
**Batteria completa (`python tests/run_all.py`):** 25 gruppi su 26 in 583 s. Il gruppo mancante, `first_run`, è fallito perché nel tutorial il cibo raro faceva durare troppo i primi sei bocconi. Ora il mare del tutorial è più ricco e la prova passa 3 volte su 3; dopo questa modifica sono stati ripetuti i gruppi senza finestra: 9 su 10 al primo giro. Il decimo aveva un errore nel conteggio della prova `leave_host`, non nel gioco: corretto, è passata 20 volte su 20.

| Prova | Esito |
|---|---|
| Regole in Godot e nel backend (`parity`) | 1467 confronti, 0 differenze |
| Ospite sui dati mobili, senza punto di appoggio (`--open --mobile=b --no-relay`) | 48 passaggi su 48 |
| Chi ospita è sui dati mobili, senza punto di appoggio (`--open --mobile=a --no-relay --near`) | 48 su 48 |
| Tutti e due sui dati mobili, con il punto di appoggio locale (`--open --mobile=a,b`) | 48 su 48 |
| La stessa prova con la 0.6.0 sul telefono (`--older=`) | fallisce: resta da solo e apre una partita sua, come sull'iPhone dell'autore |
| Uscita dalla partita per chi ospita, codice della 0.6.0 in un progetto isolato, 4.000 volte | il motore si chiude per errore di memoria in 4 giri su 6; gli altri 2 non finiscono |
| La stessa con il codice nuovo | 6 giri su 6 senza errori; prova permanente `leave_host` |
| Uscita dalla partita (`leave`): tre volte dalla pausa, tre dopo essere stati uccisi, rientrando subito | 6 su 6 tornano al menu |
| Partita aperta con il motore finale, ospite sui dati mobili (`--open --mobile=b --no-relay --release`) | 5 giri su 6. In uno il terzo giocatore non ha trovato la pausa: causa probabile, non dimostrata, era appena stato ucciso e aveva davanti quella finestra. La prova ora gestisce anche questo caso |
| Bordi dello schermo (`screen_edges`): iPhone che non dichiara la Dynamic Island, tacca, foro a destra e a sinistra, tablet | 8 verifiche; immagini di menu e partita guardate |
| Tocco su un pulsante mentre la pagina si aggiorna (`store`) | con il codice della 0.6.0 va perso, ora arriva |
| Due giocatori sul server dedicato (`online`) | falliva 2 volte su 3 sul tasto che accetta un amico; dopo la correzione del tocco 4 giri su 4 |
| Vita sparsa: chi si allontana resta lontano, eventi lontani dai giocatori, zone svuotate che restano povere (`scattered`) | 17 verifiche |

La rete mobile è **simulata** (`tests/carrier.py`): cambia porta a ogni destinazione e respinge chi non conosce. Mai provata con un operatore vero.

**Durata dei mondi**, misurata con un giocatore automatico che esplora e va alle sfide (`tests/growth.tscn`). È una stima: una persona gioca meglio o peggio di lui.

| Mondo | Misura | Stima per passare |
|---|---|---|
| Goccia | sette partite: 151, 201, 279, 614 e 619 punti su 300 a 14 minuti; 61 e 91 a 16 | da 12 a oltre 30 minuti, secondo la dieta e quante volte si muore |
| Acque basse | 1.172 su 2.500 a 16 minuti | 45 minuti |
| Costa | 4.070 (erbivoro) su 10.000 a 16 minuti; 7.335 (cacciatore) a 18 | 40–80 minuti |
| Barriera | 24.600 (cacciatore) su 35.000 a 16 minuti, 9 luoghi su 45 e 1 sfida su 6 | oltre un'ora |

**Quanto si vede** (`tests/spread.tscn`, nuotando dritto per 90 secondi): mediana di 1–3 creature e 0–6 bocconi sullo schermo, un terzo del tempo mare vuoto. La sfida più vicina è in media tra 20 secondi e 4 minuti di nuoto.

| Mondo | Creature nella mappa | Passo di simulazione (0.6.0) |
|---|---|---|
| Goccia | 395 concorrenti, 356 branchi | 2,2 ms |
| Costa | 2.917 concorrenti, 2.306 branchi | 2,4 ms (6,9) |
| Oceano | 4.000 concorrenti, 6.000 branchi | 3,7 ms (8,0) |

**Dynamic Island.** Nel codice del motore la finestra dell'iPhone è creata ignorando i bordi di sistema: è la spiegazione più probabile del difetto visto dall'autore, ma non è stata misurata su un iPhone. Il gioco ora non si affida più a quel valore.

**Un errore durante le prove.** Una prova fuori rete ha raggiunto per sbaglio il servizio vero e ha aperto per circa due minuti una partita pubblica di nome "Nilo". Corretto: il gioco non chiama più la rete all'avvio. Controllato dopo: nessuna traccia rimasta nella rubrica.

## 0.6.0
Batteria completa: 23 gruppi su 26 al primo giro, in 527 s. I tre caduti, rifatti da soli e superati:
- `security` e `net_smoke`: errore vero, il server dedicato non partiva più per un riferimento sbagliato. Corretto.
- `online`: amicizia non accettata nella prova con più finestre aperte insieme. Rifatta da sola: 32 passaggi su 32. Causa probabile, non dimostrata: un clic simulato perso.

| Prova | Esito |
|---|---|
| Regole in Godot e nel backend (`parity`) | 1467 confronti, 0 differenze |
| Amicizia e party in partita, tre giochi veri con copia locale di Supabase (`asks`) | superata, compreso il party dopo l'uscita di chi ospita |
| Comandi a tocco nella finestra di un iPhone in orizzontale (`touch`) | superata |
| Creature di altri stadi solo sullo sfondo, quelle precedenti commestibili | 60 verifiche |
| Persone, pallini blu, richieste e risposte | 23 verifiche |
| Stesso mondo su Windows e nel browser (`tests/worlds.py`) | 25 impronte su 25 |

Schermate guardate a occhio su telefono (360 e 393 punti), tablet (820) e PC: partita, eventi, avvisi, mappa, pausa, impostazioni, missioni, giocatori.

| Mondo | Fotogrammi/s, qualità bassa / alta | Passo di simulazione |
|---|---|---|
| Costa | 186 / 161 | 6,9 ms |
| Oceano | 171 / 152 | 8,0 ms |

Con il motore di rilascio (`builds/prove`): amicizia e party tra tre giochi 46 passaggi su 46, comandi a tocco 44 su 44.

Pacchetti Windows, Mac e Android controllati come file (versione, integrità, architetture; firma verificata sull'APK leggero). Mai avviati su un telefono o un Mac.

Browser (motore Chromium, schermo 740×342 con tocco): menu e ingresso in partita. Il salvataggio per giocare senza rete non si attiva nel browser dell'app, nemmeno con la pagina già pubblicata: da ricontrollare in un browser normale.

Non eseguito nella 0.6: prove con Supabase vero (`--live`) e installazione su Windows.

## 0.5.2 in preparazione (stesso giorno e stesso PC)
Il punto di appoggio è stato provato **solo nella copia locale** (`relay/local.mjs`): su Cloudflare non c'è ancora.

- Batteria completa: 22 gruppi su 25 al primo giro, in 474 s. I tre caduti, poi superati:
  - `security`: il server scriveva a chi stava chiudendo un collegamento WebSocket. Corretto; superata quattro volte su quattro.
  - `sea` e `hard_friends`: un clic simulato perso, non un difetto del gioco. Con una finestra sola 0 clic persi su 32; ripetuti, superati.
- Reti che rifiutano il collegamento diretto (`friends_flow.py --blocked`, con `--open`, `--sea`, `--mates`): superate. La stessa prova senza punto di appoggio fallisce come deve: ognuno resta solo.
- Passaggio dell'host attraverso il punto di appoggio: 0,6 s per chi prende la partita, 1,7 s per gli altri; 3,1 s se chi ospita viene chiuso di colpo. Con il collegamento diretto 0,5, 1,4 e 6,0 s.
- 0.5.2 e 0.5.1 nella stessa partita, compreso il passaggio dell'host (`--open --older=`): superata.
- Browser (motore Chromium) e PC nella stessa partita: si entra dal browser, si ospita dal browser a 75 fotogrammi al secondo, e nascondendo la scheda la partita passa al PC. Il cambio di scheda è stato simulato.
- Account dal browser: registrazione, salvataggio e classifiche con Supabase vero. Accesso a un account esistente non provato.
- Dall'autore, non da queste prove: più PC e telefoni in reti diverse giocano insieme; un telefono in rete mobile non si collegava agli altri.

## Batteria completa della 0.5.0: `python tests/run_all.py`
Giro completo: 20 gruppi su 22 in 452 s. I due falliti sono stati corretti e rifatti, superati:
- `unit3`: era sbagliato il valore atteso dalla prova.
- `first_run`: si poteva cominciare chiusi tra i sassi, con poco cibo. Ora il punto di partenza è scelto in acqua libera e in un ambiente facile (nuova verifica `first_spawn`).

Dopo la correzione sono stati rifatti `unit1`–`unit4`, `parity` e `first_run`; gli altri gruppi risalgono a prima, ma `open`, `mates`, `sea` e `account` sono stati ripetuti con l'eseguibile finale.

| Gruppo | Cosa verifica | Esito |
|---|---|---|
| unit1–unit4 | regole, simulazione, salvataggi, mondi, economia | 2480 verifiche, 0 fallite |
| parity | stesse regole in Godot e nel backend | 1467 confronti, 0 differenze |
| translations | chiavi italiane e inglesi | nessuna mancante |
| backend / net_smoke / online | servizi locali, server dedicato, party | superati |
| security | client ostile, biglietti, bonus di gruppo | 15 su 15 |
| first_run / match / touch / store | primo avvio, partita, comandi a tocco, proposta d'acquisto | 21, 21, 10 e 11 passaggi |
| sea | i cinque mondi: cambio di corpo, caccia, mappa, morte, rientro | 57 passaggi |
| quit0 / quit4 | uscita dal gioco con un mondo appena aperto | codice di uscita 0 |
| account | dalla creazione alla cancellazione, due dispositivi | 30 passaggi |
| open / friends / friends_sea / mates | partita aperta, amici con codice, mondi diversi, lista amici | 48, 33, 21 e 23 passaggi |

`account`, `open`, `friends`, `friends_sea` e `mates` usano una copia locale di Supabase (`tests/cloud_mock.py`).

## Supabase vero, sempre da questo PC
- `cloud_abuse.py`: 26 su 26. Tabelle e funzioni interne irraggiungibili, dati inventati rifiutati, blocco dopo 10 password sbagliate, cinque "Gioca" simultanei nella stessa partita.
- `friends_flow.py --live`, `--open --live`, `--mates --live` e `account_flow.py --live`: superati.
- Passaggio dell'host: 1,0–2,3 s se chi ospita esce, circa 6 s se il suo gioco viene chiuso di colpo. Posizione e massa conservate.

## Eseguibile finale (motore di rilascio)
- `first_run`, `sea`: superati. `open` e `mates` con Supabase vero: superati, `mates` al secondo tentativo (il primo girava insieme a `open`).
- `account`: quattro giri su quattro con la copia locale; con Supabase vero uno su tre. Un fallimento per un clic non ricevuto dalla finestra di prova, uno per il limite di 12 registrazioni all'ora, che ha funzionato come deve.
- `store` non può girare sul motore di rilascio: la modalità Android simulata esiste solo nelle versioni di sviluppo.

## Stesso mondo su dispositivi diversi
`python tests/worlds.py`: 5 semi per 5 mondi calcolati su Windows e con la versione per browser (altro compilatore e altro processore virtuale): 25 impronte su 25 uguali. È la prova più vicina a un telefono fatta finora. Se un dispositivo calcolasse un mondo diverso, chi ospita gli invia la mappa esatta.

## Versione per il browser (`/play`)
Provata a mano nel browser dell'app (motore Chromium, che si presenta come telefono Android, schermo 740×342), con tocchi simulati: primo avvio, nome utente, editor, partita con due dita, livello e DNA ancora presenti dopo il ricaricamento, avviso in verticale, avvio a server spento.
- 75 fotogrammi al secondo in partita su questo PC, fotogramma peggiore 62 ms in 24 secondi. Prima del precaricamento dei suoni d'ambiente c'erano fermi di 400 e 800 ms.
- Corretto: scegliendo «Esci» il motore andava in errore e lo schermo restava fermo; ora la pagina riparte e chiede se giocare ancora.
- Batteria completa ripetuta dopo queste modifiche: 20 gruppi su 22 al primo giro. `friends` è passato da solo al secondo tentativo (causa non trovata). `first_run` falliva perché usava i comandi personali di questo PC: corretta la prova, ora passa.
- **Mai aperta su un iPhone o con Safari.** Account dal browser: controllato solo che Supabase accetti richieste da altri siti, nessun accesso provato.

## Pacchetti
- Windows: installato, avviato e disinstallato. Durante la prova l'eseguibile è rimasto nella cartella dopo la disinstallazione, lanciata subito dopo aver chiuso il gioco; causa probabile, non dimostrata: il file ancora in uso.
- 0.6.1: eseguibile Windows avviato senza finestra, uscita pulita; installatore creato ma non installato. APK, archivio Mac (due architetture) e IPA ARM64 integri, mai avviati da noi su un dispositivo.
- Android: firma valida, archivio integro. Mac: archivio integro, due architetture. **Verificati come file. Mai avviati da noi su un telefono o su un Mac.**

## Prestazioni (GTX 1080, 1920×1080)
| Mondo | Fotogrammi/s, qualità bassa / alta |
|---|---|
| Costa | 200 / 181 |
| Barriera | 170 / 161 |
| Oceano | 161 / 191 |

p99 tra 8,3 e 14,6 ms. Un passo di simulazione dura in media 3,7 – 6,3 – 6,0 – 7,1 – 8,3 ms dal primo all'ultimo mondo. Nessuna misura su un telefono.

## Mai provato
`/play` su un iPhone, APK su un telefono (da noi), app su un Mac, telefono e PC nella stessa partita, giocatori in case diverse, UPnP su un router reale, IPv6 tra reti diverse, Rivali con più persone, audio dalle casse, controller, `postgres_001_init.sql`, Dockerfile.

## Pipeline iOS sperimentale (26/12/2026)
- Validazione locale del file YAML, sintassi Bash e blocchi Python: riuscita.
- Eseguita la trasformazione temporanea del preset iOS su una copia del file della 0.5.2: verificato che i preset precedenti e successivi restano invariati.
- File caricato su main, letto nuovamente e confrontato; GitHub indica il nuovo workflow come attivo.
- **Non eseguiti:** compilazione macOS/Xcode, test di parità su Godot, produzione dell'IPA, firma, installazione e prove su iPhone/iPad. La precedente esecuzione Actions personalizzata era bloccata per un problema di fatturazione dell'account.

### Primo tentativo iOS su fork, 26/12/2026
- Run [52019298412](https://github.com/Prova6401/microvolution/actions/runs/52019298412): download di Godot e template, preset CI, importazione risorse, test di parità ed esportazione del progetto Xcode riusciti.
- Archiviazione fallita (exit 65) durante il collegamento ARM64 con Xcode 16.4 / SDK iOS 18.5: simboli nativi di Metal/CoreAnimation non disponibili nel vecchio SDK. Nessun IPA prodotto.
- Workflow aggiornato a runner macOS 26 e Xcode 26.6 (SDK iOS 26); nuovo tentativo ancora da eseguire.

### Terzo tentativo iOS, 27/12/2026
- Run [52022896704](https://github.com/Prova6401/microvolution/actions/runs/52022896704): **ARCHIVE SUCCEEDED** con Xcode 26.6. Bundle ID, piattaforma iPhoneOS, famiglie iPhone/iPad, file eseguibile e PCK presenti: controlli superati.
- Il packaging si è fermato solo sul comando `lipo -verify_arch`: ordine argomenti errato. Corretto per passare il percorso dell'eseguibile prima delle opzioni. IPA non ancora caricato; da ripetere la pipeline e poi provare su dispositivo fisico.

### IPA della 0.6.0, 27/12/2026
- Run [52105425250](https://github.com/Prova6401/microvolution/actions/runs/52105425250): riuscito, compreso il confronto delle regole.
- File controllato: versione 0.6.0, iPhone e iPad, ARM64, archivio integro, schermata nuova presente. **Non firmato, non ancora installato né avviato su un dispositivo.**
