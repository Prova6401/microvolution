# MICROEVOLUZIONE — Rapporto completo di game design e tecnica

Nome del gioco nel codice e nell'interfaccia: **MICROVOLUTION** (Crono Games Studio). Versione analizzata: **0.7.0**, commit `e40f7bf` del ramo `main`, 28 dicembre 2026.

Questo documento descrive lo stato reale del progetto, letto dal codice e dai file di dati. È scritto per chi non può aprire il repository: formule, valori e nomi dei file sono riportati per intero.

---

## 0. Come leggere questo rapporto

### 0.1 Metodo

1. Lettura diretta di tutti gli script di gioco (circa 26.000 righe GDScript e JavaScript), dei 14 file JSON di `data/`, dei testi in `locale/strings.csv`, del backend, delle prove e dei documenti.
2. Calcolo dei valori numerici **con le classi vere del gioco** (`StatsCalculator`, `CreatureStats`, `SimWorld`, `WorldDef`, `CreatureGenerator`), avviate senza finestra e con una cartella dati separata: nessun salvataggio, file di configurazione o sorgente è stato toccato.
3. Le tabelle dei dati sono generate leggendo i JSON, non copiate a mano.

Dove un numero viene da questi calcoli è scritto "**calcolato**". Dove viene da prove automatiche precedenti è citato `TEST_REPORT.md`.

### 0.2 Stati usati

| Stato | Significato |
|---|---|
| **IMPLEMENTATA** | Presente e funzionante secondo il codice; per la simulazione anche esercitata da prove automatiche o dai calcoli di questo audit |
| **PARZIALE** | Esiste ma copre solo una parte di ciò che il nome fa pensare |
| **PIANIFICATA** | Citata in documenti o testi, non nel codice |
| **ASSENTE** | Non c'è nel codice né nei documenti |
| **NON VERIFICATA** | Il codice c'è, ma il funzionamento in condizioni reali non è mai stato accertato |

### 0.3 Termini e simboli

| Termine | Significato |
|---|---|
| massa simulata `m` | Numero usato da tutte le formule (`SimCreature.mass`) |
| massa mostrata `M` | I "punti" che vede il giocatore: `M = m × scale` del mondo |
| stadio / mondo / era | Indice 0–4: Goccia, Acque basse, Costa, Barriera, Oceano (`data/stages.json`) |
| bioma / regione | Zona interna a un mondo (`data/biomes.json`), 19 in tutto |
| razza / dieta / percorso | Erbivoro `herb`, onnivoro `omni`, carnivoro `carn` |
| specializzazione | `spec` del blueprint: filtratore, detritivoro, parassita, simbiotico, fotosintetico, termotrofo |
| blueprint | Il "genoma": dizionario JSON che descrive corpo, parti, colori, razza e specializzazione |
| potenziamento | Grado permanente comprato con il DNA (attacco, vita, corazza, velocità, vista, bocca, energia) |
| bolla / boost | Effetto a tempo raccolto nel mondo (calamita, punti doppi, turbo, scudo, banchetto, onda) |
| bot | Concorrente controllato dal computer, con nome e posto in classifica |
| fauna | Animale di un branco, senza nome in classifica |
| u | Unità di mondo (alla scala di partenza 1 u ≈ 1 pixel) |

### 0.4 Dieci fatti da conoscere prima di progettare l'aggiornamento

1. **Il mondo è bidimensionale visto dall'alto.** Non esistono profondità, fondale come livello, temperatura, pressione o ossigeno. "Abisso" è una regione del piano, non un punto più basso.
2. **Le specializzazioni biologiche esistono già, ma sono solo sei moltiplicatori** (sezione 4.10). Se ne attiva una per volta, si cambia liberamente dopo l'acquisto e non dipende dalla razza.
3. **Le razze differiscono solo in quattro cose:** cosa mangiano, crescita (2 / 1 / 0,5), attacco (1 / 1 / 2) e, di poco, consumo dell'erbivoro (0,9). Vita, velocità, corazza e rigenerazione sono identiche.
4. **L'energia non uccide nei primi quattro mondi.** Una riserva metabolica la riporta da sola al 35–41%. Nell'Oceano, oltre circa 1.150–2.900 di massa simulata, restare senza cibo è invece mortale in pochi minuti.
5. **Crescere rende più veloci**, non più lenti, dal secondo mondo in poi.
6. **Il "divorare in un colpo" ha già limiti precisi:** rapporto di massa minimo per mondo (da 5 a 2,6), solo tra giocatori verso i giocatori, bloccato da corazza e scudo, vietato agli erbivori.
7. **Statistiche mai salvate:** si ricalcolano sempre dal blueprint. Un nuovo carattere genetico va aggiunto a chi sanifica il blueprint, altrimenti viene scartato in silenzio.
8. **Client e server usano la stessa classe di statistiche.** Se un nuovo effetto cambia velocità o energia, entrambi devono conoscerlo, altrimenti la predizione del movimento sbaglia.
9. **Nella rete i byte dei segnali di stato sono pieni:** 8 bit su 8 per gli effetti e 8 su 8 per bolle e segni. Nuovi stati visibili richiedono un cambio di protocollo.
10. **I numeri stanno in `data/*.json`** e il backend applica le stesse regole; `tests/unit/parity.mjs` confronta le due versioni.

---

## 1. Identità e struttura del gioco

### 1.1 Scheda

| Voce | Valore | Fonte |
|---|---|---|
| Versione | 0.7.0 (protocollo di rete 9) | `project.godot`, `data/balance.json` → `net/protocol`, `scripts/networking/protocol.gd` |
| Motto | "Create. Survive. Evolve. Together." | `project.godot` |
| Motore | Godot 4.7.2, GDScript tipizzato, renderer Compatibility (OpenGL) | `project.godot` |
| Scena iniziale | `scenes/boot/boot.tscn` (unico file di scena del gioco: tutto il resto dell'interfaccia nasce da codice) | `scenes/` |
| Risoluzione di riferimento | 1600×900, `canvas_items` / `expand`, orizzontale sui telefoni | `project.godot` |
| Lingue | Italiano e inglese, 1.493 chiavi | `locale/strings.csv` |
| Simulazione | 20 passi al secondo, autorevole | `net/tick_rate` |
| Backend | Node.js + SQLite (server dedicato, solo in locale); Supabase per account, amici, classifica e rubrica delle partite | `backend/`, `scripts/networking/cloud*.gd` |

### 1.2 Piattaforme

| Piattaforma | Stato |
|---|---|
| Windows (installer) | **IMPLEMENTATA**: installazione, avvio e disinstallazione provati |
| Browser (`/play`) | **IMPLEMENTATA** nel motore Chromium; **NON VERIFICATA** su Safari e iPhone per la 0.7 |
| Android (APK, anche versione leggera) | File costruiti e controllati; la 0.7 è **NON VERIFICATA** su un telefono |
| iPhone / iPad (IPA non firmata) | Costruita da un flusso automatico; la 0.7 è **NON VERIFICATA** su un dispositivo |
| macOS | App costruita, mai avviata: **NON VERIFICATA** |
| Linux | Pacchetto costruito, mai avviato: **NON VERIFICATA** |

### 1.3 Concept e obiettivo

Il giocatore crea un organismo microscopico, lo guida in un ecosistema acquatico, mangia, cresce, combatte o fugge e lo fa evolvere attraverso cinque mondi, da un protobatterio di 0,1 µm fino a una creatura di 30 metri.

Obiettivi: superare i passaggi tra i mondi, salire nella classifica della partita e in quella generale, completare 60 missioni e 17 obiettivi, migliorare corpo e potenziamenti. **Non esiste una condizione di vittoria finale**: l'ultimo mondo è senza tetto.

### 1.4 Gameplay loop

```
creare l'essere (razza, nome, corpo)
   ↓
nuotare → mangiare → crescere ──────────────┐
   ↓            ↓                           │
esplorare    combattere / fuggire           │ morte: si rinasce
regioni,     prede, rivali, eventi          │ nello stesso mondo con
luoghi            ↓                         │ una parte della taglia
   ↓          DNA + esperienza              │
   └──→ Camera Evolutiva: potenziare ←──────┘
        o cambiare il corpo
              ↓
   taglia + regioni + luoghi + sfide
              ↓
   metamorfosi obbligatoria → mondo successivo
```

### 1.5 Vittoria, sconfitta, morte

| Situazione | Che cosa succede | Codice |
|---|---|---|
| Vittoria | Assente come fine partita. Si "vince" un minigioco (podio) o si supera un passaggio | `event_director.gd`, `passage.gd` |
| Morte per combattimento | Vita a 0 entro 6 s dall'ultimo scontro | `SimWorld._vitals`, `_die` |
| Morte per ambiente o fame | Vita a 0 lontano da scontri; la causa registrata è `starvation` | `SimWorld._vitals` |
| Divorato da un giocatore | Morte immediata, causa `swallow` | `SimWorld._swallow` |
| Dopo la morte | Finestra con Rinasci, Rinasci con il party, Modifica, Menu | `world_panels.gd` → `death` |
| Taglia alla rinascita | `start + (raggiunta − start) × keep` (keep 0,6 / 0,75 / 0,75 / 0,75 / 0,5) | `SimWorld.reborn` |
| Che cosa si perde | Una parte della massa, le serie di effetti in corso | — |
| Che cosa resta | DNA, esperienza, livello, parti, potenziamenti, regioni, luoghi e sfide già fatti | `account_manager.gd`, `passage.gd` |

Uscire mentre si è sotto attacco equivale a morire ai fini della taglia: si riparte da quella che si avrebbe avuto morendo.

### 1.6 Durata

Non c'è un tempo di partita: si entra e si esce quando si vuole e la taglia viene conservata. Stime da `TEST_REPORT.md`, ottenute con giocatori automatici:

| Mondo | Tempo stimato per passare |
|---|---|
| Goccia | da 12 a oltre 30 minuti |
| Acque basse | circa 45 minuti |
| Costa | 40–80 minuti |
| Barriera | oltre un'ora |
| Oceano | senza fine |

La durata con persone vere è **NON VERIFICATA**.

### 1.7 Modalità

| Modalità | Descrizione | Stato |
|---|---|---|
| Gioca (partita aperta) | Entra nella partita di chi sta già giocando o ne apre una; fino a 8 persone, bot e animali | **IMPLEMENTATA** |
| Da solo | La stessa partita quando manca la rete o la partita aperta è disattivata | **IMPLEMENTATA** |
| Amici, in squadra | Con codice o "Raggiungi": fino a 5, tutti alleati | **IMPLEMENTATA** |
| Amici, rivali | Con codice: fino a 8, tutti contro tutti | **IMPLEMENTATA**, con molte persone **NON VERIFICATA** |
| Sandbox | Prova della creatura senza ricompense, con strumenti di sviluppo | **IMPLEMENTATA** |
| Tutorial | 9 passi, si avanza solo compiendo davvero l'azione | **IMPLEMENTATA** |
| Server dedicato (16 persone, party, elenco server) | Codice completo e provato in locale, mai pubblicato | **PARZIALE** |

### 1.8 Struttura tecnica in breve

```
interfaccia (scripts/ui)  ←→  WorldScreen (scripts/gameplay/view)
                                   ↓
                              GameClient  ── Transport ──  GameServer
                              predizione                      ↓
                              interpolazione               SimWorld (scripts/gameplay/sim)
                                                              ├ WorldDef     mappa deterministica
                                                              ├ Population   bot e branchi
                                                              ├ Pastures     cibo
                                                              ├ EventDirector eventi
                                                              ├ Strikes      attacchi
                                                              └ AiBrain      decisioni
AccountManager / LocalAccount  ←  AccountBridge  →  GameServer
Catalog legge data/*.json per tutti
```

Il gioco da solo, con amici o su server dedicato usa **lo stesso codice**: cambia solo il `Transport` (memoria locale, ENet, WebSocket, punto di appoggio).

### 1.9 Singleton (autoload)

| Nome | File | Compito |
|---|---|---|
| `SettingsManager` | `scripts/core/settings_manager.gd` | Impostazioni, qualità grafica, comandi rimappabili |
| `LocalizationManager` | `scripts/core/localization_manager.gd` | Lingua e testi |
| `AudioManager` | `scripts/audio/audio_manager.gd` | Musica a strati, ambienti per bioma, effetti |
| `AccountManager` | `scripts/core/account_manager.gd` | Profilo, creature, DNA, livello, potenziamenti, razze |
| `PartyManager` | `scripts/party/party_manager.gd` | Amici, presenza, party (server dedicato) |
| `NetworkManager` | `scripts/networking/network_manager.gd` | Avvio e chiusura delle partite |
| `SceneManager` | `scripts/core/scene_manager.gd` | Schermate, transizioni, finestre, notifiche |

Classi statiche usate ovunque: `Catalog` (dati), `Protocol` (messaggi), `Progression` (livelli), `Upgrades` (potenziamenti), `Blueprint` (genoma), `StatsCalculator` (statistiche), `UI` (componenti Glass), `Store` (acquisti).

L'elenco completo degli script con funzioni, variabili e dipendenze è nella sezione 14.

---

## 2. Le fasi evolutive

Ci sono **cinque mondi**, uno per era. Ogni mondo è una mappa circolare separata, con seme, scala e regole proprie (`data/stages.json`).

### 2.1 Quadro generale

| Voce | Goccia | Acque basse | Costa | Barriera | Oceano |
|---|---|---|---|---|---|
| Identificativo | `drop` | `shallow` | `coast` | `sea` | `ocean` |
| Scala (mostrata / simulata) | 1 | 3 | 18 | 72 | 250 |
| Massa iniziale simulata | 10 | 100 | 139 | 139 | 140 |
| Massa iniziale mostrata | 10 | 300 | 2.502 | 10.008 | 35.000 |
| Taglia per passare (mostrata) | 300 | 2.500 | 10.000 | 35.000 | nessuna, senza fine |
| Taglia per passare (simulata) | 300 | 833 | 556 | 486 | — |
| Raggio della mappa | 16.000 u | 40.000 u | 60.000 u | 80.000 u | 110.000 u |
| Diametro in schermate iniziali | 28 | 55 | 78 | 111 | 160 |
| Regioni | 6 | 4 | 4 | 5 | 5 |
| Regione centrale | Acque luminose | Laguna di sabbia | Scogliera | Giardino di coralli | Mare aperto |
| Luoghi / sfide per passare | 12 / 2 | 35 / 4 | 45 / 5 | 45 / 6 | — |
| Camere Evolutive | 45 | 200 | 300 | 410 | 600 |
| Zone fertili / nicchie | 56 / 24 | 190 / 50 | 260 / 60 | 330 / 70 | 430 / 60 |
| `gain` (resa generale) | 0,6 | 0,95 | 0,42 | 0,14 | 0,2 |
| `graze` (resa del cibo) | 2 | 0,7 | 0,45 | 0,5 | 0,45 |
| `feed` (resa delle prede) | 0,8 | 0,11 | 0,07 | 0,07 | 0,09 |
| `slow` (calo dell'appetito) | 0,25 | 1 | 1 | 1 | 0,5 |
| `prize` (premi) | 1 | 0,8 | 0,6 | 0,4 | 0,5 |
| `meal_max` (preda per bot) | 0,028 | 0,018 | 0,02 | 0,02 | 0,02 |
| Soglia di decadimento (simulata) | 330 | 900 | 1.300 | 1.300 | nessuna |
| Taglia conservata morendo (`keep`) | 60% | 75% | 75% | 75% | 50% |
| Rapporto per divorare | 5 | 3,2 | 2,8 | 2,7 | 2,6 |
| Andatura `pace` / `stride` | 1 / 0,1 | 0,95 / 0,3 | 0,92 / 0,3 | 0,92 / 0,3 | 0,95 / 0,3 |
| Bocconi per milione di u² | 9 | 7 | 7 | 7 | 4,5 |
| Massa massima dei bot (simulata) | 285 | 820 | 550 | 485 | 410 |
| Massa del guardiano (simulata) | 320 | 1.100 | 1.200 | 1.200 | 560 |
| Grado degli abitanti | 0 | 6 | 14 | 24 | 36 |
| Alimento pregiato | Nettare | Uova di pesce | Uova di pesce | Perla | Perla |
| Mezza inquadratura iniziale (`lens`) | 574 u | 730 u | 765 u | 723 u | 689 u |
| Ingrandimento massimo (`zoom`) | 2,6 | 2,6 | 2,6 | 2,6 | 3,4 |

Note di lettura:

- La **massa simulata** resta tra 10 e 1.000 circa in tutti i mondi tranne l'Oceano: è la `scale` a far apparire numeri sempre più grandi.
- "Decadimento" è la soglia oltre la quale la massa cala lentamente (0,0014 al secondo della parte in eccesso). In ogni mondo sta **sopra** la taglia richiesta per passare: in pratica agisce solo su chi resta nel mondo dopo aver raggiunto la taglia.
- Tutte le mappe sono circolari; il bordo è un muro (`WorldDef.resolve`) e le acque di confine sono povere di cibo.

### 2.2 Grandezza vera mostrata al giocatore

La lunghezza è un'interpolazione sui punti (`mass/sizes`), solo informativa:

| Punti mostrati | Lunghezza |
|---|---|
| 10 | 0,1 µm |
| 300 | 500 µm |
| 2.500 | 1,5 cm |
| 10.000 | 12 cm |
| 35.000 | 1,2 m |
| 100.000 | 3,4 m |
| 250.000 | 6,5 m |
| 640.000 | 10,5 m |
| 2.300.000 | 16 m |
| 10.000.000 | 25 m |
| 120.000.000 | 30 m |

### 2.3 Fase 1 — Goccia (`drop`)

| Voce | Contenuto |
|---|---|
| Tema | "Un minuscolo essere di poche cellule nel brodo primordiale" |
| Regioni | Acque luminose (centro), Foresta di alghe, Barriera corallina, Distesa di sedimenti, Bocche idrotermali, Abisso |
| Massa | Parte da 10, passa a 300 (scala 1: simulata e mostrata coincidono) |
| Accesso | Nessun requisito |
| Per uscire | 300 punti, 6 regioni, 12 luoghi, 2 sfide |
| Corpo | Parti da microrganismo: flagelli, ciglia, membrane, occhi semplici |
| Esclusive | Bocche idrotermali e calore (`vent_heat`), quindi l'unico mondo in cui il termotrofo funziona; eruzioni; appezzamenti poveri meno poveri (`barren` 0,4) |
| Cibo | Alghe, plancton, diatomee, spore, batteri, rotiferi, detriti, resti, minerali, nettare, eliche |
| Organismi | Bot da 9 a 285 di massa; cacciatori a 70 e 165; branchi di pascolatori, pulitori, vaganti e corazzati |
| Pericoli | Cacciatori più grandi, calore delle bocche oltre 0,55, energia che cala in Bocche idrotermali e Abisso, predatore antico (320) |

### 2.4 Fase 2 — Acque basse (`shallow`)

| Voce | Contenuto |
|---|---|
| Tema | "Larve e protopesci tra posidonia, laguna e mangrovie" |
| Regioni | Laguna di sabbia (centro), Prateria di posidonia, Radici di mangrovia, Estuario |
| Massa | Da 300 a 2.500 mostrata (100 → 833 simulata, scala 3) |
| Accesso | Passaggio della Goccia completato |
| Per uscire | 2.500 punti, 4 regioni, 35 luoghi, 4 sfide |
| Corpo obbligatorio | Coda larvale; una pinna o zampa; fessure branchiali; corpo lungo almeno 2,1 volte la larghezza |
| Differenze | Mappa 2,5 volte più larga; il cibo rende molto meno (`graze` 0,7); la taglia di partenza conta di più (`slow` 1); scompaiono sorgenti e abisso; compaiono larve, vermi, molluschi, posidonia |
| Pericoli | Cacciatori, eventi con acqua torbida, corrente forte nell'estuario (38 u/s) |

### 2.5 Fase 3 — Costa (`coast`)

| Voce | Contenuto |
|---|---|
| Tema | "Protopesci corazzati tra scogliere, estuari e praterie" |
| Regioni | Scogliera (centro), Prateria di posidonia, Bosco di laminarie, Estuario |
| Massa | Da 2.500 a 10.000 mostrata (139 → 556 simulata, scala 18) |
| Per uscire | 10.000 punti, 4 regioni, 45 luoghi, 5 sfide |
| Corpo obbligatorio | Coda da pesce; pinne pari; colonna vertebrale; branchie evolute; corpo ≥ 1,95 |
| Differenze | Più rocce, gradi "selvatici" a 14 per gli abitanti, crescita più lenta (`gain` 0,42), rapporto per divorare 2,8 |

### 2.6 Fase 4 — Barriera (`sea`)

| Voce | Contenuto |
|---|---|
| Tema | "Pesci veri, molti più grandi di te" |
| Regioni | Giardino di coralli (centro), Bosco di gorgonie, Bosco di laminarie, Scarpata profonda, Mare dei sargassi |
| Massa | Da 10.000 a 35.000 mostrata (139 → 486 simulata, scala 72) |
| Per uscire | 35.000 punti, 5 regioni, 45 luoghi, 6 sfide |
| Corpo obbligatorio | Coda, pinne pari, pinna dorsale, opercolo o archi branchiali, corpo ≥ 1,6 |
| Differenze | Crescita minima (`gain` 0,14), torna una regione buia (Scarpata, luce 0,26), pesci veri nei branchi |

### 2.7 Fase 5 — Oceano (`ocean`)

| Voce | Contenuto |
|---|---|
| Tema | "L'acqua più grande di tutte: squali, tonni e giganti" |
| Regioni | Mare aperto (centro), Scarpata profonda, Mare dei sargassi, Monte sommerso, Acque gelide |
| Massa | Da 35.000 mostrata (140 simulata, scala 250), **senza tetto** |
| Per uscire | Nessuna uscita: è l'ultimo mondo |
| Corpo obbligatorio | Coda falcata o lunata, pinne lunghe, dorsale alta o vela, branchie, corpo ≥ 1,8 |
| Esclusive | Crescita proporzionale alla taglia (`swell`), fino a 3 rivali per giocatore tra 0,8 e 1,5 volte la sua massa, corpo che smette di allargarsi a 38.000 simulata (9,5 milioni di punti), forza che cresce più piano sopra 1.200 simulata, nessun decadimento |
| Pericoli | Rivali, predatore antico proporzionato al giocatore (1,35 volte), fame reale per i giganti |

### 2.8 Requisiti anatomici per ogni passaggio

| Per entrare in | Requisito | Una qualunque di queste parti |
|---|---|---|
| Acque basse | Coda | Coda larvale (`tail_larval`) |
| Acque basse | Pinne | Abbozzo di pinna (`fin_bud`), Pinna laterale (`fin_side`), Zampa a remo (`leg_paddle`) |
| Acque basse | Branchie | Fessure branchiali (`gill_slits`) |
| Acque basse | Corpo affusolato | lunghezza almeno 2,1 volte la larghezza |
| Costa | Coda | Coda carnosa (`tail_lobe`), Pinna caudale (`fin_caudal`) |
| Costa | Pinne | Pinna carnosa (`fin_lobe`), Pinna laterale (`fin_side`), Pinna pettorale (`fin_pectoral`), Pinna a frangia (`fin_fringe`) |
| Costa | Colonna vertebrale | Vertebre (`vertebrae`) |
| Costa | Branchie | Tasche branchiali (`gill_pouches`), Branchie (`gill_arches`) |
| Costa | Corpo affusolato | lunghezza almeno 1,95 volte la larghezza |
| Barriera | Coda | Coda a ventaglio (`tail_fan`), Pinna caudale (`fin_caudal`), Coda a falce (`fin_lunate`) |
| Barriera | Pinne | Pinna a raggi (`fin_ray`), Pinna laterale (`fin_side`), Pinna pettorale (`fin_pectoral`), Pinna ad ala (`fin_wing`) |
| Barriera | Pinna dorsale | Pinna dorsale (`fin_dorsal`), Dorsale spinosa (`fin_spiny`), Vela dorsale (`sail_crest`) |
| Barriera | Branchie | Opercolo (`gill_cover`), Branchie (`gill_arches`) |
| Barriera | Corpo affusolato | lunghezza almeno 1,6 volte la larghezza |
| Oceano | Coda | Coda a mezzaluna (`tail_falcate`), Coda a falce (`fin_lunate`) |
| Oceano | Pinne | Pinna a falce (`fin_sickle`), Pinna pettorale (`fin_pectoral`), Pinna ad ala (`fin_wing`) |
| Oceano | Pinna dorsale | Pinna dorsale alta (`fin_high`), Vela dorsale (`sail_crest`) |
| Oceano | Branchie | Opercolo (`gill_cover`), Branchie (`gill_arches`) |
| Oceano | Corpo affusolato | lunghezza almeno 1,8 volte la larghezza |

### 2.9 Chi abita ogni mondo

Concorrenti (`crowd`): la massa è una distribuzione che parte dal primo valore e si allarga verso l'alto; "feroce" vuol dire aggressività 0,8–1.

| Mondo | Quota | Era del corpo | Massa minima simulata (mostrata) | Dispersione | Archetipi | Feroce |
|---|---|---|---|---|---|---|
| Goccia | 80% | 0 | 9 (9) | 1,15 | tutti | no |
| Goccia | 10% | 0 | 70 (70) | 0,3 | cacciatore | sì |
| Goccia | 10% | 0 | 165 (165) | 0,3 | cacciatore | sì |
| Acque basse | 58% | 1 | 62 (186) | 0,95 | tutti | no |
| Acque basse | 8% | 0 | 42 (126) | 0,35 | tutti | no |
| Acque basse | 10% | 1 | 230 (690) | 0,3 | cacciatore | sì |
| Acque basse | 12% | 1 | 420 (1.260) | 0,3 | cacciatore, vagante | sì |
| Acque basse | 12% | 1 | 680 (2.040) | 0,15 | cacciatore, corazzato | sì |
| Costa | 50% | 2 | 82 (1.476) | 0,95 | tutti | no |
| Costa | 12% | 1 | 46 (828) | 0,5 | tutti | no |
| Costa | 14% | 2 | 260 (4.680) | 0,3 | cacciatore | sì |
| Costa | 12% | 2 | 360 (6.480) | 0,2 | cacciatore, vagante | sì |
| Costa | 12% | 2 | 480 (8.640) | 0,1 | cacciatore, corazzato | sì |
| Barriera | 50% | 3 | 76 (5.472) | 0,95 | tutti | no |
| Barriera | 12% | 2 | 52 (3.744) | 0,6 | tutti | no |
| Barriera | 14% | 3 | 240 (17.280) | 0,28 | cacciatore | sì |
| Barriera | 11% | 3 | 340 (24.480) | 0,18 | cacciatore, vagante | sì |
| Barriera | 13% | 3 | 430 (30.960) | 0,1 | cacciatore | sì |
| Oceano | 44% | 4 | 72 (18.000) | 0,85 | tutti | no |
| Oceano | 18% | 3 | 42 (10.500) | 0,6 | tutti | no |
| Oceano | 18% | 4 | 210 (52.500) | 0,2 | cacciatore, vagante | sì |
| Oceano | 20% | 4 | 330 (82.500) | 0,18 | cacciatore, corazzato | sì |

Branchi (`herds`):

| Mondo | Quota | Era | Massa simulata (mostrata) | Tipi | Andatura |
|---|---|---|---|---|---|
| Goccia | 56% | 0 | 4,5–13 (4–13) | pascolatore, pulitore, vagante | 0,9 |
| Goccia | 26% | 0 | 1,6–3,4 (2–3) | pulitore, pascolatore | 0,6 |
| Goccia | 10% | 0 | 30–70 (30–70) | corazzato, pascolatore | 0,7 |
| Goccia | 8% | 0 | 14–26 (14–26) | vagante, pulitore | 0,85 |
| Acque basse | 46% | 0 | 4–20 (12–60) | cacciatore, vagante, pascolatore, corazzato, pulitore | 0,62 |
| Acque basse | 12% | 0 | 30–85 (90–255) | pascolatore, cacciatore | 0,75 |
| Acque basse | 24% | 1 | 22–58 (66–174) | pascolatore, vagante, pulitore | 0,85 |
| Acque basse | 10% | 1 | 7–16 (21–48) | pascolatore, vagante | 0,8 |
| Acque basse | 5% | 1 | 40–90 (120–270) | pulitore | 0,95 |
| Acque basse | 3% | 1 | 180–320 (540–960) | corazzato | 0,6 |
| Costa | 18% | 0 | 1–6 (18–108) | cacciatore, vagante, pascolatore, corazzato, pulitore | 0,5 |
| Costa | 28% | 1 | 8–30 (144–540) | cacciatore, vagante, pascolatore, corazzato, pulitore | 0,7 |
| Costa | 12% | 1 | 42–90 (756–1.620) | pascolatore, cacciatore, corazzato | 0,75 |
| Costa | 20% | 2 | 28–80 (504–1.440) | pascolatore, vagante, pulitore | 0,82 |
| Costa | 17% | 2 | 12–36 (216–648) | banco | 0,95 |
| Costa | 5% | 2 | 170–330 (3.060–5.940) | corazzato, vagante | 0,65 |
| Barriera | 14% | 1 | 1,4–8 (101–576) | cacciatore, vagante, pascolatore, corazzato, pulitore | 0,55 |
| Barriera | 20% | 2 | 9–34 (648–2.448) | cacciatore, corazzato, pascolatore, vagante | 0,72 |
| Barriera | 26% | 3 | 7–20 (504–1.440) | banco | 0,95 |
| Barriera | 20% | 3 | 30–75 (2.160–5.400) | banco, pascolatore | 0,92 |
| Barriera | 10% | 2 | 70–140 (5.040–10.080) | corazzato, cacciatore | 0,7 |
| Barriera | 10% | 3 | 160–320 (11.520–23.040) | pascolatore, vagante, corazzato | 0,78 |
| Oceano | 12% | 2 | 1,4–9 (350–2.250) | cacciatore, corazzato, vagante | 0,6 |
| Oceano | 26% | 3 | 2,6–9 (650–2.250) | banco | 0,95 |
| Oceano | 24% | 3 | 14–42 (3.500–10.500) | banco, pascolatore, corazzato | 0,9 |
| Oceano | 18% | 4 | 36–90 (9.000–22.500) | banco | 0,95 |
| Oceano | 10% | 3 | 70–130 (17.500–32.500) | cacciatore, corazzato | 0,8 |
| Oceano | 10% | 4 | 170–300 (42.500–75.000) | pascolatore, vagante | 0,8 |

### 2.10 Come avviene il passaggio, passo per passo

Stato: **IMPLEMENTATA** (provata in tutti e cinque i mondi da `tests/play_flow.tscn -- sea`).

1. **Requisiti** (`Passage.progress`): taglia mostrata ≥ `ascend`; tutte le regioni attraversate; luoghi scoperti ≥ `path.zones` (mai più del 60% di quelli esistenti); sfide superate ≥ `path.games`. Una sfida è un podio in un minigioco o almeno l'8% dei danni al predatore antico. Chi ha già superato un mondo (`free`) deve solo raggiungere la taglia.
2. **Memoria del cammino**: contatori nel profilo, `w<mondo>_b_<regione>`, `w<mondo>_zones`, `w<mondo>_games`. Restano dopo la morte e tra le partite.
3. **Inizio** (`SimWorld._player_progress`): vita piena, invulnerabilità, animazione di 3,2 s (`ascend/swell_s`), +200 DNA e +500 XP.
4. **Preparazione anticipata**: il server costruisce il mondo successivo su un altro thread (`GameServer._foresee`) e il client fa lo stesso (`WorldDef.Job`). La generazione è deterministica, quindi si scambiano solo seme e misure; se le impronte non coincidono il server invia la geometria.
5. **Metamorfosi**: messaggio "morph" al client, che apre l'editor senza via d'uscita finché il corpo non è adatto. `Blueprint.recast` propone gratis una forma già valida. Da soli il mondo si ferma; in compagnia si resta intoccabili.
6. **Conferma**: richiesta "evolve" con il nuovo blueprint. Il server controlla era, parti, requisiti, complessità, proprietà e razza.
7. **Trasferimento** (`GameServer._change_stage` → `SimWorld.adopt`): la creatura lascia la vecchia simulazione ed entra nella nuova.

Che cosa succede ai dati:

| Dato | Nel nuovo mondo |
|---|---|
| Punti mostrati | Uguali: `m_nuova = M / scale_nuova`, minimo 0,6 × `start` |
| Vita ed energia | Riportate al massimo |
| Tempi di ricarica | Azzerati |
| Ferite, veleni, bolle attive | Azzerati |
| Corpo | Nuova forma, stessa stirpe (`line`), stessa razza |
| Specializzazione | Mantenuta |
| DNA, esperienza, statistiche di vita, premi in sospeso | Mantenuti |
| Potenziamenti | Mantenuti, valgono in tutti i mondi |
| Fino a 12 vicini piccoli | Seguono il giocatore, rimpiccioliti |
| Protezione | 6 s |
| Regioni, luoghi e sfide | Si ricomincia: ogni mondo ha i suoi |

Un server tiene un mondo per stadio; giocatori in stadi diversi restano nella stessa partita ma non si incontrano. I mondi vuoti si fermano.

---

## 3. Le categorie alimentari

Dati: `diets` in `data/balance.json`. Codice: `StatsCalculator.compute`, `SimWorld._consume`, `_can_swallow`.

### 3.1 Tabella comparativa dei valori del codice

| Valore | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|
| Percorso piante / carne / detriti / minerali | 1 / 0 / 0 / 0,3 | 1 / 1 / 0,5 / 0,3 | 0 / 1 / 0 / 0,3 |
| Moltiplicatore di crescita | ×2 | ×1 | ×0,5 |
| Moltiplicatore di attacco | ×1 | ×1 | ×2 |
| Moltiplicatore di consumo | ×0,9 | ×1 | ×1 |
| Vita, velocità, accelerazione, agilità | ×1 | ×1 | ×1 |
| Difesa, resistenza, rigenerazione, energia | ×1 | ×1 | ×1 |
| Bocca iniziale | Bocca erbivora (`mouth_herb`) | Bocca onnivora (`mouth_omni`) | Bocca carnivora (`mouth_carn`) |
| Resa effettiva piante | 1,3 | 0,9 | 0 |
| Resa effettiva carne | 0 | 0,9 | 1,3 |
| Resa effettiva detriti | 0 | 0,3 | 0 |
| Resa effettiva minerali | 0,075 | 0,075 | 0,075 |
| Può divorare | no (solo il pesce d'oro) | sì | sì |
| Può divorare altri giocatori | no | sì | sì |
| Abilità esclusive | nessuna | nessuna | nessuna |

Efficienza effettiva di un alimento:

```
eff(cibo) = max( valore_bocca(cibo),  0,6 se percorso(cibo) ≥ 1 ) × percorso(cibo) × specializzazione(cibo)
            limitata tra 0 e 2,6;   minerali 0,075 se la bocca non li dichiara
            alimenti "any" (nettare, elica, uova, perla, oro) = 1 per tutti
            alimenti sotto 0,05 non vengono raccolti
```

### 3.2 Statistiche iniziali (corpo con cui nasce ogni razza, calcolate)

Corpo di partenza: bocca della razza, occhio semplice, flagello semplice.

| Statistica | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|
| Vita | 11,15 | 11,15 | 11,15 |
| Attacco | 1,08 | 1,13 | 2,42 |
| Velocità (u/s) | 150,8 | 150,8 | 150,8 |
| Sterzata (rad/s) | 6,35 | 6,35 | 6,35 |
| Accelerazione (moltiplicatore) | 0,807 | 0,807 | 0,807 |
| Difesa, spine, resistenza, sensi | 0 / 0 / 0 / 0 | 0 / 0 / 0 / 0 | 0 / 0 / 0 / 0 |
| Energia massima | 100 | 100 | 100 |
| Rigenerazione | 1 | 1 | 1 |
| Consumo al secondo | 0,369 | 0,412 | 0,429 |
| Vista (moltiplicatore) | 0,879 | 0,879 | 0,879 |
| Campo visivo (parte di mezzo schermo) | 0,48 | 0,48 | 0,48 |
| Complessità | 9 | 10 | 11 |
| Stile di attacco | morso | morso | morso |

### 3.3 Le stesse razze all'ingresso di ogni mondo (corpo proposto gratis dal gioco, calcolato)

| Mondo | Razza | Vita | Attacco | Velocità prima del fattore `pace` | Difesa | Resa piante / carne | Consumo/s | Complessità |
|---|---|---|---|---|---|---|---|---|
| Goccia | Erbivoro | 11,2 | 1,08 | 151 | 0 | 1,3 / 0 | 0,369 | 9 |
| Goccia | Onnivoro | 11,2 | 1,13 | 151 | 0 | 0,9 / 0,9 | 0,412 | 10 |
| Goccia | Carnivoro | 11,2 | 2,42 | 151 | 0 | 0 / 1,3 | 0,429 | 11 |
| Acque basse | Erbivoro | 58,7 | 5,93 | 130 | 0 | 1,3 / 0 | 0,667 | 14 |
| Acque basse | Onnivoro | 58,7 | 6,17 | 130 | 0 | 0,9 / 0,9 | 0,744 | 15 |
| Acque basse | Carnivoro | 58,7 | 13,27 | 130 | 0 | 0 / 1,3 | 0,774 | 16 |
| Costa | Erbivoro | 170,6 | 17,13 | 139 | 0 | 1,3 / 0 | 0,77 | 17 |
| Costa | Onnivoro | 170,6 | 17,81 | 139 | 0 | 0,9 / 0,9 | 0,859 | 18 |
| Costa | Carnivoro | 170,6 | 38,31 | 139 | 0 | 0 / 1,3 | 0,893 | 19 |
| Barriera | Erbivoro | 338,3 | 34,25 | 138 | 0 | 1,3 / 0 | 0,779 | 18 |
| Barriera | Onnivoro | 338,3 | 35,62 | 138 | 0 | 0,9 / 0,9 | 0,869 | 19 |
| Barriera | Carnivoro | 338,3 | 76,63 | 138 | 0 | 0 / 1,3 | 0,903 | 20 |
| Oceano | Erbivoro | 628,5 | 64,06 | 160 | 0 | 1,3 / 0 | 0,808 | 25 |
| Oceano | Onnivoro | 628,5 | 66,62 | 160 | 0 | 0,9 / 0,9 | 0,901 | 26 |
| Oceano | Carnivoro | 628,5 | 143,3 | 160 | 0 | 0 / 1,3 | 0,935 | 27 |

### 3.4 Quanti bocconi servono

Numero di alimenti di massa 1 necessari per andare dalla taglia iniziale alla soglia, senza prede (calcolato):

| Mondo | Da → a (simulata) | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|---|
| Goccia | 10 → 300 | 73 | 212 | 294 |
| Acque basse | 100 → 833 | 1.189 | 3.437 | 4.760 |
| Costa | 139 → 556 | 1.098 | 3.172 | 4.392 |
| Barriera | 139 → 486 | 2.133 | 6.163 | 8.533 |
| Oceano | 140 → 330 | 469 | 1.353 | 1.874 |

Il rapporto è sempre **1 : 2,9 : 4**, perché la crescita (2 / 1 / 0,5) si moltiplica per la resa della bocca iniziale (1,3 / 0,9 / 1,3).

### 3.5 Quanto nutre ogni regione, per razza (calcolato)

Indice = densità del bioma × somma di (quota dell'alimento × massa × efficienza × crescita della razza). Vale con le bocche iniziali e senza prede vive.

| Regione | Mondi | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|---|
| Acque luminose | Goccia | 1,36 | 0,55 | 0,07 |
| Foresta di alghe | Goccia | 1,89 | 0,76 | 0,09 |
| Distesa di sedimenti | Goccia | 0,34 | 0,35 | 0,13 |
| Bocche idrotermali | Goccia | 0,36 | 0,34 | 0,17 |
| Abisso | Goccia | 0,6 | 0,53 | 0,27 |
| Barriera corallina | Goccia | 1,75 | 0,87 | 0,26 |
| Prateria di posidonia | Acque basse, Costa | 1,39 | 0,82 | 0,27 |
| Bosco di laminarie | Costa, Barriera | 2,13 | 1,31 | 0,43 |
| Laguna di sabbia | Acque basse | 0,76 | 0,68 | 0,32 |
| Radici di mangrovia | Acque basse | 1,18 | 1 | 0,45 |
| Bosco di gorgonie | Barriera | 2,1 | 1,31 | 0,48 |
| Mare aperto | Oceano | 0,78 | 1,05 | 0,59 |
| Scarpata profonda | Barriera, Oceano | 0,35 | 0,93 | 0,62 |
| Estuario | Acque basse, Costa | 0,89 | 0,91 | 0,44 |
| Scogliera | Costa | 0,56 | 1,24 | 0,79 |
| Giardino di coralli | Barriera | 1,94 | 1,48 | 0,63 |
| Mare dei sargassi | Barriera, Oceano | 1,97 | 1,47 | 0,62 |
| Monte sommerso | Oceano | 0,75 | 1,71 | 1,1 |
| Acque gelide | Oceano | 0,69 | 1,53 | 0,97 |

La tabella mostra che **il carnivoro nella Goccia quasi non trova cibo statico** nelle regioni iniziali: deve cacciare. In Mare aperto e Acque gelide la situazione si rovescia.

### 3.6 Carnivoro

| Aspetto | Dato |
|---|---|
| Alimenti | Carne e prede; mai piante né detriti |
| Vantaggi | Attacco doppio, che resta doppio dopo i potenziamenti; divora prede e giocatori; dalla Costa in poi trova molta carne statica |
| Svantaggi | Crescita dimezzata; nella Goccia dipende dalla caccia; più esposto a spine e contrattacchi |
| Stile | Caccia, minigiochi di combattimento, guardiani |
| Abilità esclusive | **ASSENTE**: nessuna abilità è riservata a una razza |

### 3.7 Onnivoro

| Aspetto | Dato |
|---|---|
| Alimenti | Piante, carne, detriti (0,3 con la bocca iniziale) |
| Vantaggi | Trova cibo ovunque, può divorare, unico a sfruttare tutte le regioni della Goccia |
| Svantaggi | Resa 0,9 invece di 1,3 con la bocca iniziale; nessun moltiplicatore favorevole |
| Stile | Adattabile, esplorazione |
| Abilità esclusive | **ASSENTE** |

### 3.8 Erbivoro

| Aspetto | Dato |
|---|---|
| Alimenti | Piante; nessuna carne, anche se uccide |
| Vantaggi | Crescita doppia; consumo −10%; germogli in più attorno a lui (`Pastures._sprout`: ogni 35 passi se ha meno di 9 bocconi adatti vicino) |
| Svantaggi | Non può divorare altri organismi, nemmeno minuscoli; in Mare aperto e Acque gelide ha pochissimo cibo statico |
| Stile | Pascolo, crescita rapida, difesa |
| Abilità esclusive | **ASSENTE** (solo il bonus dei germogli) |

L'erbivoro uccide al primo colpo una preda non umana molto più piccola, ma non ne ricava massa. I bot erbivori invece divorano ciò che è 12 volte più piccolo.

### 3.9 Vita, velocità, resistenza, rigenerazione, metabolismo

- **Vita, velocità, accelerazione, agilità, difesa, resistenza, rigenerazione:** nessun moltiplicatore di razza. Differenze solo dalle parti montate.
- **Metabolismo:** solo l'erbivoro ha 0,9; le piccole differenze restanti vengono dalla complessità della bocca iniziale.

### 3.10 Si può cambiare razza? Come è memorizzata?

| Domanda | Risposta |
|---|---|
| Durante la partita | No: `GameServer` e `LocalAccount.save_creature` rimettono sempre la razza registrata |
| Da menu | No. È legata all'essere (`line`) e si sceglie una volta |
| Come averne un'altra | Con uno degli altri due posti: ogni account ha 3 esseri |
| Dove sta | `LocalAccount.d.races[line]`, copiata nell'account in rete; nel backend `accounts.races`; dentro ogni blueprint in `diet` |
| Esseri creati prima della 0.7 | Scelgono una volta, alla prima apertura (`choose_race`) |
| Chi controlla | `Upgrades`/`LocalAccount` sul dispositivo; server e backend per il dedicato |

---

## 4. Creazione della creatura e sistema genetico

### 4.1 Editor

Stato: **IMPLEMENTATA**. File: `scripts/ui/screens/creature_editor.gd` (schermata), `scripts/ui/widgets/editor_canvas.gd` (area di modifica), `scripts/evolution/editor_model.gd` (stato e regole), `scripts/creatures/blueprint.gd` (dati), `scripts/creatures/creature_mesh_builder.gd` (aspetto).

Categorie dell'inventario: Corpo, Bocche, Occhi, Propulsione, Difesa, Attacco, Sensi, Metabolismo, Decorazioni, Colori, Motivi, Materiali, Biologia (razza in sola lettura e specializzazione). Sui telefoni sono raccolte in quattro schede: corpo, parti, aspetto, vita.

Funzioni presenti: trascinamento delle parti sul corpo, maniglie per i segmenti, simmetria, rotazione, scala, curvatura, 120 passi di annulla/ripeti, forme base per era, creatura casuale entro il budget, prova in sandbox, confronto delle statistiche con la versione salvata, costo delle parti mancanti e acquisto al salvataggio, avviso su ciò che impedisce il salvataggio (`EditorModel.problem`).

Quando si apre: alla creazione dell'essere, dal menu "La mia specie", in una Camera Evolutiva (`embedded`), nella metamorfosi (`morph`).

### 4.2 Rappresentazione tecnica del genoma

Un blueprint è un dizionario compatibile con JSON, **schema 3**, massimo 16.384 byte:

```json
{
  "v": 3,
  "id": "c_<18 cifre esadecimali>",
  "owner": "", "name": "nome (≤20)",
  "era": 0,
  "line": "id della stirpe: uguale in tutte le forme dello stesso essere",
  "body": { "nodes": [ {"g": 22, "w": 30, "y": 0, "a": 0}, "… da 3 a 10" ] },
  "parts": [ {
      "id": "flag_simple",
      "t": 1.0, "s": 0.0,
      "sym": 0, "n": 2,
      "rot": 0, "sc": 1, "len": 1, "wid": 1, "cur": 0, "var": 0,
      "col": "", "al": 1, "gl": 0, "z": 0 } ],
  "colors": { "p": "", "s": "", "t": "", "app": "", "eye": "", "mem": "", "glow": "" },
  "pattern": { "id": "none", "scale": 1, "density": 0.5, "rot": 0, "contrast": 0.5, "dist": 0, "intensity": 0.7, "seed": 0, "warp": 0 },
  "material": { "id": "membrane", "grad": 1, "amt": 0.7, "alpha": 1, "iri": 0, "gloss": 0.5, "glow": 0.25 },
  "diet": "omni",
  "spec": "none"
}
```

| Campo | Significato |
|---|---|
| `g`, `w`, `y`, `a` | Distanza dal nodo precedente, mezza larghezza, spostamento laterale, asimmetria |
| `t`, `s` | Posizione sul corpo: `t` da 0 (testa) a 1 (coda), `s` da −1 a 1 (lati) |
| `sym` | 0 singola, 1 coppia simmetrica, 2 e 3 distribuzioni multiple con `n` copie |
| `sc`, `len`, `wid`, `cur`, `rot`, `var` | Scala, allungamento, larghezza, curvatura, rotazione, variante grafica |
| `col`, `al`, `gl`, `z` | Colore proprio, trasparenza, luminescenza, ordine di disegno |

**Le statistiche non sono mai salvate**: `StatsCalculator.compute(blueprint)` le ricava ogni volta.

### 4.3 Limiti del corpo

| Limite | Valore |
|---|---|
| Nodi | 3–10 |
| Distanza tra nodi | 12–46 |
| Mezza larghezza | 8–62 |
| Lunghezza totale | 48–300 |
| Spostamento laterale / pendenza / asimmetria | 60 / 0,62 / 0,45 |
| Parti | 48 (96 copie contando la simmetria) |
| Scala e allungamento di una parte | 0,5–2 |
| Obbligatori | Almeno una bocca e una propulsione |
| Complessità | `min(22 + 1,1 × (livello − 1), 120)` |
| Decorazioni | `min(12 + 0,25 × (livello − 1), 32)` |

### 4.4 Parametri estetici e funzionali

**Solo estetici** (nessun effetto sulle statistiche): colori, 34 motivi, 12 materiali, 8 tavolozze, trasparenza, iridescenza, lucentezza, luminescenza, variante grafica, colore delle parti, decorazioni (categoria `deco`).

**Funzionali**:

| Parametro | Effetto |
|---|---|
| Rapporto lunghezza/larghezza | `slim = smoothstep(1,2; 4,6; L / 2W)`: affusolato = più veloce (fino a +24% rispetto a tozzo), meno agile, meno vita |
| Distribuzione avanti/dietro | Corpo pesante davanti: accelerazione minore |
| Parti e loro numero | Sommano le statistiche grezze |
| Scala e allungamento della parte | `potenza = peso_copia × √(sc × √(len × wid))` |
| Simmetria | Coppia = peso 1; copie multiple = 0,5 × n; singola fuori centro = 0,6 |
| Posizione | Difesa e spine proteggono solo il settore in cui stanno (8 settori da 45°); parti al centro valgono 0,7 ovunque |
| Bocca | Decide che cosa rende, il punto da cui si morde, il tipo di attacco |

**L'area visiva e quella di collisione dipendono solo dalla massa**, mai dalla forma disegnata.

### 4.5 Dalle parti alle statistiche

Ogni statistica somma i contributi e poi passa per una curva a rendimento decrescente:

```
curva(x) = cap × (1 − e^(−k·x / cap))     per x > 0
curva(x) = max(x, −cap)                   per x ≤ 0
```

| Statistica | Tetto `cap` | Pendenza `k` |
|---|---|---|
| Velocità | 0,75 | 0,9 |
| Accelerazione | 0,9 | 0,9 |
| Agilità | 0,8 | 0,9 |
| Danno | 4 | 0,9 |
| Difesa | 0,62 | 1,3 |
| Spine | 0,6 | 1,2 |
| Vista | 0,7 | 1 |
| Sensibilità | 0,9 | 1 |
| Vita | 0,9 | 0,9 |
| Energia | 0,9 | 0,9 |
| Rigenerazione | 0,9 | 0,9 |
| Resistenza | 0,75 | 1,1 |
| Metabolismo | 0,4 | 1,2 |
| Supporto | 0,6 | 1 |

Formule finali (in ordine di calcolo, `StatsCalculator.compute`):

| Statistica | Formula |
|---|---|
| Velocità | `(0,72 + curva) × lerp(0,90; 1,12; slim) × max(1 − 0,55·peso; 0,45) × spec` |
| Accelerazione | `(0,65 + curva) × lerp(1,08; 0,94; slim) × lerp(1,08; 0,94; fronte) × max(1 − 0,7·peso; 0,4)` |
| Agilità | `max(0,72 + curva; 0,3) × lerp(1,2; 0,78; slim) × max(1 − 0,4·peso; 0,5)` |
| Stabilità | somma, limitata a 0–0,8: riduce il trascinamento delle correnti |
| Vita | `(1 + curva) × lerp(1,14; 0,88; slim) × spec` |
| Energia, rigenerazione | `1 + curva` |
| Danno | `(0,95 + curva(danno di tutte le parti)) × razza × spec` |
| Difesa, spine | curva sul totale; quella usata in combattimento è per settore |
| Vista | `0,72 + curva` |
| Visione al buio | somma, −0,3 … 0,9 |
| Campo visivo dei bot (`fov`) | somma, 0–1 |
| Sensi | curva |
| Resistenza | `curva + spec`, 0–0,85 |
| Portata / rallentamento / risucchio | somme, massimi 0,8 / 0,5 / 0,8 |
| Consumo | `(1 + consumo parti + complessità × 0,004) × razza × (1 − metabolismo)` |

**Rendimento decrescente misurato**: quante unità della stessa parte servono per avvicinarsi al limite (corpo onnivoro iniziale più n copie, calcolato).

| Parte | Statistica finale | 0 copie | 1 copie | 2 copie | 4 copie | 8 copie | 16 copie |
|---|---|---|---|---|---|---|---|
| Placca | Difesa | 0 | 0,229 | 0,374 | 0,522 | 0,605 | 0,62 |
|  | Velocità | 0,811 | 0,775 | 0,739 | 0,668 | 0,525 | 0,365 |
|  | Agilità | 0,835 | 0,808 | 0,782 | 0,728 | 0,621 | 0,417 |
|  | Consumo | 1,06 | 1,11 | 1,16 | 1,26 | 1,46 | 1,86 |
| Aculei | Spine | 0 | 0,4 | 0,534 | 0,593 | 0,6 | 0,6 |
|  | Velocità | 0,811 | 0,802 | 0,793 | 0,775 | 0,739 | 0,668 |
| Membrana spessa | Vita | 1,115 | 1,337 | 1,51 | 1,749 | 1,983 | 2,1 |
|  | Velocità | 0,811 | 0,797 | 0,784 | 0,757 | 0,704 | 0,597 |
| Strato di grasso | Vita | 1,115 | 1,568 | 1,816 | 2,028 | 2,11 | 2,118 |
|  | Velocità | 0,811 | 0,788 | 0,766 | 0,721 | 0,632 | 0,454 |
| Squame di cristallo | Difesa | 0 | 0,424 | 0,558 | 0,614 | 0,62 | 0,62 |
|  | Spine | 0 | 0,156 | 0,271 | 0,419 | 0,546 | 0,595 |
|  | Velocità | 0,811 | 0,784 | 0,757 | 0,704 | 0,597 | 0,383 |
| Flagello | Velocità | 0,811 | 0,927 | 1,018 | 1,146 | 1,274 | 1,342 |
|  | Consumo | 1,06 | 1,092 | 1,124 | 1,188 | 1,316 | 1,572 |
| Occhio sporgente | Vista | 0,879 | 1,067 | 1,19 | 1,323 | 1,402 | 1,419 |
|  | Difesa | 0 | -0,04 | -0,08 | -0,16 | -0,32 | -0,62 |
| Zanna laterale | Danno | 1,126 | 1,455 | 1,756 | 2,282 | 3,089 | 4,044 |
|  | Spine | 0 | 0,156 | 0,271 | 0,419 | 0,546 | 0,595 |
| Vacuolo energetico | Energia | 1 | 1,297 | 1,496 | 1,718 | 1,863 | 1,899 |
|  | Consumo | 1,06 | 1,076 | 1,092 | 1,124 | 1,188 | 1,316 |
| Mitocondri | Rigenerazione | 1 | 1,326 | 1,534 | 1,751 | 1,875 | 1,899 |
|  | Consumo | 1,06 | 0,885 | 0,793 | 0,725 | 0,736 | 0,828 |

### 4.6 DNA: la valuta

Il DNA è una **moneta**, non un codice genetico: serve a comprare parti, motivi, materiali, specializzazioni e potenziamenti.

| Voce | Valore |
|---|---|
| DNA iniziale | 2.000 |
| Elementi gratuiti all'inizio | Tutte le parti, motivi e materiali con costo 0, più la bocca della razza |
| Costo delle parti | da 0 a 1.800 (tabella 4.8); 24 parti sono gratuite |
| Skin (motivi speciali) | 16, da 1.500 a 6.000 DNA, solo colore |
| Specializzazioni | 250–500 DNA, una volta sola |
| Potenziamenti | formula in 5.9 |

Come si guadagna:

| Fonte | DNA |
|---|---|
| Alimento | `dna × 3` (4,05 un'alga, 56,7 un'elica) |
| Uccisione di un più piccolo (< 0,7) / pari / più grande (> 1,35) | 7–27 / 20–54 / 40–108 |
| Uccisione di un animale | 40% dei valori sopra |
| Animale divorato | 2,2 |
| Guardiano | 122 × quota di danno |
| Minigiochi | 81–135 secondo il gioco, ridotti al 60% e 35% per secondo e terzo |
| Regione scoperta | 135 |
| Sopravvivenza attiva | 5,5 al minuto |
| Passaggio di mondo | 200 |
| Livello dell'account | 40 + 7 × livello |
| Missioni | 80–15.600 (appendice B) |
| Obiettivi | 130–19.500 (appendice C) |
| Oltre 2.500 DNA nella stessa partita | ogni guadagno × 0,45 |
| Stessa vittima entro 300 s | × 0,25 |
| Limite per invio dei premi | 4.000 DNA e 20.000 XP |
| Limite tra amici | 320 DNA e 500 XP al minuto |

### 4.7 Mutazioni

| Tipo | Stato |
|---|---|
| Mutazioni casuali del giocatore | **ASSENTE** |
| Cambi volontari del corpo | **IMPLEMENTATA** (Camera Evolutiva e menu) |
| Adattamento obbligatorio tra mondi | **IMPLEMENTATA** (`needs`) |
| Evoluzione automatica dei bot | **IMPLEMENTATA**: quando un bot cambia specie `CreatureGenerator.evolve` aggiunge o sostituisce parti |
| Ereditarietà tra individui | **ASSENTE** (la `line` lega solo le forme dello stesso essere) |

### 4.8 Catalogo completo delle parti

128 parti in `data/parts.json`. "Mondi" indica gli stadi in cui la parte si può montare (0 Goccia … 4 Oceano). "Effetto di una copia" è la variazione reale delle statistiche finali aggiungendo quella parte al corpo onnivoro iniziale (calcolato): tiene già conto delle curve.

#### Bocche (25)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Bocca filtrante gigante `mouth_basker` | 4 | 1 | 0 | 5 | comune | testa | danno +0,2, filtro (non letto) +0,25 | resa piante 1,35, carne 0,8, detriti 0,5 | — |
| Bocca filtrante `mouth_filter` | 0 | 1 | 0 | 3 | comune | testa | danno +0,05 | resa piante 1, carne 0, detriti 0,5 | danno −0,131, consumo −0,008 |
| Bocca da pesciolino `mouth_fry` | 3 | 1 | 0 | 4 | comune | testa | danno +0,5 | resa piante 0,85, carne 0,9, detriti 0,5 | danno +0,25, consumo −0,004 |
| Bocca senza mascella `mouth_gape` | 2 | 1 | 0 | 4 | comune | testa | danno +0,3 | resa piante 1, carne 0,7, detriti 0,8 | danno +0,085, consumo −0,004 |
| Fauci `mouth_maw` | 4 | 1 | 0 | 5 | comune | testa | danno +0,9, consumo +0,03 | resa piante 0,4, carne 1,15, detriti 0,4 | danno +0,557, consumo +0,03 |
| Lame ossee `mouth_shear` | 2 | 1 | 0 | 5 | comune | testa | danno +0,8, consumo +0,03 | resa piante 0,1, carne 1,2, detriti 0,4; colpo: stretta | danno +0,483, consumo +0,03 |
| Bocca a fessura `mouth_slit` | 1 | 1 | 0 | 3 | comune | testa | danno +0,2 | resa piante 1,05, carne 0,45, detriti 0,6 | consumo −0,008 |
| Bocca a ventosa dentata `mouth_sucker` | 1 | 1 | 0 | 4 | comune | testa | danno +0,6, consumo +0,03 | resa piante 0,1, carne 1,15, detriti 0,5; colpo: risucchio | danno +0,329, consumo +0,026 |
| Bocca erbivora `mouth_herb` | 0–4 | 1 | 120 | 4 | comune | testa | danno +0,15 | resa piante 1,3, carne 0, detriti 0,4 | danno −0,043, consumo −0,004 |
| Bocca onnivora `mouth_omni` | 0–4 | 1 | 180 | 5 | comune | testa | danno +0,2 | resa piante 0,9, carne 0,9, detriti 0,6 | — |
| Bocca carnivora `mouth_carn` | 0–4 | 1 | 220 | 6 | comune | testa | danno +0,3, consumo +0,04 | resa piante 0, carne 1,3, detriti 0,3 | danno +0,085, consumo +0,044 |
| Bocca detritivora `mouth_detritus` | 0–4 | 2 | 160 | 4 | comune | testa | danno +0,08, resistenza +0,08 | resa piante 0,5, carne 0,35, detriti 1,6, minerali 0,9 | danno −0,105, resistenza +0,083, consumo −0,004 |
| Raschiatore `mouth_scraper` | 0–4 | 2 | 240 | 5 | comune | testa | danno +0,25 | resa piante 1,35, carne 0, detriti 0,8, minerali 0,8 | danno +0,043 |
| Ventosa `mouth_suction` | 0–1 | 3 | 280 | 5 | insolita | testa | danno +0,2, portata +0,35 | resa piante 1,15, carne 0,3, detriti 0,9; colpo: risucchio | portata +0,35 |
| Becco `mouth_beak` | 0–4 | 3 | 320 | 6 | insolita | testa | danno +0,85, difesa +0,05 | resa piante 0,8, carne 0,95, detriti 0,4; colpo: beccata | danno +0,52, difesa +0,062, consumo +0,004 |
| Mandibole `mouth_mandible` | 0–1 | 4 | 420 | 8 | insolita | testa | danno +1,15, consumo +0,06, peso +0,04 | resa piante 0,2, carne 1,25, detriti 0,4; colpo: stretta | accelerazione −0,023, agilità −0,013, danno +0,736, velocità −0,018, consumo +0,072 |
| Proboscide `mouth_proboscis` | 0 | 5 | 340 | 6 | insolita | testa | danno +0,55, portata +0,5 | resa piante 1,1, carne 0,8, detriti 0,5; colpo: risucchio | danno +0,29, portata +0,5, consumo +0,004 |
| Becco a uncino `mouth_hook` | 0–4 | 7 | 480 | 7 | insolita | testa | danno +1, consumo +0,02 | resa piante 0,7, carne 1,1, detriti 0,4; colpo: beccata | danno +0,63, consumo +0,028 |
| Bocca parassita `mouth_parasite` | 0 | 8 | 520 | 7 | rara | testa | danno +0,6 | resa piante 0, carne 1,15, detriti 0,5; colpo: risucchio; cura 25% del danno | danno +0,329, drain +0,25, consumo +0,008 |
| Bocca segmentata `mouth_segment` | 0 | 9 | 460 | 7 | rara | testa | danno +0,95 | resa piante 0,6, carne 1,25, detriti 0,6 | danno +0,594, consumo +0,008 |
| Macina `mouth_grinder` | 0–4 | 9 | 560 | 6 | insolita | testa | danno +0,45, difesa +0,04 | resa piante 1,55, carne 0,3, detriti 0,8, minerali 1; colpo: stretta | danno +0,209, difesa +0,05, consumo +0,004 |
| Becco frantumatore `mouth_crusher` | 2–4 | 11 | 620 | 7 | rara | testa | danno +0,6, difesa +0,08 | resa piante 1,6, carne 0,4, detriti 0,6, minerali 0,6; colpo: beccata | danno +0,329, difesa +0,096, consumo +0,008 |
| Mascelle `mouth_jaws` | 3–4 | 12 | 780 | 9 | rara | testa | danno +1,35, consumo +0,07, peso +0,03 | resa piante 0, carne 1,5, detriti 0,4; colpo: stretta | accelerazione −0,017, agilità −0,01, danno +0,872, velocità −0,013, consumo +0,086 |
| Mascella a sega `mouth_saw` | 1–4 | 15 | 900 | 9 | rara | testa | danno +1,45, consumo +0,06, peso +0,03 | resa piante 0,2, carne 1,45, detriti 0,4; colpo: stretta | accelerazione −0,017, agilità −0,01, danno +0,937, velocità −0,013, consumo +0,076 |
| Fauci abissali `mouth_abyss` | 3–4 | 22 | 1.600 | 10 | epica | testa | danno +1,7, consumo +0,07 | resa piante 0,4, carne 1,6, detriti 0,6; colpo: stretta | danno +1,095, consumo +0,09 |

#### Occhi (11)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Occhio semplice `eye_simple` | 0–4 | 1 | 0 | 2 | comune | ovunque | vista +0,18 | — | consumo +0,008, vista +0,123 |
| Occhio sporgente `eye_bulging` | 0–4 | 1 | 140 | 3 | comune | ovunque | vista +0,3, difesa −0,04 | — | difesa −0,04, consumo +0,012, vista +0,189 |
| Occhio ornato `eye_ornate` | 0–4 | 2 | 110 | 0 | insolita | ovunque | — | solo aspetto | — |
| Occhio infossato `eye_sunken` | 0–1 | 2 | 150 | 3 | comune | ovunque | vista +0,16, difesa +0,05 | — | difesa +0,062, consumo +0,012, vista +0,111 |
| Occhio composto `eye_compound` | 0 | 3 | 260 | 4 | insolita | ovunque | vista +0,3, campo visivo +0,35 | — | campo visivo +0,35, consumo +0,016, vista +0,189 |
| Occhio luminoso `eye_light` | 0 | 5 | 300 | 4 | insolita | ovunque | vista +0,42, visione al buio −0,2 | — | visione al buio −0,2, consumo +0,016, vista +0,244 |
| Grappolo di occhi `eye_cluster` | 0 | 6 | 340 | 5 | insolita | ovunque | vista +0,38, campo visivo +0,5 | — | campo visivo +0,5, consumo +0,02, vista +0,227 |
| Occhio notturno `eye_dark` | 0–4 | 7 | 380 | 4 | rara | ovunque | vista +0,2, visione al buio +0,7 | — | visione al buio +0,7, consumo +0,016, vista +0,135 |
| Occhio di pesce `eye_fish` | 2–4 | 8 | 360 | 4 | insolita | ovunque | vista +0,46, campo visivo +0,2 | — | campo visivo +0,2, consumo +0,016, vista +0,261 |
| Occhio di falco `eye_hawk` | 1–4 | 12 | 620 | 5 | rara | ovunque | vista +0,62, campo visivo +0,1 | — | campo visivo +0,1, consumo +0,02, vista +0,318 |
| Occhio abissale `eye_abyss` | 2–4 | 19 | 1.200 | 6 | epica | ovunque | vista +0,7, visione al buio +0,6, campo visivo +0,2 | — | visione al buio +0,6, campo visivo +0,2, consumo +0,024, vista +0,342 |

#### Propulsione (28)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Abbozzo di pinna `fin_bud` | 1 | 1 | 0 | 2 | comune | bordo | agilità +0,2, accelerazione +0,06, consumo +0,01 | — | accelerazione +0,05, agilità +0,187, consumo +0,018 |
| Pinna dorsale alta `fin_high` | 4 | 1 | 0 | 3 | comune | ovunque | stabilità +0,3, velocità +0,08, agilità +0,06 | — | agilità +0,061, velocità +0,05, stabilità +0,3, consumo +0,012 |
| Pinna carnosa `fin_lobe` | 2 | 1 | 0 | 3 | comune | bordo | agilità +0,26, accelerazione +0,08, consumo +0,01 | — | accelerazione +0,066, agilità +0,235, consumo +0,022 |
| Pinna a raggi `fin_ray` | 3 | 1 | 0 | 3 | comune | bordo | agilità +0,3, velocità +0,06, consumo +0,01 | — | agilità +0,266, velocità +0,038, consumo +0,022 |
| Pinna a falce `fin_sickle` | 4 | 1 | 0 | 4 | comune | bordo | agilità +0,32, velocità +0,12, stabilità +0,1, consumo +0,01 | — | agilità +0,28, velocità +0,073, stabilità +0,1, consumo +0,026 |
| Dorsale spinosa `fin_spiny` | 3 | 1 | 0 | 2 | comune | ovunque | stabilità +0,25, agilità +0,1 | — | agilità +0,099, stabilità +0,25, consumo +0,008 |
| Flagello `flag_simple` | 0 | 1 | 0 | 3 | comune | bordo | velocità +0,2, accelerazione +0,12, consumo +0,02 | — | accelerazione +0,097, velocità +0,116, consumo +0,032 |
| Coda a mezzaluna `tail_falcate` | 4 | 1 | 0 | 6 | comune | coda | velocità +0,5, accelerazione +0,2, consumo +0,04 | — | accelerazione +0,155, velocità +0,245, consumo +0,064 |
| Coda a ventaglio `tail_fan` | 3 | 1 | 0 | 5 | comune | coda | velocità +0,4, accelerazione +0,26, consumo +0,04 | — | accelerazione +0,196, velocità +0,207, consumo +0,06 |
| Coda larvale `tail_larval` | 1 | 1 | 0 | 4 | comune | coda | velocità +0,3, accelerazione +0,2, consumo +0,03 | — | accelerazione +0,155, velocità +0,164, consumo +0,046 |
| Coda carnosa `tail_lobe` | 2 | 1 | 0 | 4 | comune | coda | velocità +0,36, accelerazione +0,24, consumo +0,03 | — | accelerazione +0,183, velocità +0,191, consumo +0,046 |
| Flagello corto `flag_short` | 0 | 1 | 120 | 3 | comune | bordo | velocità +0,1, accelerazione +0,3, agilità +0,06, consumo +0,02 | — | accelerazione +0,222, agilità +0,061, velocità +0,061, consumo +0,032 |
| Fila di ciglia `cilia_row` | 0 | 1 | 160 | 3 | comune | bordo | agilità +0,3, accelerazione +0,1, velocità +0,05, consumo +0,01 | — | accelerazione +0,081, agilità +0,266, velocità +0,032, consumo +0,022 |
| Pinna dorsale `fin_dorsal` | 1–3 | 2 | 200 | 3 | comune | ovunque | agilità +0,16, velocità +0,12, stabilità +0,3 | — | agilità +0,153, velocità +0,073, stabilità +0,3, consumo +0,012 |
| Doppio flagello `flag_double` | 0 | 2 | 240 | 5 | comune | bordo | velocità +0,3, accelerazione +0,24, consumo +0,04 | — | accelerazione +0,183, velocità +0,164, consumo +0,06 |
| Pinna laterale `fin_side` | 1–4 | 2 | 260 | 4 | comune | bordo | agilità +0,34, velocità +0,1, consumo +0,02 | — | agilità +0,295, velocità +0,061, consumo +0,036 |
| Zampa a remo `leg_paddle` | 0–1 | 3 | 210 | 4 | comune | bordo | accelerazione +0,34, agilità +0,12, consumo +0,02 | — | accelerazione +0,247, agilità +0,117, consumo +0,036 |
| Plica natatoria `fin_fold` | 1–2 | 3 | 220 | 4 | insolita | bordo | agilità +0,28, velocità +0,16, stabilità +0,2, consumo +0,02 | — | agilità +0,251, velocità +0,095, stabilità +0,2, consumo +0,036 |
| Flagello lungo `flag_long` | 0 | 3 | 300 | 5 | insolita | bordo | velocità +0,42, accelerazione +0,05, agilità −0,08, consumo +0,04 | — | accelerazione +0,042, agilità −0,093, velocità +0,215, consumo +0,06 |
| Pinna caudale `fin_caudal` | 2–3 | 4 | 380 | 6 | insolita | coda | velocità +0,45, accelerazione +0,25, consumo +0,05 | — | accelerazione +0,189, velocità +0,227, consumo +0,074 |
| Pinna a frangia `fin_fringe` | 2–4 | 6 | 340 | 5 | insolita | bordo | agilità +0,34, velocità +0,12, stabilità +0,25, consumo +0,02 | — | agilità +0,295, velocità +0,073, stabilità +0,25, consumo +0,04 |
| Membrana ondulante `membrane_wave` | 0 | 7 | 440 | 6 | rara | bordo | agilità +0,4, velocità +0,22, stabilità +0,3, consumo +0,03 | — | agilità +0,336, velocità +0,126, stabilità +0,3, consumo +0,054 |
| Sifone a getto `jet_siphon` | 0–1 | 8 | 560 | 8 | rara | coda | accelerazione +0,35, velocità +0,12, consumo +0,05 | abilità Getto | accelerazione +0,253, velocità +0,073, consumo +0,082 |
| Pinna pettorale `fin_pectoral` | 2–4 | 9 | 520 | 6 | insolita | bordo | agilità +0,44, velocità +0,14, stabilità +0,2, consumo +0,02 | — | agilità +0,362, velocità +0,084, stabilità +0,2, consumo +0,044 |
| Coda a falce `fin_lunate` | 3–4 | 10 | 640 | 7 | rara | coda | velocità +0,62, accelerazione +0,2, consumo +0,05 | — | accelerazione +0,155, velocità +0,285, consumo +0,078 |
| Pinna ad ala `fin_wing` | 3–4 | 12 | 720 | 8 | rara | bordo | agilità +0,4, velocità +0,26, stabilità +0,3, consumo +0,03 | — | agilità +0,336, velocità +0,146, stabilità +0,3, consumo +0,062 |
| Pinna a nastro `fin_ribbon` | 2–4 | 13 | 720 | 7 | rara | bordo | agilità +0,5, accelerazione +0,26, stabilità +0,3, consumo +0,03 | — | accelerazione +0,196, agilità +0,399, stabilità +0,3, consumo +0,058 |
| Pinna a getto `fin_turbo` | 2–4 | 18 | 1.250 | 8 | rara | coda | accelerazione +0,55, velocità +0,35, consumo +0,06 | abilità Getto | accelerazione +0,362, velocità +0,186, consumo +0,092 |

#### Attacco (15)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Zanna laterale `fang_side` | 0–1 | 2 | 260 | 5 | comune | bordo | danno +0,4, spine +0,15, consumo +0,02 | colpo: taglio | danno +0,329, spine +0,156, consumo +0,04 |
| Corno a lancia `spear_horn` | 0–4 | 5 | 420 | 6 | insolita | bordo | danno +0,7, peso +0,04, agilità −0,05 | colpo: trafittura | accelerazione −0,023, agilità −0,07, danno +0,557, velocità −0,018, consumo +0,024 |
| Tentacolo prensile `grasper` | 0–1 | 6 | 460 | 7 | insolita | bordo | danno +0,3, portata +0,2, consumo +0,04 | abilità Presa; colpo: frustata | danno +0,25, portata +0,2, consumo +0,068 |
| Filamenti collosi `slow_apparatus` | 0–1 | 7 | 440 | 6 | insolita | bordo | danno +0,15, rallentamento +0,35 | colpo: frustata | danno +0,127, rallentamento +0,35, consumo +0,024 |
| Ghiandola a nube `emission_gland` | 0 | 8 | 520 | 7 | rara | ovunque | consumo +0,03, danno +0,35 | abilità Nube; colpo: veleno | danno +0,29, consumo +0,058 |
| Pungiglione `stinger` | 0–4 | 8 | 520 | 6 | insolita | bordo | danno +0,45, consumo +0,02 | colpo: veleno | danno +0,368, consumo +0,044 |
| Lame `contact_blades` | 0–1 | 10 | 540 | 7 | rara | bordo | danno +0,55, spine +0,3, peso +0,03 | colpo: taglio | accelerazione −0,017, agilità −0,01, danno +0,445, spine +0,271, velocità −0,013, consumo +0,028 |
| Chele `claw_pincers` | 0–4 | 10 | 640 | 7 | rara | bordo | danno +0,75, peso +0,03 | colpo: taglio | accelerazione −0,017, agilità −0,01, danno +0,594, velocità −0,013, consumo +0,028 |
| Organo elettrico `electro_organ` | 0–4 | 11 | 680 | 9 | epica | ovunque | consumo +0,05, danno +0,45 | abilità Scarica; colpo: scossa | danno +0,368, consumo +0,086 |
| Coda a mazza `tail_club` | 0–4 | 12 | 700 | 7 | rara | coda | danno +0,6, peso +0,05, spine +0,1 | colpo: frustata | accelerazione −0,028, agilità −0,017, danno +0,483, spine +0,109, velocità −0,022, consumo +0,028 |
| Corno a trivella `drill_horn` | 0–4 | 14 | 860 | 8 | rara | testa | danno +1, peso +0,04, agilità −0,04 | colpo: trafittura | accelerazione −0,023, agilità −0,059, danno +0,77, velocità −0,018, consumo +0,032 |
| Rostro `sword_bill` | 3–4 | 16 | 980 | 9 | epica | testa | danno +0,95, peso +0,03, consumo +0,03 | colpo: trafittura | accelerazione −0,017, agilità −0,01, danno +0,736, velocità −0,013, consumo +0,066 |
| Corona di tentacoli `tentacle_crown` | 0–4 | 17 | 1.100 | 9 | rara | bordo | danno +0,8, portata +0,2, rallentamento +0,12, consumo +0,04 | colpo: frustata | danno +0,63, portata +0,2, rallentamento +0,12, consumo +0,076 |
| Pinne a lama `blade_fins` | 2–4 | 18 | 1.300 | 8 | rara | bordo | danno +0,7, agilità +0,15, spine +0,12 | colpo: taglio | agilità +0,144, danno +0,557, spine +0,128, consumo +0,032 |
| Cellule tempesta `storm_cells` | 0–4 | 20 | 1.500 | 10 | epica | ovunque | danno +0,9, consumo +0,05 | colpo: scossa | danno +0,701, consumo +0,09 |

#### Difesa (14)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Spina corta `spike_short` | 0–4 | 1 | 140 | 3 | comune | bordo | spine +0,25, difesa +0,03 | — | difesa +0,038, spine +0,236, consumo +0,012 |
| Membrana spessa `membrane_thick` | 0 | 2 | 180 | 4 | comune | ovunque | vita +0,25, peso +0,03 | — | accelerazione −0,017, agilità −0,01, vita +0,222, velocità −0,013, consumo +0,016 |
| Placca `armor_plate` | 0–4 | 2 | 260 | 5 | comune | ovunque | difesa +0,22, peso +0,08, consumo +0,03 | — | accelerazione −0,045, agilità −0,027, difesa +0,229, velocità −0,036, consumo +0,05 |
| Scudetti ossei `scutes` | 1–4 | 3 | 300 | 5 | insolita | ovunque | difesa +0,26, peso +0,05, consumo +0,02 | — | accelerazione −0,028, agilità −0,017, difesa +0,261, velocità −0,022, consumo +0,04 |
| Scudo osseo `head_shield` | 2 | 4 | 280 | 6 | insolita | ovunque | difesa +0,34, peso +0,09, consumo +0,03 | — | accelerazione −0,051, agilità −0,03, difesa +0,316, velocità −0,04, consumo +0,054 |
| Aculei `spike_quill` | 0–4 | 4 | 330 | 5 | insolita | bordo | spine +0,55, peso +0,02 | — | accelerazione −0,011, agilità −0,007, spine +0,4, velocità −0,009, consumo +0,02 |
| Pelle spessa `hide_thick` | 0–4 | 4 | 340 | 5 | comune | ovunque | vita +0,35, difesa +0,08, peso +0,03 | — | accelerazione −0,017, agilità −0,01, difesa +0,096, vita +0,296, velocità −0,013, consumo +0,02 |
| Strato gelatinoso `gel_layer` | 0 | 5 | 300 | 5 | insolita | ovunque | resistenza +0,35, vita +0,12, velocità −0,05 | — | vita +0,113, resistenza +0,301, velocità −0,034, consumo +0,02 |
| Scaglie dure `scale_plates` | 1–4 | 5 | 380 | 6 | insolita | ovunque | difesa +0,3, peso +0,09, consumo +0,03 | — | accelerazione −0,051, agilità −0,03, difesa +0,289, velocità −0,04, consumo +0,054 |
| Bracci difensivi `guard_arms` | 0–1 | 6 | 340 | 5 | insolita | bordo | difesa +0,14, spine +0,15, agilità +0,05, danno +0,12 | colpo: frustata | agilità +0,051, danno +0,102, difesa +0,158, spine +0,156, consumo +0,02 |
| Guscio `shell_dome` | 0–1 | 9 | 620 | 9 | rara | ovunque | difesa +0,55, peso +0,2, consumo +0,05, agilità −0,15 | abilità Corazza | accelerazione −0,113, agilità −0,227, difesa +0,424, velocità −0,089, consumo +0,086 |
| Strato di grasso `blubber` | 2–4 | 13 | 900 | 7 | rara | ovunque | vita +0,6, resistenza +0,12, peso +0,05 | — | accelerazione −0,028, agilità −0,017, vita +0,453, resistenza +0,121, velocità −0,022, consumo +0,028 |
| Corazza di squame `fish_scales` | 3–4 | 14 | 820 | 8 | rara | ovunque | difesa +0,42, peso +0,07, consumo +0,03 | — | accelerazione −0,04, agilità −0,023, difesa +0,363, velocità −0,031, consumo +0,062 |
| Squame di cristallo `crystal_scales` | 2–4 | 24 | 1.800 | 10 | epica | ovunque | difesa +0,55, spine +0,15, peso +0,06 | — | accelerazione −0,034, agilità −0,02, difesa +0,424, spine +0,156, velocità −0,027, consumo +0,04 |

#### Sensi (9)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Antenna `antenna` | 0–1 | 1 | 110 | 2 | comune | bordo | sensibilità +0,25 | — | sensibilità +0,218, consumo +0,008 |
| Recettori `receptor` | 0 | 2 | 170 | 3 | comune | ovunque | sensibilità +0,3 | — | sensibilità +0,255, consumo +0,012 |
| Sensore di luce `light_sensor` | 0 | 3 | 200 | 3 | comune | ovunque | vista +0,12, visione al buio +0,3 | — | visione al buio +0,3, consumo +0,012, vista +0,085 |
| Barbigli `barbels` | 2–4 | 4 | 220 | 3 | comune | bordo | sensibilità +0,24, portata +0,06 | — | portata +0,06, sensibilità +0,211, consumo +0,012 |
| Tentacolo sensibile `feeler` | 0–4 | 4 | 230 | 3 | insolita | bordo | sensibilità +0,35, portata +0,15 | — | portata +0,15, sensibilità +0,29, consumo +0,012 |
| Organo vibratorio `vibration_organ` | 0–4 | 5 | 320 | 4 | insolita | ovunque | sensibilità +0,6 | — | sensibilità +0,438, consumo +0,016 |
| Anello sensore `proximity_ring` | 0 | 8 | 380 | 5 | rara | ovunque | sensibilità +0,7, campo visivo +0,4 | — | campo visivo +0,4, sensibilità +0,487, consumo +0,02 |
| Linea laterale `lateral_line` | 2–4 | 11 | 560 | 5 | insolita | ovunque | sensibilità +0,75, campo visivo +0,3 | — | campo visivo +0,3, sensibilità +0,509, consumo +0,02 |
| Organo sonar `sonar_organ` | 2–4 | 16 | 980 | 6 | rara | ovunque | sensibilità +1,1, vista +0,1 | — | sensibilità +0,635, consumo +0,024, vista +0,072 |

#### Metabolismo (12)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Opercolo `gill_cover` | 3–4 | 1 | 0 | 2 | comune | ovunque | energia +0,22, rigenerazione +0,18 | — | energia +0,178, rigenerazione +0,148, consumo +0,008 |
| Tasche branchiali `gill_pouches` | 2 | 1 | 0 | 2 | comune | ovunque | energia +0,2, rigenerazione +0,15 | — | energia +0,163, rigenerazione +0,125, consumo +0,008 |
| Fessure branchiali `gill_slits` | 1 | 1 | 0 | 2 | comune | ovunque | energia +0,18, rigenerazione +0,12 | — | energia +0,148, rigenerazione +0,102, consumo +0,008 |
| Vertebre `vertebrae` | 2 | 1 | 0 | 2 | comune | ovunque | velocità +0,12, stabilità +0,24 | — | velocità +0,073, stabilità +0,24, consumo +0,008 |
| Corda dorsale `notochord` | 1 | 2 | 160 | 3 | comune | ovunque | velocità +0,12, stabilità +0,2 | — | velocità +0,073, stabilità +0,2, consumo +0,012 |
| Vacuolo energetico `energy_vacuole` | 0 | 3 | 240 | 4 | comune | ovunque | energia +0,4 | — | energia +0,297, consumo +0,016 |
| Mitocondri `mitochondria` | 0 | 6 | 360 | 5 | insolita | ovunque | rigenerazione +0,45, metabolismo +0,2 | — | rigenerazione +0,326, consumo −0,175 |
| Pelle a impulsi `camo_skin` | 0–4 | 7 | 480 | 6 | rara | ovunque | accelerazione +0,28, agilità +0,18, consumo +0,03 | abilità Slancio | accelerazione +0,209, agilità +0,17, consumo +0,054 |
| Branchie `gill_arches` | 2–4 | 9 | 460 | 5 | insolita | ovunque | rigenerazione +0,4, energia +0,3 | — | energia +0,233, rigenerazione +0,297, consumo +0,02 |
| Simbionte `symbiont_pod` | 0 | 9 | 480 | 6 | rara | ovunque | supporto +0,5 | abilità Rigenerazione | supporto +0,339, consumo +0,024 |
| Vescica natatoria `swim_bladder` | 3–4 | 10 | 540 | 5 | insolita | ovunque | metabolismo +0,25, energia +0,3, stabilità +0,2 | — | energia +0,233, stabilità +0,2, consumo −0,208 |
| Doppio cuore `double_heart` | 0–4 | 11 | 760 | 6 | rara | ovunque | vita +0,3, rigenerazione +0,35, energia +0,2 | — | energia +0,163, vita +0,26, rigenerazione +0,266, consumo +0,024 |

#### Decorazioni (14)

| Parte | Mondi | Livello | DNA | Compl. | Rarità | Zona | Valori grezzi | Altro | Effetto di una copia |
|---|---|---|---|---|---|---|---|---|---|
| Macchie `spots` | 0–4 | 1 | 40 | 0 | comune | ovunque | — | solo aspetto | — |
| Fascia `stripe_band` | 0–4 | 1 | 40 | 0 | comune | ovunque | — | solo aspetto | — |
| Noduli `nodules` | 0 | 1 | 50 | 0 | comune | ovunque | — | solo aspetto | — |
| Anelli `ring_deco` | 0 | 1 | 50 | 0 | comune | ovunque | — | solo aspetto | — |
| Cresta `crest` | 1–4 | 1 | 60 | 0 | comune | ovunque | — | solo aspetto | — |
| Cornetti `horn_deco` | 0–4 | 1 | 60 | 0 | comune | bordo | — | solo aspetto | — |
| Filamenti `filaments` | 0 | 1 | 70 | 0 | comune | bordo | — | solo aspetto | — |
| Tentacoli decorativi `tentacle_deco` | 0–1 | 2 | 90 | 0 | comune | bordo | — | solo aspetto | — |
| Fascia dorsale `dorsal_stripe` | 3–4 | 3 | 90 | 0 | comune | ovunque | — | solo aspetto | — |
| Velo `veil` | 0 | 3 | 120 | 0 | insolita | bordo | — | solo aspetto | — |
| Fotofori `photophores` | 0–4 | 4 | 140 | 0 | insolita | ovunque | — | solo aspetto | — |
| Esca luminosa `lure_light` | 0–4 | 5 | 180 | 0 | rara | bordo | — | solo aspetto | — |
| Piuma di vetro `glass_plume` | 0–1 | 6 | 160 | 0 | rara | coda | — | solo aspetto | — |
| Vela dorsale `sail_crest` | 3–4 | 9 | 220 | 0 | rara | ovunque | — | solo aspetto | — |

### 4.9 Abilità associate alle parti

Al massimo **3 abilità** per creatura, nell'ordine in cui le parti compaiono nel blueprint. I valori sono nella sezione 8.7.

| Abilità | Parti che la danno |
|---|---|
| Attacco | sempre presente (attacco) |
| Getto | Sifone a getto (`jet_siphon`), Pinna a getto (`fin_turbo`) |
| Corazza | Guscio (`shell_dome`) |
| Slancio | Pelle a impulsi (`camo_skin`) |
| Presa | Tentacolo prensile (`grasper`) |
| Scarica | Organo elettrico (`electro_organ`) |
| Nube | Ghiandola a nube (`emission_gland`) |
| Rigenerazione | Simbionte (`symbiont_pod`) |

### 4.10 Specializzazioni biologiche esistenti

`specializations` in `data/balance.json`; campo `spec` del blueprint; oggetto d'inventario `spec:<id>`. Si compra una volta, poi si cambia liberamente nell'editor. **Una attiva alla volta.** Bot e animali hanno sempre "nessuna".

| Specializzazione | Chiave | Livello | DNA | Effetti esatti | Descrizione nel gioco |
|---|---|---|---|---|---|
| Nessuna | `none` | 1 | 0 | nessuno | Nessun vantaggio e nessuno svantaggio. |
| Filtratore | `filter` | 3 | 250 | raggio della bocca ×1,9, resa piante ×1,1, danno ×0,8 | Raccoglie il cibo da più lontano, ma fa meno danno. |
| Detritivoro | `detritivore` | 3 | 250 | resa detriti ×2,4, resistenza +0,12, resa piante ×0,85 | Rende molto dai detriti e resiste all'ambiente. |
| Parassita | `parasite` | 8 | 450 | cura dal danno +0,55, danno ×0,9, vita ×0,88 | I tuoi attacchi ti curano, ma hai meno vita. |
| Simbiotico | `symbiotic` | 6 | 400 | cura agli alleati al secondo 0,012, supporto +0,25, danno ×0,85 | Cura lentamente gli alleati vicini, ma fa meno danno. |
| Fotosintetico | `photosynthetic` | 5 | 350 | energia per luce al secondo 2,6, massa per luce 0,055, velocità ×0,92 | Ottieni energia e massa dalla luce, ma sei più lento. |
| Termotrofo | `thermotroph` | 10 | 500 | energia per calore al secondo 5, massa per calore 0,12, resistenza +0,2 | Cresci vicino alle bocche idrotermali. |

Effetto reale misurato sul corpo iniziale e durante 10 minuti di immobilità senza cibo (calcolato):

| Specializzazione | Mondo | Razza | Luce / calore | Massa simulata prima → dopo | Energia finale |
|---|---|---|---|---|---|
| Fotosintetico | Goccia | Erbivoro | 1 / 0 | 10 → 106,3 | 100% |
| Fotosintetico | Goccia | Carnivoro | 1 / 0 | 10 → 40,7 | 100% |
| Fotosintetico | Goccia | Erbivoro | 1 / 0 | 200 → 254,8 | 100% |
| Fotosintetico | Goccia | Carnivoro | 1 / 0 | 200 → 214,3 | 100% |
| Fotosintetico | Acque basse | Erbivoro | 1 / 0 | 100 → 157,5 | 100% |
| Fotosintetico | Acque basse | Carnivoro | 1 / 0 | 100 → 117,5 | 100% |
| Fotosintetico | Costa | Erbivoro | 0,78 / 0 | 139 → 154,3 | 100% |
| Fotosintetico | Costa | Carnivoro | 0,78 / 0 | 139 → 143 | 100% |
| Fotosintetico | Barriera | Erbivoro | 1 / 0 | 139 → 146,5 | 100% |
| Fotosintetico | Barriera | Carnivoro | 1 / 0 | 139 → 140,9 | 100% |
| Fotosintetico | Oceano | Erbivoro | 0,9 / 0 | 330 → 334,7 | 100% |
| Fotosintetico | Oceano | Carnivoro | 0,9 / 0 | 330 → 331,2 | 100% |
| Nessuna | Goccia | Erbivoro | 1 / 0 | 10 → 10 | 35% |
| Nessuna | Goccia | Carnivoro | 1 / 0 | 10 → 10 | 35% |
| Termotrofo | Goccia | Erbivoro | 0,4 / 1 | 100 → 293 | 100% |
| Termotrofo | Goccia | Carnivoro | 0,4 / 1 | 100 → 157,8 | 100% |

Osservazioni:

- La **fotosintesi** è l'unica crescita passiva. Dà energia sufficiente a non restare mai a secco. In punti è rilevante solo per chi è appena nato nella Goccia: +96 per un erbivoro in 10 minuti fermo; poi l'appetito e il `gain` dei mondi la rendono trascurabile.
- La luce usata è quella **del bioma**, non del punto: ombra di rocce, alghe e altri corpi non conta.
- Il **termotrofo** ha senso solo nella Goccia: `_environment` cerca il calore solo nel bioma `volcanic`, che esiste solo lì.
- Il **detritivoro** apre i detriti anche a carnivori ed erbivori (0,36 e 0,48), ma quelle quantità restano basse rispetto alla loro dieta normale.

### 4.11 Modifiche anatomiche durante la partita

| Passo | Regola |
|---|---|
| Dove | Camera Evolutiva: raggio 190 u, 2,5 s fermi dentro, mai nei primi 8 s dopo uno scontro |
| Interruzione | Un colpo subìto o l'uscita dalla camera |
| Dentro | Intoccabili, vita che risale del 4% al secondo |
| Cosa si può fare | Comprare potenziamenti o aprire l'editor |
| Costo | Solo le parti non possedute |
| Effetto | Statistiche ricalcolate, vita limitata al nuovo massimo, ricariche e ferite azzerate, +40 XP |
| Uscita | 2 s di protezione |

### 4.12 Persistenza

| Dato | Dove |
|---|---|
| Profilo del dispositivo | `user://local_profile.json` (`LocalAccount`) con salvataggio e copia di riserva |
| Creature | `d.creatures`, una per mondo e per stirpe |
| Parti possedute | `d.owned` |
| Potenziamenti | `d.upgrades` {ramo: grado}, dell'account |
| Razze | `d.races` {stirpe: razza} |
| Statistiche e cammino | `d.stats` |
| Copia in rete | Supabase, per chi ha un account |
| Server dedicato | SQLite: `accounts`, `inventory`, `creatures`, `creature_versions` (ultime 20), `stats`, `ledger` |

### 4.13 Quali dati si possono aggiungere senza rompere il sistema

| Obiettivo | Dove metterlo | Attenzione |
|---|---|---|
| Carattere legato a **questa forma** (come `spec`) | Nuovo campo del blueprint | Va aggiunto in `Blueprint.sanitize` (altrimenti sparisce), in `migrate`, in `validateBlueprint` di `backend/src/rules.js`, e in `required_items` se si compra |
| Carattere **permanente dell'essere** | Dizionario per `line`, come `races` | Sopravvive ai cambi di corpo e di mondo; è la scelta naturale per un percorso genetico |
| Carattere **permanente dell'account** | Dizionario come `upgrades` | Vale per tutti e tre gli esseri |
| Effetto numerico | Funzione tipo `Upgrades.apply(stats, …)`, chiamata in `SimCreature.set_blueprint` e in `GameClient._apply_info` | Deve dare lo stesso risultato su client e server |
| Nuova parte | Riga in `data/parts.json` + testi + forma in `CreatureMeshBuilder` se nuova | Nessun cambio di rete |
| Nuova specializzazione con statistiche esistenti | Solo dati e testi (filtro, resistenza, danno, velocità, vita, supporto, risucchio, cibo) | Il codice legge già queste chiavi |

Schema 3 è l'unico accettato: `migrate` aggiorna i vecchi, il backend rifiuta `v` diverso da 3. Aggiungere un campo con valore predefinito evita di alzare lo schema; toglierne o reinterpretarne uno lo richiede.

---

## 5. Crescita, massa e progressione

### 5.1 Formula della crescita dal cibo

```
quantità   = cibo.mass × food_worth(3) × valore(1) × eff × meal × (2 se punti doppi)

Δm (giocatore) = quantità × graze × appetito(m) × crescita_razza × gain × swell(m)
                 ─────────────────────────────────────────────────────────────────
                              1 + min(m, endless) / 700

appetito(m) = min( (start / m)^slow , 1 )
swell(m)    = (m / 330)^0,2   solo nell'Oceano e sopra 330;  altrimenti 1
meal        = potenziamento Bocca
```

`graze`, `gain`, `slow`, `start`, `endless` vengono dal mondo (tabella 2.1). Per i **bot** e gli animali non si applicano `graze`, `appetito` e `crescita_razza`; oltre il loro limite la crescita è moltiplicata per 0,12. File: `SimWorld._consume`, `add_mass`, `appetite`, `swell`.

**Esempio completo.** Erbivoro, Goccia, `m` = 10, mangia un'alga (massa 0,55):

```
quantità = 0,55 × 3 × 1 × 1,3 = 2,145
appetito = (10/10)^0,25 = 1
Δm = 2,145 × 2 × 1 × 2 × 0,6 × 1 / (1 + 10/700) = 5,08   →   da 10 a 15,1
```

La stessa alga a `m` = 300: appetito 0,427, divisore 1,429 → Δm = 1,54.

### 5.2 Crescita da prede, resti e premi

| Fonte | Formula | Note |
|---|---|---|
| Giocatore divorato o ucciso in un colpo | `Δm = m_preda` (×2 con punti doppi) | Nessuno sconto, nessun effetto della razza, nessun appetito |
| Bot o animale divorato o ucciso in un colpo | `Δm = min(m_preda × feed × appetito × meal, 12% di m) × crescita_razza` | |
| Preda uccisa in più colpi | Lascia resti pari al 22% della sua massa, in 2–16 pezzi | Li mangia chiunque possa |
| Premio di eventi | `Δm = min(m, endless) × swell × 0,09 × porzioni × prize × max(appetito; 0,25) × crescita_razza` | |
| Fotosintesi | `0,11 × luce` al secondo, passato per la formula 5.1 | |
| Calore | `0,36 × calore` al secondo, come sopra | |
| Preda divorata da bot o animali | `min(0,22 × m_preda × clamp(carne; 0,45; 1,4), meal_max × m)` | |

Uccidere in un colpo solo conta come divorare soltanto per chi mangia carne.

### 5.3 Massa, dimensione, collisioni

```
raggio(m)  = 17 × ( min(m, 38.000) / 10 )^0,4
scala_corpo = √( π × raggio² / area_disegnata )
```

- Raddoppiare la massa aumenta il raggio del 32%.
- I cerchi di collisione sono quelli del corpo disegnato, con la stessa `scala_corpo`: ciò che si vede è ciò che si tocca.
- Rocce e bordo usano `raggio × 0,72`; la bocca raccoglie entro `raggio × 0,5 × filtro × (1 + 0,6·portata) + 9` più il raggio del cibo.
- Sopra 38.000 simulata (9,5 milioni di punti nell'Oceano) il corpo **non cresce più**, i punti sì.

### 5.4 Massa, vita e attacco

```
forza(m)   = √( max(m × scale, 1) / 10 )
vita_max   = 10 × forza × vita_corpo × potenziamento Vita
attacco    = danno_corpo × forza × potenziamento Attacco   (bot ×0,5, animali ×0,45, guardiano ×0,8)
```

Vita e attacco crescono allo stesso modo: tra pari taglia il numero di colpi necessari resta costante a ogni grandezza.

### 5.5 Massa, velocità, agilità, consumo

```
heft(m) = m                                  fino a 1.200
        = 1.200 × (m / 1.200)^0,2            oltre
velocità  = 186 × velocità_corpo / (heft/10)^0,105 × pace × clamp((m/start)^stride; 0,35; 4)
sterzata  = 7,6 × agilità / (heft/10)^0,16        (radianti al secondo)
consumo/s = (0,32 + 0,013 × heft^0,72) × consumo_corpo
```

La penalità di massa (`^0,105`) è più debole del bonus dello stadio (`stride` 0,3 dal secondo mondo): **chi cresce va più veloce**.

### 5.6 Tabella numerica completa

Corpo onnivoro proposto dal gioco per ogni mondo, nessun potenziamento (calcolato). "Boccone" = massa simulata guadagnata con un alimento di massa 1.

| Mondo | m | M (punti) | Specie | Grandezza | Raggio | Vita | Attacco | Velocità | Sterzata | Consumo/s | Mezza visuale | Boccone erb. / onn. / carn. |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Goccia | 10 | 10 | Protobatterio | 0,1 µm | 17 | 11,2 | 1,13 | 151 | 6,35 | 0,41 | 574 | 9,23 / 3,19 / 2,31 |
| Goccia | 20 | 20 | Batterio | 0,6 µm | 22,4 | 15,8 | 1,59 | 150 | 5,68 | 0,46 | 659 | 7,65 / 2,65 / 1,91 |
| Goccia | 50 | 50 | Flagellato | 5,6 µm | 32,4 | 24,9 | 2,52 | 150 | 4,91 | 0,57 | 792 | 5,84 / 2,02 / 1,46 |
| Goccia | 100 | 100 | Diatomea | 32 µm | 42,7 | 35,3 | 3,56 | 149 | 4,39 | 0,72 | 910 | 4,61 / 1,59 / 1,15 |
| Goccia | 200 | 200 | Grande ciliato | 181 µm | 56,3 | 49,9 | 5,04 | 149 | 3,93 | 0,96 | 1.045 | 3,44 / 1,19 / 0,86 |
| Goccia | 300 | 300 | Larva | 500 µm | 66,3 | 61,1 | 6,17 | 148 | 3,68 | 1,18 | 1.133 | 2,8 / 0,97 / 0,7 |
| Goccia | 330 | 330 | Larva | 583 µm | 68,8 | 64,1 | 6,47 | 148 | 3,63 | 1,24 | 1.155 | 2,65 / 0,92 / 0,66 |
| Acque basse | 100 | 300 | Larva | 500 µm | 42,7 | 58,7 | 6,17 | 124 | 5,05 | 0,74 | 730 | 13,62 / 4,71 / 3,4 |
| Acque basse | 200 | 600 | Copepode | 1,5 mm | 56,3 | 83,1 | 8,72 | 142 | 4,52 | 1 | 937 | 6,05 / 2,09 / 1,51 |
| Acque basse | 500 | 1.500 | Anfiosso | 6,6 mm | 81,3 | 131,4 | 13,79 | 169 | 3,91 | 1,6 | 1.303 | 1,82 / 0,63 / 0,45 |
| Acque basse | 833 | 2.500 | Protopesce | 1,5 cm | 99,7 | 169,6 | 17,8 | 187 | 3,6 | 2,16 | 1.566 | 0,85 / 0,3 / 0,21 |
| Costa | 139 | 2.502 | Protopesce | 1,5 cm | 48,7 | 170,6 | 17,81 | 128 | 5,07 | 0,86 | 765 | 22,14 / 7,66 / 5,53 |
| Costa | 278 | 5.004 | Ostracoderma | 4,2 cm | 64,3 | 241,2 | 25,19 | 146 | 4,53 | 1,18 | 982 | 9,5 / 3,29 / 2,37 |
| Costa | 556 | 10.000 | Avannotto | 12 cm | 84,8 | 341 | 35,61 | 167 | 4,06 | 1,72 | 1.260 | 3,7 / 1,28 / 0,93 |
| Costa | 695 | 12.510 | Sardina | 18 cm | 92,7 | 381,4 | 39,83 | 175 | 3,92 | 1,96 | 1.365 | 2,66 / 0,92 / 0,67 |
| Barriera | 139 | 10.008 | Avannotto | 12 cm | 48,7 | 338,3 | 35,62 | 127 | 5,47 | 0,87 | 723 | 32,8 / 11,35 / 8,2 |
| Barriera | 278 | 20.016 | Orata | 43 cm | 64,3 | 478,4 | 50,38 | 146 | 4,9 | 1,2 | 928 | 14,07 / 4,87 / 3,52 |
| Barriera | 486 | 35.000 | Tonno | 1,2 m | 80,4 | 632,6 | 66,62 | 162 | 4,48 | 1,61 | 1.135 | 6,63 / 2,3 / 1,66 |
| Barriera | 695 | 50.040 | Pesce spada | 1,7 m | 92,7 | 756,4 | 79,65 | 174 | 4,23 | 1,98 | 1.291 | 3,95 / 1,37 / 0,99 |
| Oceano | 140 | 35.000 | Tonno | 1,2 m | 48,9 | 628,5 | 66,62 | 152 | 6,19 | 0,9 | 689 | 146,25 / 50,62 / 36,56 |
| Oceano | 330 | 82.500 | Delfino | 2,8 m | 68,8 | 964,9 | 102,27 | 180 | 5,4 | 1,35 | 938 | 77,69 / 26,89 / 19,42 |
| Oceano | 1.000 | 250.000 | Orca | 6,5 m | 107,3 | 1.680 | 178,04 | 223 | 4,52 | 2,55 | 1.398 | 55,71 / 19,28 / 13,93 |
| Oceano | 4.000 | 1.000.000 | Mosasauro | 12 m | 186,8 | 3.359 | 356,08 | 324 | 4,22 | 3,33 | 2.303 | 36,75 / 12,72 / 9,19 |
| Oceano | 12.000 | 3.000.000 | Megalodonte | 17 m | 289,8 | 5.818 | 616,74 | 440 | 4,08 | 3,84 | 2.343 | 26,43 / 9,15 / 6,61 |
| Oceano | 38.000 | 9.500.000 | Balenottera comune | 25 m | 459,6 | 10.354 | 1.097 | 452 | 3,93 | 4,46 | 2.343 | 18,71 / 6,47 / 4,68 |
| Oceano | 200.000 | 50.000.000 | Leviatano | 28 m | 459,6 | 23.754 | 2.518 | 436 | 3,73 | 5,57 | 2.343 | 11,37 / 3,93 / 2,84 |
| Oceano | 1.000.000 | 250.000.000 | Signore dell'oceano | 30 m | 459,6 | 53.115 | 5.630 | 422 | 3,54 | 6,92 | 2.343 | 7,01 / 2,43 / 1,75 |

### 5.7 Energia, fame, metabolismo

Regole (`SimWorld._vitals`, `step_motion`):

| Voce | Valore |
|---|---|
| Energia massima | 100 × energia_corpo × potenziamento |
| Riserva metabolica | Sotto il 35% e senza scattare risale di `2,5 × rigenerazione` al secondo |
| Scatto | −15 × consumo_corpo al secondo; serve più di 12 per iniziare, si ferma a 2 |
| Attacco | −5 semplice, −9 potente |
| Guarigione | Dopo 5 s senza scontri: 1,6% × rigenerazione della vita al secondo, costa 0,6 energia al secondo |
| Energia a zero | −2,2% della vita massima al secondo |
| Regioni ostili | `hazard × (1 − resistenza) × 0,5` energia al secondo, solo giocatori |

Fame misurata facendo vivere un onnivoro senza mangiare (calcolato; fermo, in nuoto continuo, in scatto continuo; 10 minuti al massimo):

| Mondo | m | Attività | Velocità misurata | Energia alla fine | Sotto il 35% dopo | Energia a zero dopo | Morte dopo |
|---|---|---|---|---|---|---|---|
| Goccia | 10 | fermo | 0 | 35 | mai | mai | mai |
| Goccia | 10 | nuoto | 176 | 35 | mai | mai | mai |
| Goccia | 10 | scatto continuo | 263 | 5 | 4 s | mai | mai |
| Goccia | 100 | fermo | 0 | 35 | mai | mai | mai |
| Goccia | 100 | nuoto | 175 | 35 | mai | mai | mai |
| Goccia | 100 | scatto continuo | 262 | 10 | 4 s | mai | mai |
| Goccia | 300 | fermo | 0 | 35 | mai | mai | mai |
| Goccia | 300 | nuoto | 174 | 35 | mai | mai | mai |
| Goccia | 300 | scatto continuo | 261 | 9 | 4 s | mai | mai |
| Acque basse | 100 | fermo | 0 | 40 | mai | mai | mai |
| Acque basse | 100 | nuoto | 128 | 40 | mai | mai | mai |
| Acque basse | 100 | scatto continuo | 206 | 2 | 4 s | mai | mai |
| Acque basse | 833 | fermo | 0 | 40 | mai | mai | mai |
| Acque basse | 833 | nuoto | 192 | 40 | mai | mai | mai |
| Acque basse | 833 | scatto continuo | 310 | 4 | 4 s | mai | mai |
| Costa | 555 | fermo | 0 | 41 | mai | mai | mai |
| Costa | 555 | nuoto | 167 | 41 | mai | mai | mai |
| Costa | 555 | scatto continuo | 267 | 5 | 4 s | mai | mai |
| Barriera | 486 | fermo | 0 | 41 | mai | mai | mai |
| Barriera | 486 | nuoto | 166 | 41 | mai | mai | mai |
| Barriera | 486 | scatto continuo | 272 | 12 | 4 s | mai | mai |
| Oceano | 330 | fermo | 0 | 41 | mai | mai | mai |
| Oceano | 330 | nuoto | 181 | 41 | mai | mai | mai |
| Oceano | 330 | scatto continuo | 289 | 5 | 4 s | mai | mai |
| Oceano | 1.000 | fermo | 0 | 41 | mai | mai | mai |
| Oceano | 1.000 | nuoto | 223 | 41 | mai | mai | mai |
| Oceano | 1.000 | scatto continuo | 358 | 11 | 4 s | mai | mai |
| Oceano | 2.000 | fermo | 0 | 0 | 25 s | 257 s | 302 s |
| Oceano | 2.000 | nuoto | 265 | 0 | 25 s | 257 s | 302 s |
| Oceano | 2.000 | scatto continuo | 428 | 0 | 4 s | 12 s | 58 s |
| Oceano | 12.000 | fermo | 0 | 0 | 20 s | 63 s | 108 s |
| Oceano | 12.000 | nuoto | 436 | 0 | 20 s | 63 s | 108 s |
| Oceano | 12.000 | scatto continuo | 707 | 0 | 4 s | 7 s | 53 s |
| Oceano | 38.000 | fermo | 0 | 0 | 17 s | 43 s | 88 s |
| Oceano | 38.000 | nuoto | 448 | 0 | 17 s | 43 s | 88 s |
| Oceano | 38.000 | scatto continuo | 727 | 0 | 3 s | 6 s | 52 s |

Conseguenze:

- Fino a circa 1.000 di massa simulata **non mangiare non ha alcuna conseguenza**: l'energia si assesta tra il 35 e il 41%. Nuotare non costa più che stare fermi.
- Il limite oltre il quale il consumo supera la riserva è circa **2.940** simulata per l'erbivoro (735.000 punti), **1.240** per l'onnivoro (310.000), **1.140** per il carnivoro (285.000), con il corpo proposto per l'Oceano.
- Sopra quel limite fermarsi uccide: 5 minuti a 2.000 simulata, meno di 2 minuti a 12.000.
- Uno scatto continuo da energia piena dura circa **6 secondi** a ogni taglia.

### 5.8 Perdita di massa e inattività

| Causa | Effetto |
|---|---|
| Decadimento | `(m − decay) × 0,0014` al secondo oltre la soglia del mondo (330 / 900 / 1.300 / 1.300 / nessuno) |
| Morte | Resta la quota `keep` di ciò che si era guadagnato |
| Fame, scatti, attacchi, ferite | Non tolgono massa |
| 45 s senza attività | Si fermano DNA e XP di sopravvivenza |
| 75 s senza attività | Si ferma il bonus del party |
| Espulsione per inattività | **ASSENTE** |

### 5.9 Esperienza, livelli, potenziamenti

```
XP per passare dal livello L al successivo = arrotonda( 80 × L^1,55 )        massimo 1.000
DNA al passaggio di livello                = 40 + 7 × L
costo del grado n di un potenziamento      = arrotonda( 6 × n × 1,02^(n−1) )
grado massimo                              = livello dell'account
```

Livelli:

| Livello | XP per il successivo | XP totali | DNA al passaggio | Complessità massima | Decorazioni |
|---|---|---|---|---|---|
| 1 | 80 | 0 | 47 | 22 | 12 |
| 2 | 234 | 80 | 54 | 23 | 12 |
| 3 | 439 | 314 | 61 | 24 | 12 |
| 5 | 969 | 1.439 | 75 | 26 | 13 |
| 10 | 2.839 | 9.747 | 110 | 31 | 14 |
| 20 | 8.312 | 61.084 | 180 | 42 | 16 |
| 30 | 15.582 | 175.593 | 250 | 53 | 19 |
| 50 | 34.395 | 657.299 | 390 | 75 | 24 |
| 100 | 100.714 | 3.899.345 | 740 | 120 | 32 |
| 200 | 294.908 | 22.982.773 | 1.440 | 120 | 32 |
| 500 | 1.220.376 | 238.679.448 | 3.540 | 120 | 32 |
| 999 | 3.567.931 | 1.396.006.091 | 7.033 | 120 | 32 |

Potenziamenti (moltiplicatori totali al grado indicato):

| Grado | Costo del grado | Costo totale | Attacco | Vita | Corazza | Velocità | Vista | Bocca | Energia |
|---|---|---|---|---|---|---|---|---|---|
| 0 | 0 | 0 | ×1 | ×1 | ×1 | ×1 | ×1 | ×1 | ×1 |
| 1 | 6 | 6 | ×1,02 | ×1,02 | ×1,01 | ×1,008 | ×1,017 | ×1,014 | ×1,016 |
| 5 | 32 | 94 | ×1,1 | ×1,1 | ×1,05 | ×1,036 | ×1,078 | ×1,062 | ×1,071 |
| 10 | 72 | 371 | ×1,2 | ×1,2 | ×1,1 | ×1,065 | ×1,142 | ×1,114 | ×1,13 |
| 20 | 175 | 1.626 | ×1,4 | ×1,4 | ×1,2 | ×1,111 | ×1,243 | ×1,194 | ×1,222 |
| 50 | 792 | 15.001 | ×2 | ×2 | ×1,5 | ×1,2 | ×1,438 | ×1,351 | ×1,401 |
| 100 | 4.262 | 123.671 | ×3 | ×3 | ×2 | ×1,287 | ×1,627 | ×1,502 | ×1,573 |
| 200 | 61.747 | 2.376.826 | ×5 | ×5 | ×3 | ×1,384 | ×1,839 | ×1,671 | ×1,767 |
| 500 | 58.695.792 | 2.694.151.840 | ×11 | ×11 | ×6 | ×1,521 | ×2,14 | ×1,912 | ×2,043 |
| 1.000 | 2.342.733.245.048 | 113.505.425.737.572 | ×21 | ×21 | ×11 | ×1,629 | ×2,376 | ×2,101 | ×2,258 |

| Ramo | Curva | Che cosa moltiplica |
|---|---|---|
| Attacco | lineare +2% | Danno |
| Vita | lineare +2% | Vita massima |
| Corazza | lineare +1% | Divide ogni danno subìto |
| Velocità | `1 + 0,16·ln(1 + n/20)` | Velocità, accelerazione; agilità con la radice |
| Vista | `1 + 0,35·ln(1 + n/20)` | Campo visivo e sensi |
| Bocca | `1 + 0,28·ln(1 + n/20)` | Resa di ogni boccone |
| Energia | `1 + 0,32·ln(1 + n/20)` | Riserva e rigenerazione |

Si comprano solo dentro una Camera Evolutiva, valgono per tutti gli esseri dell'account e in tutti i mondi. Gli abitanti dei mondi hanno gradi fissi 0 / 6 / 14 / 24 / 36 in attacco e vita, metà in corazza.

Anche ogni creatura ha un livello proprio (massimo 50, riceve il 60% dell'esperienza), oggi solo informativo.

### 5.10 Fonti di esperienza

| Evento | XP |
|---|---|
| Alimento | `xp × 3` |
| Uccisione | `8 + 22 × min(√rapporto; 2,5)` |
| Animale divorato | 3 |
| Regione nuova | 60 |
| Luogo scoperto | 15 |
| Partecipazione a un evento | 30 |
| Evoluzione in camera | 40 |
| Passaggio di mondo | 500 |
| Nuovo grado di specie | `2 + 0,2 × grado` |
| Sopravvivenza attiva | 12 al minuto |
| Bonus party | +10 / 15 / 20 / 25% con 2 / 3 / 4 / 5 vicini |

### 5.11 Specie e gradi

52 specie con 5 gradi ciascuna, assegnate solo dai punti mostrati (`mass/tiers`). Sono **un titolo**, non cambiano le regole. Oltre l'ultima, ogni raddoppio vale altri 5 gradi.

| # | Specie | Da (punti) | # | Specie | Da (punti) |
|---|---|---|---|---|---|
| 1 | Protobatterio | 0 | 27 | Orata | 19.000 |
| 2 | Microbo | 14 | 28 | Spigola | 23.500 |
| 3 | Batterio | 20 | 29 | Barracuda | 29.000 |
| 4 | Cianobatterio | 28 | 30 | Tonno | 35.000 |
| 5 | Flagellato | 40 | 31 | Pesce spada | 46.000 |
| 6 | Ameba | 60 | 32 | Squalo mako | 60.000 |
| 7 | Diatomea | 85 | 33 | Delfino | 78.000 |
| 8 | Paramecio | 120 | 34 | Squalo tigre | 100.000 |
| 9 | Grande ciliato | 165 | 35 | Manta gigante | 135.000 |
| 10 | Rotifero | 220 | 36 | Squalo bianco | 180.000 |
| 11 | Larva | 300 | 37 | Orca | 250.000 |
| 12 | Pulce d'acqua | 420 | 38 | Plesiosauro | 340.000 |
| 13 | Copepode | 580 | 39 | Dunkleosteo | 460.000 |
| 14 | Planaria | 800 | 40 | Squalo balena | 640.000 |
| 15 | Girino | 1.100 | 41 | Mosasauro | 900.000 |
| 16 | Anfiosso | 1.500 | 42 | Megattera | 1.250.000 |
| 17 | Conodonte | 2.000 | 43 | Pliosauro | 1.700.000 |
| 18 | Protopesce | 2.500 | 44 | Megalodonte | 2.300.000 |
| 19 | Pikaia | 3.200 | 45 | Capodoglio | 3.200.000 |
| 20 | Agnato | 4.000 | 46 | Shonisauro | 4.500.000 |
| 21 | Ostracoderma | 5.000 | 47 | Balenottera comune | 6.500.000 |
| 22 | Acantodo | 6.300 | 48 | Balenottera azzurra | 10.000.000 |
| 23 | Placoderma | 8.000 | 49 | Ittiotitano | 16.000.000 |
| 24 | Avannotto | 10.000 | 50 | Leviatano | 30.000.000 |
| 25 | Sardina | 12.500 | 51 | Kraken | 60.000.000 |
| 26 | Triglia | 15.500 | 52 | Signore dell'oceano | 120.000.000 |

### 5.12 Limiti di crescita

| Limite | Valore |
|---|---|
| Massa mostrata | Nessun tetto nell'Oceano; negli altri mondi rallenta e decade |
| Dimensione visiva | 38.000 simulata |
| Forza | Nessun tetto, cresce con la radice |
| Inquadratura | Fino a `zoom` 2,6 volte (3,4 nell'Oceano) |
| Bot | `bot_max` del mondo × rarità; oltre, crescita ×0,12 |
| Rete | Massa codificata in scala logaritmica fino a 10^12 circa |

---

## 6. Alimentazione ed ecosistema

File: `scripts/gameplay/sim/pastures.gd` (dove e quando nasce il cibo), `food_field.gd` (magazzino a celle), `sim_world.gd` (raccolta), `data/foods.json`, `data/biomes.json`.

### 6.1 Inventario completo degli alimenti

Valori di tabella; **in partita massa, energia, DNA ed esperienza si moltiplicano per 3** (`mass/food_worth`). Quota = probabilità nella chiazza, per regione; dove una regione appartiene a più mondi vale in tutti.

| Alimento | Tipo | Massa | Energia | DNA | XP | Raggio | Raro | Regioni e quota | Altre fonti |
|---|---|---|---|---|---|---|---|---|---|
| Alga `algae` | plant | 0,55 | 5 | 1,35 | 1 | 7 | no | Acque luminose 32%, Foresta di alghe 44%, Distesa di sedimenti 8%, Barriera corallina 20% | eventi: Fioritura di alghe, Pioggia di calamite, Banchetto, Abbuffata |
| Plancton `plankton` | plant | 0,38 | 4 | 1,35 | 1 | 5 | no | Acque luminose 24%, Foresta di alghe 8%, Abisso 12%, Barriera corallina 26%, Bosco di gorgonie 8% | eventi: Gorgo |
| Spora `spore` | plant | 0,9 | 8 | 2,7 | 2 | 9 | no | Acque luminose 8%, Foresta di alghe 18%, Barriera corallina 8% | — |
| Detriti `detritus` | detritus | 0,6 | 5 | 1,35 | 1 | 8 | no | Acque luminose 3%, Foresta di alghe 6%, Distesa di sedimenti 40%, Bocche idrotermali 12%, Abisso 34%, Laguna di sabbia 8%, Radici di mangrovia 20%, Scarpata profonda 14%, Estuario 18% | — |
| Resti organici `remains` | meat | 1,6 | 11 | 2,7 | 3 | 10 | no | Distesa di sedimenti 5%, Bocche idrotermali 10%, Abisso 20%, Barriera corallina 5% | eventi: Banchetto, Carcassa di balena, Abbuffata; organismi morti (Goccia) |
| Minerale `mineral` | mineral | 0,5 | 16 | 2,7 | 2 | 8 | no | Distesa di sedimenti 12%, Bocche idrotermali 42%, Laguna di sabbia 3%, Monte sommerso 6% | eventi: Eruzione |
| Nettare `nectar` | any | 3,2 | 26 | 10,8 | 12 | 13 | sì | Acque luminose 2,2%, Foresta di alghe 2%, Distesa di sedimenti 3%, Bocche idrotermali 5%, Abisso 10%, Barriera corallina 5% | eventi: Notte luminosa; nicchie: Goccia |
| Elica di DNA `helix` | any | 1 | 12 | 18,9 | 20 | 13 | sì | Acque luminose 1,2%, Foresta di alghe 1%, Distesa di sedimenti 2%, Bocche idrotermali 5%, Abisso 8%, Barriera corallina 3%, Prateria di posidonia 1,2%, Bosco di laminarie 1%, Laguna di sabbia 2%, Radici di mangrovia 2%, Bosco di gorgonie 3%, Mare aperto 3%, Scarpata profonda 6%, Estuario 2%, Scogliera 2%, Giardino di coralli 3%, Mare dei sargassi 3%, Monte sommerso 3%, Acque gelide 3% | eventi: DNA alla deriva; filamenti di DNA |
| Posidonia `seagrass` | plant | 0,6 | 6 | 1,35 | 1 | 13 | no | Prateria di posidonia 40%, Bosco di laminarie 5%, Laguna di sabbia 18%, Radici di mangrovia 14%, Estuario 18%, Scogliera 20% | — |
| Foglia di laminaria `kelp` | plant | 1 | 8 | 1,35 | 2 | 16 | no | Prateria di posidonia 6%, Bosco di laminarie 42%, Acque gelide 12% | — |
| Uva di mare `seafruit` | plant | 1,5 | 10 | 2,7 | 3 | 15 | no | Prateria di posidonia 12%, Bosco di laminarie 12%, Laguna di sabbia 10%, Radici di mangrovia 12%, Bosco di gorgonie 16%, Estuario 8%, Giardino di coralli 14% | — |
| Carne `fillet` | meat | 1,6 | 11 | 2,7 | 3 | 15 | no | Scarpata profonda 12% | organismi morti (altri mondi) |
| Gamberetto `shrimp` | meat | 0,9 | 8 | 1,35 | 2 | 12 | no | Prateria di posidonia 12%, Bosco di laminarie 10%, Laguna di sabbia 20%, Bosco di gorgonie 18%, Scarpata profonda 18%, Scogliera 12%, Giardino di coralli 18%, Mare dei sargassi 16% | — |
| Uova di pesce `roe` | any | 3 | 24 | 10,8 | 12 | 15 | sì | Prateria di posidonia 2%, Bosco di laminarie 2%, Laguna di sabbia 3%, Radici di mangrovia 5%, Bosco di gorgonie 5%, Mare aperto 4%, Estuario 3%, Scogliera 3%, Mare dei sargassi 5% | nicchie: Acque basse, Costa |
| Colonia di batteri `bacteria` | detritus | 0,42 | 4 | 1,35 | 1 | 6 | no | Acque luminose 8%, Distesa di sedimenti 24%, Bocche idrotermali 26%, Abisso 16% | — |
| Diatomea `diatom` | plant | 0,75 | 7 | 1,35 | 2 | 9 | no | Acque luminose 16%, Foresta di alghe 12%, Barriera corallina 18% | — |
| Rotifero `rotifer` | meat | 0,85 | 8 | 1,35 | 2 | 9 | no | Acque luminose 5%, Foresta di alghe 7%, Distesa di sedimenti 5%, Barriera corallina 12% | — |
| Larva di crostaceo `nauplius` | meat | 0,7 | 7 | 1,35 | 2 | 10 | no | Prateria di posidonia 12%, Laguna di sabbia 22%, Radici di mangrovia 12%, Estuario 12% | — |
| Verme marino `worm` | meat | 1,1 | 8 | 1,35 | 2 | 13 | no | Laguna di sabbia 14%, Radici di mangrovia 18%, Estuario 24% | — |
| Chiocciola di mare `snail` | meat | 1,35 | 10 | 2,7 | 3 | 13 | no | Prateria di posidonia 12%, Bosco di laminarie 12%, Radici di mangrovia 14%, Estuario 14%, Scogliera 14% | — |
| Cozza `mussel` | meat | 1,5 | 10 | 2,7 | 3 | 14 | no | Scogliera 24% | — |
| Granchio `crab` | meat | 2 | 13 | 2,7 | 4 | 16 | no | Bosco di laminarie 8%, Scogliera 14%, Giardino di coralli 12%, Mare dei sargassi 12%, Monte sommerso 10% | — |
| Stella marina `starfish` | meat | 1,7 | 11 | 2,7 | 3 | 16 | no | Bosco di gorgonie 10%, Scogliera 8%, Giardino di coralli 7% | — |
| Polipo di corallo `polyp` | plant | 1,1 | 9 | 1,35 | 2 | 14 | no | Bosco di gorgonie 24%, Giardino di coralli 26%, Monte sommerso 12% | — |
| Riccio di mare `urchin` | meat | 1,5 | 10 | 2,7 | 3 | 14 | no | Bosco di laminarie 6%, Bosco di gorgonie 10%, Giardino di coralli 10%, Monte sommerso 14% | — |
| Sargasso `sargassum` | plant | 1,3 | 9 | 1,35 | 2 | 17 | no | Mare aperto 20%, Mare dei sargassi 40% | — |
| Medusina `jelly` | meat | 1,2 | 8 | 1,35 | 2 | 16 | no | Mare aperto 12%, Scarpata profonda 14%, Mare dei sargassi 12%, Acque gelide 12% | — |
| Krill `krill` | meat | 0,95 | 8 | 1,35 | 2 | 11 | no | Mare aperto 24%, Acque gelide 40% | — |
| Acciuga `anchovy` | meat | 2,1 | 13 | 2,7 | 4 | 17 | no | Mare aperto 22%, Mare dei sargassi 8%, Monte sommerso 20%, Acque gelide 16% | — |
| Calamaro `squid` | meat | 2,4 | 14 | 4,05 | 5 | 18 | no | Mare aperto 8%, Scarpata profonda 24%, Monte sommerso 24%, Acque gelide 12% | — |
| Perla `pearl` | any | 3,4 | 26 | 13,5 | 14 | 13 | sì | Scarpata profonda 5%, Giardino di coralli 3%, Monte sommerso 4%, Acque gelide 3% | nicchie: Barriera, Oceano |
| Boccone d'oro `gold` | any | 5 | 14 | 6,75 | 10 | 15 | sì | — | eventi: Corsa all'oro, Gorgo, Re della corrente |

Chi lo consuma:

| Tipo | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|
| `plant` | sì | sì | no |
| `meat` | no | sì | sì |
| `detritus` | solo con la specializzazione detritivoro | sì (0,3–1,5 secondo bocca e specializzazione) | solo con la specializzazione detritivoro |
| `mineral` | quasi solo energia (0,075; fino a 0,3 con bocche adatte) | idem | idem |
| `any` | sì, resa 1 | sì | sì |
| `boost` | tutti i giocatori | tutti | tutti |

Con la calamita attiva ogni alimento rende almeno 0,35 **per qualsiasi razza**: è l'unico caso in cui un erbivoro si nutre di carne o un carnivoro di piante.

Effetti dell'alimento quando viene mangiato:

```
energia  += cibo.energy × 3 × lerp(0,5; 1; min(eff, 1))
DNA      += cibo.dna × 3
XP       += cibo.xp × 3
contatori per missioni: stat dell'alimento, food_eaten
```

Dal secondo mondo gli alimenti di base cambiano (`swap`): alghe → posidonia, spore → uva di mare, resti → filetto.

### 6.2 Bolle speciali

| Bolla | Peso nell'estrazione | Effetto |
|---|---|---|
| Calamita `magnet` | 3 | 12 s: attira fino a 5 bocconi per passo entro 0,46 della visuale, resa minima 0,35 |
| Punti doppi `double` | 2 | 15 s: cibo e prede valgono il doppio |
| Turbo `turbo` | 2 | 9 s: velocità ×1,42, lo scatto non costa energia |
| Scudo `shield` | 2 | 9 s: nessun danno né ingestione |
| Banchetto `feast` | 1,5 | 36 alimenti attorno |
| Onda d'urto `wave` | 1,5 | respinge chi è vicino (520) e lo rallenta del 60% per 4,5 s |

### 6.3 Voci richieste, una per una

| Voce | Stato | Nel gioco |
|---|---|---|
| Alghe e vegetazione commestibile | **IMPLEMENTATA** | `algae`, `spore`, `diatom`, `seagrass`, `kelp`, `seafruit`, `polyp`, `sargassum` |
| Fitoplancton | **PARZIALE** | `plankton` è trattato come pianta; `diatom` a parte |
| Zooplancton | **PARZIALE** | `rotifer`, `nauplius`, `krill` sono "carne"; non si muovono |
| Microorganismi | **IMPLEMENTATA** | `bacteria`, classificati come detrito |
| Macroalghe | **IMPLEMENTATA** | `kelp`, `sargassum`; le foreste sullo sfondo sono invece solo riparo e decorazione, non si mangiano |
| Carcasse | **PARZIALE** | L'organismo morto diventa 2–16 bocconi `remains`; non esiste un corpo intero, né la decomposizione |
| Detriti organici | **IMPLEMENTATA** | `detritus` |
| Nutrienti disciolti | **ASSENTE** | — |
| Organismi vivi come prede | **IMPLEMENTATA** | Bot, animali e giocatori |
| Pesci, calamari, krill da raccogliere | **PARZIALE** | `anchovy`, `squid`, `jelly`: sono bocconi fermi, non creature |
| Fotosintesi come nutrimento | **PARZIALE** | Specializzazione, vedi 4.10 |

### 6.4 Come nasce il cibo

La mappa è divisa in **appezzamenti** quadrati (lato 900 u nella Goccia, 1.200 negli altri mondi). Esistono davvero solo quelli vicini a un giocatore; gli altri sono ricordati come una percentuale.

```
bocconi di un appezzamento = lato² × 10⁻⁶ × food(mondo) × ricchezza × density(regione)
ricchezza (fissa per luogo, uguale per tutti): 50% → 0,15;  35% → 1;  15% → 2,6
      nella Goccia il minimo è 0,4
luoghi speciali: +16 zona fertile, +26 zona contesa, +5 nicchia (più 2 alimenti pregiati)
```

- Gli alimenti nascono in **chiazze** da 2 a 5 dello stesso tipo, scelti con le quote della regione. Quelli rari sono sempre singoli.
- Vicino al bordo del mondo ne nascono meno, fino a zero.
- `food(mondo)`: 9 / 7 / 7 / 7 / 4,5 bocconi per milione di u².
- Chi rinasce trova subito circa 9 bocconi adatti alla sua bocca (`welcome`).
- Un **filamento di DNA** (3 eliche più una per ogni mondo) appare dopo 14 s e poi ogni 55 s circa, solo a chi si sposta, poco oltre la vista e nella direzione di marcia.
- Una bolla può comparire in ogni appezzamento appena aperto: 3% normale, 12% zona fertile, 40% nicchia, 60% zona contesa.

### 6.5 Come viene consumato e rimosso

1. A ogni passo ogni creatura controlla i bocconi entro la portata della bocca, al massimo 5 per passo (`_feed`).
2. Quelli con efficienza sotto 0,05 sono ignorati e restano al loro posto.
3. Il server toglie il boccone e avvisa i client a celle di 300 u.
4. Nessun alimento scade da solo. Quando l'appezzamento si chiude, si ricorda la quota rimasta.

### 6.6 Scarsità, ricrescita, competizione

| Aspetto | Come funziona | Stato |
|---|---|---|
| Scarsità | Metà della mappa ha il 15% del cibo normale | **IMPLEMENTATA** |
| Ricrescita | Un appezzamento vuoto torna pieno in 300 s, fuori dalla vista dei giocatori, anche se nessuno lo guarda | **IMPLEMENTATA** |
| Competizione | I bot e gli animali vicini mangiano davvero gli stessi bocconi | **IMPLEMENTATA** |
| Consumo lontano dai giocatori | Non simulato: chi è lontano non mangia | **ASSENTE** |
| Catene alimentari tra specie | Le prede morte diventano resti; non c'è bilancio tra produttori e consumatori | **PARZIALE** |
| Stagioni o cicli | — | **ASSENTE** |

Quantità misurata attorno a un solo giocatore dopo 20 s (calcolato):

| Mondo | Bocconi presenti | Appezzamenti aperti | Lato (u) | Razze presenti: erbivori / onnivori / carnivori | Eventi in attesa |
|---|---|---|---|---|---|
| Goccia | 36 | 20 | 900 | 16 / 40 / 4 | 5 |
| Acque basse | 48 | 15 | 1.200 | 28 / 22 / 16 | 8 |
| Costa | 47 | 14 | 1.200 | 45 / 2 / 5 | 18 |
| Barriera | 105 | 15 | 1.200 | 26 / 64 / 5 | 22 |
| Oceano | 50 | 12 | 1.200 | 1 / 7 / 0 | 22 |

---

## 7. Habitat, luce e condizioni ambientali

### 7.1 Come è fatto lo spazio

Vista dall'alto su un piano circolare. File: `scripts/gameplay/sim/world_def.gd`. Generazione deterministica dal seme:

1. centro nella regione principale; altri centri con distanza minima tra loro;
2. ogni punto appartiene al centro più vicino, con bordi ondulati e una fascia di passaggio (`blend`, da 900 a 3.200 u);
3. rocce circolari, macchie di vegetazione, Camere Evolutive, luoghi speciali, sorgenti termiche.

Dimensioni e contenuto di un mondo di esempio (seme 6, calcolato):

| Mondo | Raggio | Rocce | Macchie di vegetazione | Camere | Fertili / contese / nicchie | Bocche termali | Superficie per regione |
|---|---|---|---|---|---|---|---|
| Goccia | 16.000 | 3.230 | 665 | 45 | 56 / 7 / 24 | 28 | Bocche idrotermali 36%, Barriera corallina 22%, Distesa di sedimenti 16%, Acque luminose 12%, Abisso 11%, Foresta di alghe 2% |
| Acque basse | 40.000 | 4.991 | 2.910 | 200 | 190 / 23 / 50 | 0 | Estuario 41%, Radici di mangrovia 41%, Prateria di posidonia 11%, Laguna di sabbia 7% |
| Costa | 60.000 | 8.346 | 5.357 | 300 | 260 / 31 / 60 | 0 | Estuario 46%, Bosco di laminarie 28%, Prateria di posidonia 21%, Scogliera 5% |
| Barriera | 80.000 | 12.581 | 6.754 | 410 | 330 / 40 / 70 | 0 | Bosco di gorgonie 32%, Mare dei sargassi 28%, Scarpata profonda 28%, Bosco di laminarie 7%, Giardino di coralli 5% |
| Oceano | 110.000 | 7.841 | 2.309 | 600 | 430 / 52 / 60 | 0 | Scarpata profonda 35%, Acque gelide 33%, Monte sommerso 18%, Mare dei sargassi 10%, Mare aperto 4% |

Non esiste una mappa disegnata a mano: posizioni e forme cambiano a ogni partita, il **centro** è sempre la regione principale.

### 7.2 Tutte le regioni

| Regione | Mondi | Luce | Visibilità | Corrente | Pericolo | Densità cibo | Vegetazione | Rocce | Difficoltà | Eventi | Descrizione nel gioco |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Acque luminose `surface` | Goccia | 1 | 1 | 26 | 0 | 1 | 1 | 0,7 | 1 | Fioritura di alghe, Migrazione, Corrente impetuosa, DNA alla deriva, Predatore antico | Alghe, plancton e raggi di luce. Il posto giusto per cominciare. |
| Foresta di alghe `forest` | Goccia | 0,75 | 0,86 | 12 | 0 | 1,25 | 2,6 | 1 | 2 | Fioritura di alghe, Migrazione, Predatore antico, DNA alla deriva | Rifugi fitti, ideali per nascondersi e tendere agguati. |
| Distesa di sedimenti `sediment` | Goccia | 0,5 | 0,72 | 18 | 0 | 0,95 | 0,6 | 1,5 | 2 | DNA alla deriva, Acque torbide, Migrazione, Corrente impetuosa | Acque torbide ricche di detriti e resti. |
| Bocche idrotermali `volcanic` | Goccia | 0,4 | 0,8 | 34 | 1,6 | 0,8 | 0,35 | 1,7 | 4 | Eruzione, DNA alla deriva, Predatore antico | Calore e minerali: ricche ma pericolose senza resistenza. |
| Abisso `abyss` | Goccia | 0,08 | 0,58 | 10 | 0,5 | 0,65 | 0,7 | 1,2 | 5 | Notte luminosa, Predatore antico, DNA alla deriva | Buio quasi totale, prede rare e predatori silenziosi. |
| Barriera corallina `reef` | Goccia | 0,85 | 0,95 | 20 | 0 | 1,2 | 1,7 | 1,6 | 3 | Notte luminosa, Fioritura di alghe, Migrazione, DNA alla deriva, Predatore antico | Passaggi stretti, colori e molta concorrenza. |
| Prateria di posidonia `meadow` | Acque basse, Costa | 1 | 1 | 24 | 0 | 1 | 1,5 | 0,7 | 1 | Fioritura di alghe, Banco di pesci, Corrente impetuosa, DNA alla deriva, Predatore antico | Erba marina al sole, gamberetti e i primi branchi di pesciolini. |
| Bosco di laminarie `kelpwood` | Costa, Barriera | 0,78 | 0,88 | 14 | 0 | 1,2 | 2,4 | 1 | 2 | Fioritura di alghe, Banco di pesci, Predatore antico, DNA alla deriva | Alghe alte come alberi: ombra, foglie e agguati. |
| Laguna di sabbia `lagoon` | Acque basse | 1 | 1 | 20 | 0 | 0,85 | 0,45 | 0,7 | 2 | Corrente impetuosa, Banco di pesci, DNA alla deriva, Fioritura di alghe | Sabbia chiara e acqua limpida: tanti gamberetti, pochi nascondigli. |
| Radici di mangrovia `mangrove` | Acque basse | 0,62 | 0,8 | 9 | 0 | 1,15 | 2,2 | 1,3 | 4 | Fioritura di alghe, Banco di pesci, Acque torbide, Predatore antico, DNA alla deriva | Acqua scura e un labirinto di radici: tanti nascondigli, tante sorprese. |
| Bosco di gorgonie `gorgonia` | Barriera | 0,88 | 0,96 | 18 | 0 | 1,2 | 1,9 | 1,7 | 3 | Notte luminosa, Fioritura di alghe, Banco di pesci, DNA alla deriva, Predatore antico | Ventagli colorati tra gli scogli. Ricco e molto conteso. |
| Mare aperto `openblue` | Oceano | 0,95 | 1 | 42 | 0 | 0,8 | 0,12 | 0,12 | 4 | Banco di pesci, Corrente impetuosa, Predatore antico, DNA alla deriva | Nessun fondale, solo blu: banchi veloci e correnti forti. |
| Scarpata profonda `dropoff` | Barriera, Oceano | 0,26 | 0,7 | 16 | 0,4 | 0,75 | 0,8 | 1,5 | 5 | Notte luminosa, Predatore antico, DNA alla deriva, Acque torbide | Dove la luce finisce. Carne in abbondanza, e chi la cerca. |
| Estuario `estuary` | Acque basse, Costa | 0,8 | 0,78 | 38 | 0 | 1,1 | 1,2 | 0,8 | 3 | Corrente impetuosa, Acque torbide, Banco di pesci, Fioritura di alghe, DNA alla deriva | Acqua torbida tra fiume e mare: vermi, chiocciole e correnti. |
| Scogliera `cliffs` | Costa | 0,95 | 0,95 | 30 | 0 | 1,05 | 1,3 | 2,1 | 3 | Corrente impetuosa, Banco di pesci, Predatore antico, DNA alla deriva, Fioritura di alghe | Un labirinto di scogli coperti di cozze, con granchi in ogni fessura. |
| Giardino di coralli `coralgarden` | Barriera | 1 | 1 | 16 | 0 | 1,25 | 2,2 | 1,6 | 2 | Fioritura di alghe, Banco di pesci, Notte luminosa, DNA alla deriva, Predatore antico | Il posto più colorato e affollato del mare. |
| Mare dei sargassi `sargasso` | Barriera, Oceano | 0,9 | 0,9 | 22 | 0 | 1,15 | 1,6 | 0,1 | 3 | Fioritura di alghe, Banco di pesci, Corrente impetuosa, Predatore antico, DNA alla deriva | Un prato galleggiante d'oro: riparo per i piccoli, dispensa per i grandi. |
| Monte sommerso `seamount` | Oceano | 0,55 | 0,85 | 36 | 0 | 1,1 | 0,9 | 2,2 | 4 | Banco di pesci, Predatore antico, Corrente impetuosa, Notte luminosa, DNA alla deriva | Una cima nel blu profondo: calamari, banchi fitti e giganti di passaggio. |
| Acque gelide `coldsea` | Oceano | 0,75 | 0,9 | 28 | 0,3 | 1,2 | 0,4 | 0,7 | 4 | Banco di pesci, Corrente impetuosa, Acque torbide, Predatore antico, DNA alla deriva | Nuvole di krill nel freddo. Senza resistenza l'energia cala in fretta. |

Cibo per regione (quote):

| Regione | Alimenti |
|---|---|
| Acque luminose | Alga 32%, Plancton 24%, Diatomea 16%, Spora 8%, Colonia di batteri 8%, Rotifero 5%, Detriti 3%, Nettare 2,2%, Elica di DNA 1,2% |
| Foresta di alghe | Alga 44%, Spora 18%, Diatomea 12%, Plancton 8%, Rotifero 7%, Detriti 6%, Nettare 2%, Elica di DNA 1% |
| Distesa di sedimenti | Detriti 40%, Colonia di batteri 24%, Minerale 12%, Alga 8%, Rotifero 5%, Resti organici 5%, Nettare 3%, Elica di DNA 2% |
| Bocche idrotermali | Minerale 42%, Colonia di batteri 26%, Detriti 12%, Resti organici 10%, Nettare 5%, Elica di DNA 5% |
| Abisso | Detriti 34%, Resti organici 20%, Colonia di batteri 16%, Plancton 12%, Nettare 10%, Elica di DNA 8% |
| Barriera corallina | Plancton 26%, Alga 20%, Diatomea 18%, Rotifero 12%, Spora 8%, Resti organici 5%, Nettare 5%, Elica di DNA 3% |
| Prateria di posidonia | Posidonia 40%, Uva di mare 12%, Chiocciola di mare 12%, Larva di crostaceo 12%, Gamberetto 12%, Foglia di laminaria 6%, Uova di pesce 2%, Elica di DNA 1,2% |
| Bosco di laminarie | Foglia di laminaria 42%, Chiocciola di mare 12%, Uva di mare 12%, Granchio 8%, Gamberetto 10%, Riccio di mare 6%, Posidonia 5%, Uova di pesce 2%, Elica di DNA 1% |
| Laguna di sabbia | Larva di crostaceo 22%, Gamberetto 20%, Posidonia 18%, Verme marino 14%, Detriti 8%, Uva di mare 10%, Minerale 3%, Uova di pesce 3%, Elica di DNA 2% |
| Radici di mangrovia | Detriti 20%, Verme marino 18%, Posidonia 14%, Chiocciola di mare 14%, Larva di crostaceo 12%, Uva di mare 12%, Uova di pesce 5%, Elica di DNA 2% |
| Bosco di gorgonie | Polipo di corallo 24%, Uva di mare 16%, Gamberetto 18%, Stella marina 10%, Riccio di mare 10%, Plancton 8%, Uova di pesce 5%, Elica di DNA 3% |
| Mare aperto | Acciuga 22%, Krill 24%, Sargasso 20%, Medusina 12%, Calamaro 8%, Uova di pesce 4%, Elica di DNA 3% |
| Scarpata profonda | Calamaro 24%, Gamberetto 18%, Medusina 14%, Detriti 14%, Carne 12%, Perla 5%, Elica di DNA 6% |
| Estuario | Verme marino 24%, Detriti 18%, Posidonia 18%, Chiocciola di mare 14%, Larva di crostaceo 12%, Uva di mare 8%, Uova di pesce 3%, Elica di DNA 2% |
| Scogliera | Cozza 24%, Granchio 14%, Posidonia 20%, Chiocciola di mare 14%, Stella marina 8%, Gamberetto 12%, Uova di pesce 3%, Elica di DNA 2% |
| Giardino di coralli | Polipo di corallo 26%, Gamberetto 18%, Uva di mare 14%, Granchio 12%, Riccio di mare 10%, Stella marina 7%, Perla 3%, Elica di DNA 3% |
| Mare dei sargassi | Sargasso 40%, Granchio 12%, Gamberetto 16%, Medusina 12%, Acciuga 8%, Uova di pesce 5%, Elica di DNA 3% |
| Monte sommerso | Calamaro 24%, Acciuga 20%, Riccio di mare 14%, Polipo di corallo 12%, Granchio 10%, Minerale 6%, Perla 4%, Elica di DNA 3% |
| Acque gelide | Krill 40%, Acciuga 16%, Medusina 12%, Calamaro 12%, Foglia di laminaria 12%, Perla 3%, Elica di DNA 3% |

### 7.3 Che cosa influenza il gioco e che cosa è solo grafica

| Campo del bioma | Effetto reale |
|---|---|
| `food`, `density` | **Gioco**: tipo e quantità di cibo |
| `plants`, `rocks` | **Gioco**: ripari e ostacoli |
| `current` | **Gioco**: trascina tutti, ridotto dalla stabilità |
| `light_level` | **Gioco**: fotosintesi, vista dei bot, cerchio di vista del giocatore |
| `visibility` | **Gioco solo per i bot**; per il giocatore è una velatura |
| `hazard` | **Gioco solo per i giocatori**: consuma energia |
| `difficulty` | **Gioco**: più lontano dal centro, scelta del punto di nascita |
| `events` | **Gioco**: eventi possibili |
| `deep`, `mid`, `light`, `fog`, `accent`, `flora`, `rock`, `floor`, `caustics`, `rays`, `particles`, `ambient` | Solo grafica e suono |
| `level`, `status` | **Mai letti** dal codice |

### 7.4 Luce

```
campo = ( 0,4 + 0,5 × (vista − 0,72) + potenziamento Vista )
        × ( 1 − 0,3 × clamp(1 − luce − visione_al_buio; 0; 1) )      limitato tra 0,34 e 1,75
```

`campo` è la parte di mezzo schermo che si vede attorno alla creatura; il resto è buio. Oltre 1,16 il buio sparisce e l'inquadratura si allarga. Con il corpo iniziale vale circa 0,48. Nell'Abisso (luce 0,08) scende di oltre un quarto senza visione al buio.

Il server manda solo le creature entro il campo o avvertite dai sensi (`campo + 0,75 × sensi`), ma **usa il campo a luce piena**: il buio del bioma restringe la vista sullo schermo, non i dati inviati.

### 7.5 Correnti, calore, ostacoli

| Elemento | Regola | Stato |
|---|---|---|
| Correnti | Campo continuo sinusoidale × `current` della regione, più quelle degli eventi; calme vicino alle camere | **IMPLEMENTATA** |
| Bocche termali | Calore da 1 a 0 entro 260 u; sopra 0,55 toglie `2% × calore × (1 − resistenza)` della vita al secondo a chi non è termotrofo | **IMPLEMENTATA**, solo Goccia |
| Rocce | Cerchi solidi per tutti | **IMPLEMENTATA** |
| Vegetazione | `cover_at` 0–1: ripara i piccoli dai bot; rallenta del 28% chi è oltre 12 volte la taglia iniziale | **IMPLEMENTATA** |
| Nicchie nascoste | Luoghi tra rocce fitte | **IMPLEMENTATA** |

### 7.6 Condizioni richieste, una per una

| Condizione | Stato | Dettaglio |
|---|---|---|
| Profondità | **ASSENTE** | Nessuna coordinata verticale |
| Zone oscure | **IMPLEMENTATA** | Abisso (0,08), Scarpata (0,26), Bocche (0,4), Sedimenti (0,5), Monte sommerso (0,55) |
| Abissi | **PARZIALE** | Regione con regole proprie, non profondità |
| Temperatura | **ASSENTE** | Solo il calore puntuale delle bocche; "Acque gelide" ha pericolo 0,3 ma nessun valore termico |
| Pressione | **ASSENTE** | — |
| Ossigeno | **ASSENTE** | Le branchie sono richieste come forma, non come funzione |
| Salinità | **ASSENTE** | — |
| Correnti | **IMPLEMENTATA** | Vedi 7.5 |
| Giorno e notte | **ASSENTE** | — |

### 7.7 Che cosa il gioco sa già dire di una creatura

| Domanda | Risponde? | Come |
|---|---|---|
| In quale regione si trova | Sì | `WorldDef.biome_at(pos)`, `biome_blend(pos)` |
| Quanta luce riceve | In parte | `biomes[id].light_level`: un valore per regione, non per punto |
| Quanto è profonda | No | Servirebbe un nuovo campo |
| Quanto è vicina al fondale | No | Il fondale è un disegno sotto tutto il piano |
| Quanto è vicina alla vegetazione | Sì | `cover_at(pos)`, `nearest_thicket(pos, raggio)`; `SimCreature.cover` aggiornato ogni 4 passi |
| Vicinanza a una roccia | Sì | `rocks_near(pos)`, `is_open(pos, raggio)` |
| Se è in una zona abissale | Sì, come regione | `biome_at == "abyss"` o luce sotto una soglia |
| Vicinanza ad altri organismi | Sì | `SimWorld.grid.query(pos, raggio)` (griglia ricostruita a ogni passo) |
| Ferma o in movimento | Sì, ma non salvata | `motion.vel.length()`; la durata della sosta va contata a parte |
| Attiva o inattiva | Sì | `last_activity`, `last_combat` |
| Calore | Sì | `vent_heat(pos)` |
| Corrente locale | Sì | `current_at(pos, tempo)` |
| Vicinanza a camera o luogo | Sì | `nearest_chamber`, `hotspots`, `near_hotspot` |

### 7.8 Che cosa servirebbe per le idee dell'aggiornamento

| Idea | Già disponibile | Da aggiungere |
|---|---|---|
| Fotosintesi | Luce del bioma, `_environment` ogni 5 passi | Luce per punto (ombra di rocce e alghe), condizione "fermo" |
| Specializzazione abissale | Luce, regione, visione al buio | Un vero campo di profondità deterministico in `WorldDef`, se si vuole pressione |
| Alimentazione bentonica | Alimenti statici, `mussel`, `starfish`, `worm` | Concetto di "fondale vicino": può essere un campo di rumore, calcolato uguale su client e server |
| Mimetizzazione | `cover`, `shelter()`, `biome_blend`, colori del blueprint | Regola che valga anche per i giocatori: il server deve decidere se inviare la creatura. Nota: **l'invisibilità come abilità è stata esclusa** dal proprietario del progetto |

`SimWorld._environment` è il punto unico dove inserire effetti ambientali: gira ogni 5 passi (0,25 s) per ogni creatura vicina a un giocatore.

---

## 8. Combattimento e predazione

File: `scripts/gameplay/sim/strikes.gd`, `sim_world.gd`, `data/attacks.json`, `data/abilities.json`, `combat` in `data/balance.json`.

### 8.1 Come si attacca

- Ogni colpo è voluto: nessun danno da contatto.
- **Pressione breve** = colpo semplice immediato (una pressione troppo precoce vale per 0,22 s).
- **Tenere premuto** da 0,4 a 1,1 s = colpo potente al rilascio: potenza da 1,5 a 2,6, portata ×1,2, slancio ×1,7, ricarica ×1,3; usa l'arma migliore.
- Le armi montate danno fino a **3 stili**, alternati nei colpi semplici se arrivano entro 2,2 s.
- Attacco automatico disponibile nelle impostazioni, spento di serie.

### 8.2 Tipi di attacco

| Stile | Danno | Ricarica s | Danno al secondo | Portata (raggi) | Mezzo angolo rad | Slancio | Bersagli | Effetti | Parti |
|---|---|---|---|---|---|---|---|---|---|
| Morso `bite` | ×1 | 0,55 | 1,82 | 0,62 | 0,95 | 1 | 1 | — | ogni bocca senza un colpo proprio |
| Beccata `peck` | ×0,9 | 0,46 | 1,96 | 0,78 | 0,55 | 1,35 | 1 | perfora 60% | Becco, Becco frantumatore, Becco a uncino |
| Stretta `crush` | ×1,25 | 0,72 | 1,74 | 0,66 | 1 | 0,9 | 1 | sanguina 45% in 3 s | Mandibole, Mascelle, Lame ossee, Macina, Mascella a sega, Fauci abissali |
| Risucchio `drain` | ×0,8 | 0,5 | 1,6 | 0,95 | 0,6 | 0,7 | 1 | cura 30% del danno | Ventosa, Proboscide, Bocca parassita, Bocca a ventosa dentata |
| Trafittura `impale` | ×1,35 | 0,85 | 1,59 | 1,15 | 0,42 | 2,1 | 1 | perfora 30%, fino a +50% in corsa, respinge 160 | Corno a lancia, Rostro, Corno a trivella |
| Taglio `slash` | ×0,85 | 0,6 | 1,42 | 1,45 | 1,75 | 0,6 | 4 | sanguina 25% in 2,5 s | Zanna laterale, Lame, Chele, Pinne a lama |
| Frustata `whip` | ×0,7 | 0,65 | 1,08 | 1,75 | 3,2 | 0,3 | 5 | respinge 240, rallenta 30% per 1,2 s | Bracci difensivi, Tentacolo prensile, Filamenti collosi, Coda a mazza, Corona di tentacoli |
| Scossa `volt` | ×0,75 | 0,8 | 0,94 | 2 | 3,2 | 0,2 | 4 | perfora 100%, stordisce 0,25 s | Organo elettrico, Cellule tempesta |
| Veleno `venom` | ×0,55 | 0,6 | 0,92 | 0,85 | 0,8 | 0,9 | 1 | veleno 100% in 4 s | Ghiandola a nube, Pungiglione |

Portata: `raggio × portata × (1 + 0,4 × portata_corpo) + 8` unità, misurata dalla bocca, dalla punta o dal centro. I bot hanno ricariche 1,5 volte più lunghe.

### 8.3 Calcolo del danno

```
grezzo  = danno_corpo × √(M/10) × potenziamento Attacco × dmg_arma × potenza_colpo
          × (1 + rush × velocità_relativa/320)      solo trafittura
          × casuale(0,9 … 1,1) × (1,75 nell'8% dei casi)
guardia = difesa del settore colpito (fino a 0,62)
          con Corazza attiva:  guardia + 0,65 × (1 − guardia)
          × (1 − perforazione)
danno   = grezzo × (1 − clamp(guardia; −0,3; 0,88)) / lerp(corazza; 1; perforazione × 0,5)
```

Regole finali:

| Caso | Effetto |
|---|---|
| Scudo attivo | Danno 0 |
| Bersaglio non umano più piccolo del rapporto di ingestione | Muore al primo colpo |
| Giocatore colpito da un giocatore | Mai più del 55% della vita massima per colpo |
| Giocatore colpito da bot, animali, guardiano | Mai più del 34% |

### 8.4 Portata, collisioni, contatto

- Corpi formati da cerchi lungo la spina; chi si sovrappone viene spinto in proporzione alla massa (`_contacts`).
- Il contatto non ferisce. Serve solo per la raccolta e per l'ingestione automatica di prede minuscole.
- Attacchi a distanza veri (proiettili) **ASSENTI**. I più lunghi sono scossa (2,0 raggi), frustata (1,75) e le abilità Presa (210 u) e Nube.

### 8.5 Difese

| Difesa | Regola | Massimo |
|---|---|---|
| Difesa per settore | Protegge solo il lato in cui sta la placca | 62% |
| Corazza (potenziamento) | Divide il danno | ×2 al grado 100 |
| Abilità Corazza | +65% della parte non protetta per 2,6 s, velocità ×0,5, impedisce l'ingestione | 88% totale |
| Spine | Restituiscono `spine × (0,5 × danno + 0,45 × attacco della vittima)`, solo ai colpi, non all'ingestione | 20% della vita dell'attaccante |
| Resistenza | Riduce ferite, veleno, stordimento, rallentamenti, calore, regioni ostili | 85% |
| Bolla Scudo | Nessun danno né ingestione per 9 s | — |
| Protezioni a tempo | 4 s alla nascita, 6 s dopo il passaggio, 2 s all'uscita dalla camera; finiscono al primo attacco | — |

Immunità permanenti a un tipo di danno: **ASSENTI**.

### 8.6 Effetti di stato richiesti

| Effetto | Stato | Dettaglio |
|---|---|---|
| Veleno | **IMPLEMENTATA** | Stile `venom`: danno pari al 100% del colpo in 4 s, ridotto dalla resistenza |
| Danno progressivo (sanguinamento) | **IMPLEMENTATA** | Stretta 45% in 3 s, taglio 25% in 2,5 s |
| Accumulo di veleni | **PARZIALE** | Resta solo il più forte per tipo, il tempo si rinnova |
| Rallentamento | **IMPLEMENTATA** | Frustata, Presa, Nube, bolla Onda, parti con `slow` (max 50%) |
| Immobilizzazione | **IMPLEMENTATA** | Stordimento: scossa 0,25 s, Scarica 0,6 s |
| Parassitismo | **PARZIALE** | Solo cura in base al danno (`drain`), nessun aggancio all'ospite |
| Mimetizzazione | **PARZIALE** | Solo verso i bot, per chi è piccolo e tra le alghe |
| Danno riflesso | **IMPLEMENTATA** | Spine per settore |
| Perforazione delle difese | **IMPLEMENTATA** | Beccata 60%, trafittura 30%, scossa 100% |
| Paura, confusione, cecità | **ASSENTE** | — |

### 8.7 Abilità attive

| Abilità | Ricarica s | Energia | Effetto | Parti |
|---|---|---|---|---|
| Attacco `bite` | 0,55 | 5 | Vedi 8.1 e 8.2 | tutti |
| Getto `jet` | 5 | 18 | Spinta in avanti di 560 u/s | Sifone a getto, Pinna a getto |
| Corazza `fortify` | 12 | 20 | Guardia +65% per 2,6 s, velocità ×0,5, blocca l'ingestione | Guscio |
| Slancio `surge` | 11 | 16 | Velocità ×1,6 per 3,5 s, non nasconde | Pelle a impulsi |
| Presa `grab` | 10 | 20 | Attira il primo davanti entro 210 u, danno ×0,6, rallenta 45% per 1,3 s | Tentacolo prensile |
| Scarica `shock` | 12 | 28 | Area di 95 u + raggio: danno ×2,2, stordisce 0,6 s, perfora 50% | Organo elettrico |
| Nube `cloud` | 13 | 24 | Nube di 130 u + raggio per 5 s: rallenta 40% i nemici | Ghiandola a nube |
| Rigenerazione `heal` | 16 | 30 | 18% della vita a sé e alleati entro 240 u, aumentata dal supporto | Simbionte |

Passive oggi esistenti: quelle delle specializzazioni (4.10), le spine, il rallentamento e il risucchio delle parti. **Passive condizionate** (per esempio "se fermo", "se al buio") **ASSENTI**.

### 8.8 Ingestione istantanea

Stato: **IMPLEMENTATA**. Funzioni: `_can_swallow`, `_gulp`, `_swallow`, `Strikes._land`.

| Domanda | Risposta |
|---|---|
| Rapporto di massa necessario | 5,0 / 3,2 / 2,8 / 2,7 / 2,6 dalla Goccia all'Oceano, **con un attacco** |
| Ingestione automatica al contatto | Rapporto × 2,4: 12 / 7,7 / 6,7 / 6,5 / 6,2, toccando con la bocca, una ogni 0,14 s |
| Chi può farlo | Chi ha efficienza di carne sopra 0,3: carnivori e onnivori |
| Erbivori | I giocatori mai (tranne il pesce d'oro); i bot solo oltre 12 volte |
| Chi può divorare un giocatore | **Solo un altro giocatore** |
| Chi non può essere divorato | Guardiano; chi è dentro una camera, in metamorfosi, protetto, con Corazza o Scudo attivi; alleati |
| Scelta della preda | Nessuna: vale ogni organismo colpito o toccato |
| Nutrimento | Vedi 5.2: tutto da un giocatore, una parte da bot e animali; +9 energia |
| Vittima | Sparisce subito, non lascia resti; se è un giocatore vede la finestra di morte |
| Preda non divorata | Morendo lascia resti pari al 22% della massa |

Guadagno misurato con preda appena divorabile (calcolato, carnivoro e onnivoro):

| Mondo | Predatore (simulata) | Preda | Da un giocatore | Da un animale: carnivoro / onnivoro | La vittima rinasce con |
|---|---|---|---|---|---|
| Goccia | 75,8 | 15 | +15 | +3,62 / +7,23 | 13 |
| Acque basse | 484,8 | 150 | +150 | +1,7 / +3,4 | 137,5 |
| Costa | 589,6 | 208,5 | +208,5 | +1,72 / +3,44 | 191,1 |
| Barriera | 568,6 | 208,5 | +208,5 | +1,78 / +3,57 | 191,1 |
| Oceano | 551,5 | 210 | +210 | +4,76 / +9,52 | 175 |

Che cosa limita oggi il dominio di un gigante:

1. appetito che cala con la taglia e tetto del 12% per preda non umana;
2. nessun mondo ospita giocatori di stadi diversi;
3. colpo massimo del 55% tra giocatori, se la preda non è abbastanza piccola da essere ingoiata;
4. abilità Corazza e bolla Scudo impediscono l'ingestione;
5. nell'Oceano, fame reale per chi supera circa 1.200–2.900 simulata e rivali alla sua altezza.

Che cosa **non** lo limita: la velocità (cresce con la taglia), i punti presi da giocatori (senza sconti), l'assenza di un tetto alla massa nell'Oceano.

### 8.9 Durata degli scontri

Colpi semplici necessari a pari taglia, corpi iniziali senza potenziamenti (calcolato, senza critici):

| Mondo | Attaccante | Contro erbivoro | Contro onnivoro | Contro carnivoro |
|---|---|---|---|---|
| Goccia | Erbivoro | 10,3 | 10,3 | 10,3 |
| Goccia | Onnivoro | 9,9 | 9,9 | 9,9 |
| Goccia | Carnivoro | 4,6 | 4,6 | 4,6 |
| Costa | Erbivoro | 10 | 10 | 10 |
| Costa | Onnivoro | 9,6 | 9,6 | 9,6 |
| Costa | Carnivoro | 4,5 | 4,5 | 4,5 |
| Oceano | Erbivoro | 9,8 | 9,8 | 9,8 |
| Oceano | Onnivoro | 9,4 | 9,4 | 9,4 |
| Oceano | Carnivoro | 4,4 | 4,4 | 4,4 |

Durate in secondi misurate in simulazione (`tests/duel.tscn`, da `TEST_REPORT.md`: attaccante a tre volte la massa iniziale che preme di continuo, avversario che non si difende; tra parentesi il carnivoro):

| Mondo | Vita | Attacco | Pari taglia, s | Avversario 6 volte più grande, s | Attaccante al grado 50, s |
|---|---|---|---|---|---|
| Goccia | 16 | 3,7 (7,3) | 3,5 (1,3) | 6,1 (2,8) | 1,3 (1,3) |
| Acque basse | 93 | 25 (50) | 2,6 (2,0) | 8,6 (4,2) | 2,0 (0,6) |
| Costa | 265 | 67 (134) | 5,3 (2,3) | 11,8 (6,0) | 2,3 (2,3) |
| Barriera | 617 | 102 (204) | 5,2 (3,0) | 13,5 (7,5) | 3,0 (1,5) |
| Oceano | 1.018 | 184 (367) | 5,9 (3,0) | 14,0 (6,6) | 3,0 (1,4) |

### 8.10 Morte, ricompense, rinascita

- Il merito va a chi ha fatto più danni negli ultimi 12 s.
- DNA per uccisione secondo il rapporto di massa: 7–27 (sotto 0,7), 20–54, 40–108 (sopra 1,35); animali 40%.
- La stessa vittima entro 300 s rende il 25% di DNA e XP, **ma non meno massa**.
- Nessuna ricompensa per un compagno di party.
- Guardiano: 122 DNA e 260 XP in base alla quota di danni, minimo 8%.
- Rinascita vicino a una camera, oppure vicino al party; 4 s di protezione.

---

## 9. Intelligenza artificiale

File: `scripts/ai/ai_brain.gd` (decisioni), `scripts/gameplay/sim/population.gd` (chi esiste e dove), `scripts/creatures/creature_generator.gd` (corpi).

### 9.1 Popolazione

Ogni bot e ogni branco è un "appunto" (`Soul`) con posizione, meta, massa e nome su **tutta** la mappa. Diventa una creatura vera solo vicino a un giocatore e mai sotto i suoi occhi; quando resta indietro torna appunto.

| Mondo | Bot nella mappa | Branchi | Creature vere attorno a un giocatore (bot + animali) |
|---|---|---|---|
| Goccia | 395 | 356 | 14 + 46 |
| Acque basse | 1.389 | 1.121 | 7 + 59 |
| Costa | 2.917 | 2.306 | 9 + 43 |
| Barriera | 4.000 | 4.321 | 6 + 89 |
| Oceano | 4.000 | 6.000 | 1 + 7 |

Massimi: 4.000 bot, 6.000 branchi (`world/bots_max`, `herds_max`). Non c'è un tetto unico alle creature attive: dipende da quanti giocatori ci sono e da quanto vedono. Le lontane avanzano solo ogni 5–7 passi (`lod`).

- Vita di un bot: 420–960 s, poi un altro nasce altrove.
- Metà nasce vicino ai luoghi ricchi, metà sparsa.
- Massa: distribuzione del mondo, limitata da `bot_max × posto^−0,13`: i giganti sono pochi.
- Da lontano i bot viaggiano (95 u/s) ma non mangiano e non combattono.

### 9.2 Generazione del corpo e della razza

Cinque archetipi; la razza dipende dall'archetipo, non da una scelta:

| Archetipo | Razza | Bocche | Preferenze | Corpo |
|---|---|---|---|---|
| `grazer` pascolatore | erbivoro | filtro, erbivora, raschiante, a suzione | propulsione, sensi, difesa, occhi | 0,35 affusolato |
| `hunter` cacciatore | carnivoro | carnivora, mandibola, segmentata, becco | propulsione, attacco (due volte), occhi | 0,75 |
| `drifter` vagante | onnivoro | onnivora, becco, proboscide | propulsione, sensi, attacco, difesa | 0,5 |
| `tank` corazzato | erbivoro | raschiante, da detriti, erbivora | difesa (due volte), propulsione, metabolismo | 0,15 |
| `cleaner` pulitore | onnivoro | da detriti, a suzione | propulsione, sensi, metabolismo, difesa | 0,45 |

In più `shoal` per i banchi di pesci. Medie delle statistiche ottenute (calcolato, danno prima della riduzione per i bot):

| Mondo | Archetipo | Razza | Velocità | Vita | Danno | Difesa | Agilità |
|---|---|---|---|---|---|---|---|
| Goccia | pascolatore | Erbivoro | 0,93 | 1,17 | 1,11 | 0,04 | 0,91 |
| Goccia | cacciatore | Carnivoro | 0,97 | 1,02 | 3,77 | 0,02 | 0,74 |
| Goccia | vagante | Onnivoro | 0,9 | 1,18 | 1,56 | 0,06 | 0,89 |
| Goccia | corazzato | Erbivoro | 0,87 | 1,26 | 1,11 | 0,1 | 0,87 |
| Goccia | pulitore | Onnivoro | 0,91 | 1,2 | 1,09 | 0,05 | 0,91 |
| Acque basse | pascolatore | Erbivoro | 0,98 | 1,06 | 1,12 | 0,22 | 0,93 |
| Acque basse | cacciatore | Carnivoro | 1 | 1 | 4,04 | 0 | 0,94 |
| Acque basse | vagante | Onnivoro | 0,98 | 1,03 | 1,3 | 0,17 | 0,92 |
| Acque basse | corazzato | Erbivoro | 0,99 | 1,12 | 1,16 | 0,24 | 0,96 |
| Acque basse | pulitore | Onnivoro | 1 | 1,07 | 1,11 | 0,17 | 0,95 |
| Costa | pascolatore | Erbivoro | 1,06 | 1,08 | 1,1 | 0,26 | 0,96 |
| Costa | cacciatore | Carnivoro | 1,07 | 0,99 | 3,89 | 0,19 | 0,97 |
| Costa | vagante | Onnivoro | 1,06 | 1,07 | 1,57 | 0,23 | 0,95 |
| Costa | corazzato | Erbivoro | 0,94 | 1,15 | 1,27 | 0,42 | 1,01 |
| Costa | pulitore | Onnivoro | 1,2 | 0,98 | 1,1 | 0,21 | 0,76 |
| Barriera | pascolatore | Erbivoro | 1,01 | 1,13 | 1,21 | 0,2 | 1,21 |
| Barriera | cacciatore | Carnivoro | 1,16 | 1,09 | 3,07 | 0,1 | 1,06 |
| Barriera | vagante | Onnivoro | 1,01 | 1,13 | 1,19 | 0,19 | 1,21 |
| Barriera | corazzato | Erbivoro | 0,95 | 1,34 | 1,44 | 0,2 | 1,3 |
| Barriera | pulitore | Onnivoro | 1,01 | 1,13 | 1,15 | 0,19 | 1,21 |
| Oceano | pascolatore | Erbivoro | 1,18 | 1,09 | 1,16 | 0,15 | 1,02 |
| Oceano | cacciatore | Carnivoro | 1,16 | 1,09 | 3,48 | 0,15 | 1 |
| Oceano | vagante | Onnivoro | 1,18 | 1,09 | 1,29 | 0,13 | 1,02 |
| Oceano | corazzato | Erbivoro | 1,04 | 1,25 | 1,46 | 0,2 | 1,27 |
| Oceano | pulitore | Onnivoro | 1,18 | 1,09 | 1,35 | 0,13 | 1,02 |

### 9.3 Decisioni

Ogni 0,55 s / abilità (1 s per gli animali, tre volte meno spesso da lontani) la creatura valuta punteggi e sceglie l'obiettivo migliore.

| Obiettivo | Quando | Formula del punteggio |
|---|---|---|
| Fuga | Qualcuno oltre 1,12 volte più grande che mangia carne (o un giocatore con danno alto) | `minaccia × (0,75 + 0,7·prudenza) × (1,5 − 0,5·vita)` |
| Caccia | Preda sotto 0,92 volte la propria massa, se mangia carne | `valore × (0,35 + 0,75·aggressività + 0,5·fame) × vita` |
| Riposo | Vita sotto 45%, nessuna minaccia, vegetazione vicina, bot piccoli | `(1 − vita) × (0,5 + 0,5·prudenza)` |
| Cibo | Alimento utile percepito | `0,36 + 0,5·fame` |
| Migrazione | Nessun cibo utile: va verso un luogo ricco | — |
| Gruppo | Animali del branco troppo lontani tra loro | — |
| Ritorno a casa | Carattere territoriale, oltre 420 u da casa | — |
| Esplorazione | Nient'altro di meglio | `0,14 + 0,16·curiosità` |

Carattere casuale per ogni individuo: aggressività, prudenza, curiosità, territorialità, cooperazione, abilità.

- **Percezione onesta**: raggio visivo reale delle statistiche, cono frontale, luce e visibilità della regione, riparo tra le alghe. I bot non conoscono ciò che non percepiscono.
- **Attacco**: anticipano il movimento secondo l'abilità; a volte caricano il colpo potente (20% × abilità, 35% per il guardiano), visibile prima che parta.
- **Fuga**: scattano se hanno energia; i piccoli puntano alla vegetazione.
- **Abilità**: poche regole semplici (getto e nube in fuga, presa e scarica in caccia, corazza e cura se feriti).
- **Vendetta**: per 5 s rispondono a chi li ha colpiti, se non è molto più grande.
- **Ostacoli**: aggirano, cambiano lato, dopo tre blocchi cambiano meta.

### 9.4 Le capacità richieste, una per una

| Capacità | Stato | Dettaglio |
|---|---|---|
| Generazione e scelta della razza | **IMPLEMENTATA** | Da archetipo |
| Crescita | **IMPLEMENTATA** | Mangiano davvero, senza bonus di razza né appetito |
| Ricerca cibo, selezione prede, fuga, esplorazione | **IMPLEMENTATA** | 9.3 |
| Percezione dei pericoli ambientali | **ASSENTE** | Non evitano calore e correnti; il calore delle bocche li ferisce come i giocatori, le regioni ostili no |
| Uso delle abilità | **IMPLEMENTATA** | Regole semplici |
| Territorialità | **PARZIALE** | Tornano a casa, non difendono un'area |
| Cooperazione | **PARZIALE** | Solo branchi della stessa specie che restano uniti; nessuna caccia di gruppo. I bot con carattere cooperativo non trovano mai alleati |
| Migrazione | **PARZIALE** | Verso luoghi ricchi dello stesso mondo |
| Evoluzione tra mondi | **ASSENTE** | Ogni mondo ha i suoi abitanti; chi supera la soglia viene tolto quando nessuno lo vede |
| Personalizzazione anatomica | **IMPLEMENTATA** | Nuove parti al cambio di specie |
| Specializzazioni biologiche | **ASSENTE** | Sempre "nessuna" |
| Potenziamenti | **PARZIALE** | Grado fisso per mondo |
| Guardiani di zona (`GUARDIAN`) | **ASSENTE** | Modalità scritta ma mai creata |

### 9.5 Bot e giocatori: regole diverse

| Regola | Giocatore | Bot | Animale | Guardiano |
|---|---|---|---|---|
| Danno | ×1 | ×0,5 | ×0,45 | ×0,8 |
| Ricarica attacchi | ×1 | ×1,5 | ×1,5 | ×1,5 |
| Crescita dal cibo | `graze × appetito × razza` | senza questi fattori | idem | idem |
| Divorare | Dal rapporto del mondo | idem; erbivori da 12 volte | idem | idem |
| Divorare un giocatore | Sì | No | No | No |
| Potenziamenti | Comprati | Fissi per mondo | Fissi per mondo | Fissi per mondo |
| DNA ed esperienza | Sì | No | No | No |
| Regioni ostili | Consumano energia | No | No | No |
| Bonus di velocità crescendo (`stride`) | Intero | Metà (intero per rivali e assedianti) | Metà | Metà |
| Morte al primo colpo se molto più piccolo | No | Sì | Sì | No |

### 9.6 Difficoltà

`difficulty` scala abilità e livello dei bot: vale 1 nella partita normale e 0,6 nella prima immersione, che ha anche il triplo del cibo. Il giocatore non può sceglierla. L'unico adattamento automatico sono i **rivali dell'Oceano**.

---

## 10. Multiplayer e sistemi sociali

File: `scripts/networking/`. Documento: `NETWORKING.md`.

### 10.1 Architettura

| Voce | Valore |
|---|---|
| Modello | Server autorevole. Il client invia solo comandi |
| Chi fa da server | Il dispositivo del giocatore che ospita (partite aperte e tra amici) oppure un server dedicato (`server/server_main.gd`) |
| Frequenza | 20 passi al secondo; comandi ≤ 45 al secondo, richieste ≤ 8 al secondo |
| Latenza | Predizione del proprio movimento con correzione, altri interpolati con 110 ms di ritardo |
| Trasporti | Memoria, ENet (UDP), WebSocket, punto di appoggio (relay) |
| Collegamento tra case | Indirizzi diretti, STUN, UPnP, ventaglio di porte per reti mobili; il punto di appoggio non è pubblicato |
| Massimo giocatori | 16 dedicato, 8 partita aperta e rivali, 5 in squadra |

### 10.2 Chi decide che cosa

| Dato | Autorità |
|---|---|
| Posizione, massa, vita, energia, danni, cibo, eventi | Server |
| Statistiche | Server; il client le ricalcola uguali dal blueprint per la predizione |
| Validità del blueprint | Server (e backend nel dedicato) |
| DNA, esperienza, acquisti | Dedicato: backend. Offline e tra amici: dispositivo del giocatore |
| Parti possedute, livello, potenziamenti, cammino e massa di un ospite tra amici | **Dichiarati dall'ospite**, ripuliti nei valori possibili ma non verificabili |

### 10.3 Messaggi

| Messaggio | Contenuto |
|---|---|
| `INPUT` | Ultimi 3 comandi: direzione (2 byte), bit scatto, attacco, abilità 0–2 |
| `SNAP` | Per creatura 9 numeri in differenza: x, y, angolo, velocità, massa (logaritmica), vita (1/255), stati (8 bit), versione blueprint, bolle e segni (8 bit) |
| Stato proprio | Posizione, velocità, angolo, massa, vita, energia, DNA, XP, moltiplicatore di velocità, 4 ricariche |
| `INFO` | JSON raro: `i` id, `n` nome, `k` tipo, `l` livello, `p` party, `b` blueprint, `u` potenziamenti, `v` versione |
| `FOOD` | Celle da 300 u, solo differenze |
| `EVENT`, `BOARD`, `PARTY`, `GEOMETRY`, `REJECT` | Eventi, classifica, compagni, mondo esatto se le impronte non coincidono, rifiuto |

Interesse: ogni client riceve solo ciò che è entro la sua vista o i suoi sensi, più un margine di 260 u.

### 10.4 Sincronizzazione

| Che cosa | Come | Stato |
|---|---|---|
| Movimento | Predizione e correzione | **IMPLEMENTATA** |
| Dimensioni | Dalla massa, uguale per tutti | **IMPLEMENTATA** |
| Statistiche | Dal blueprint e dai gradi in `INFO` | **IMPLEMENTATA** |
| Combattimento | Il server decide; il proprio colpo si vede subito | **IMPLEMENTATA** |
| Personalizzazioni | Nuovo `INFO` quando cambia la versione del blueprint | **IMPLEMENTATA** |
| Mondi diversi nella stessa partita | Una simulazione per mondo | **IMPLEMENTATA** |

### 10.5 Party, cooperazione, amici

| Funzione | Regola | Stato |
|---|---|---|
| Party | Fino a 5; formato in partita, con codice o da lista amici | **IMPLEMENTATA** |
| Bonus esperienza | 10 / 15 / 20 / 25% con 2 / 3 / 4 / 5 compagni attivi entro 1.500 u | **IMPLEMENTATA**; la distanza non segue la grandezza del mondo |
| Fuoco amico | Spento | **IMPLEMENTATA** |
| Cura agli alleati | Abilità Rigenerazione, aura del simbiotico | **IMPLEMENTATA** |
| Guardiano condiviso | Premio per quota di danno, minimo 8% | **IMPLEMENTATA** |
| Condivisione di cibo o DNA | — | **ASSENTE** |
| Divisione della preda | — | **ASSENTE** |
| Rinascita vicino ai compagni | Sì | **IMPLEMENTATA** |
| Ping e messaggi rapidi | Ruota dei messaggi | **IMPLEMENTATA** |
| Chat libera | — | **ASSENTE** (scelta: solo messaggi pronti) |
| Amicizia e party chiesti in partita | Avviso valido 45 s, uno ogni 20 s | **IMPLEMENTATA** |
| Lista amici con codice, presenza, "Raggiungi" | Account in rete | **IMPLEMENTATA** |
| Classifica generale | Una per tutti i mondi | **IMPLEMENTATA** |
| Clan, scambi, doni | — | **ASSENTE** |

### 10.6 Disconnessioni e persistenza

- Caduta di rete: 10 s per accorgersene, 30 s di attesa per rientrare nella stessa creatura.
- Uscita di chi ospita: la partita passa a un altro con posizioni e masse conservate (**IMPLEMENTATA**, provata con tre giochi veri sullo stesso PC).
- Premi inviati a piccoli gruppi con numero progressivo: ripeterli non li raddoppia.
- Un account è presente in una sola partita per volta.
- Due case diverse su Internet: **NON VERIFICATA** da questo progetto con prove controllate.

### 10.7 Come sincronizzare nuovi caratteri genetici permanenti

Il modello da imitare è quello dei potenziamenti (`upgrades`), già completo in ogni strato:

| Passo | Dove | Che cosa fare |
|---|---|---|
| 1. Definizione | `data/balance.json` (o un nuovo `data/genetics.json` letto da `Catalog`) | Elenco dei caratteri, livelli, costi, effetti |
| 2. Regole pure | Nuova classe accanto a `scripts/evolution/upgrades.gd` | `clean`, `cost`, `apply(stats, caratteri, kind)` |
| 3. Profilo | `LocalAccount.d`, dizionario per `line` come `races` | Lettura tollerante dei vecchi salvataggi, unione tra due dispositivi in `CloudAccount` |
| 4. Ingresso in partita | `AccountBridge*` → `Session` → `SimCreature` | Passare i caratteri insieme ai gradi, ripulendoli per livello |
| 5. Effetto | `SimCreature.set_blueprint` dopo `Upgrades.apply` | Un solo punto |
| 6. Altri client | `INFO`: nuova chiave accanto a `u` | `GameClient._apply_info` applica la stessa funzione |
| 7. Aspetto | `CreatureMeshBuilder` / `CreatureView` | Se il carattere si deve vedere |
| 8. Backend | `backend/src/rules.js`, `economy.js`, colonna in `backend/sql/`, funzioni Supabase | Più `tests/unit/parity.mjs` |
| 9. Versioni | `net/protocol`, `Protocol.VERSION`, `net/meets` | Versioni diverse non si incontrano |

Effetti **a tempo o condizionati** (per esempio "nascosto", "in fotosintesi") richiedono invece uno stato visibile: gli 8 bit di `Flag` e gli 8 di `boost_bits` sono tutti occupati, quindi serve allargare `Q_SIZE` in `protocol.gd` e `snapshot_codec.gd`.

Attenzione alla predizione: se il carattere cambia velocità, accelerazione, consumo da scatto o corrente, il client deve ottenere lo stesso `speed_mult` (il server lo invia già nello stato proprio).

---

## 11. Interfaccia ed esperienza d'uso

Tutta l'interfaccia è costruita da codice con la libreria `scripts/ui/ui.gd` ("Aquatic Glass"). In questa sezione i percorsi `ui/…` partono da `scripts/`, quelli `hud/…` da `scripts/ui/`. Documento: `UI_DESIGN_SYSTEM.md`.

### 11.1 Sistema visivo

| Elemento | Valori |
|---|---|
| Colori | testo `#eafcff`, secondario `#9cc6d2`, tenue `#6f9dac`, accento `#5ff2dc`, accento 2 `#6cb8ff`, DNA `#8df5a6`, avviso `#ffc56b`, pericolo `#ff7f8a`, persone `#2f8bff`, inchiostro `#04202b`, fondo `#04141f` |
| Spazi | 4, 8, 12, 16, 24, 32, 48 |
| Raggi | 12, 18, 26, capsula |
| Testi | 54, 32, 22, 17, 15, 13 |
| Area minima al tocco | 54 |
| Vetro (`UI.Glass`) | CLEAR, DEEP, ACTIVE, SOLID; shader `glass` e `glass_lite` per i dispositivi deboli |
| Movimento | `UI.appear` (comparsa morbida), bolle e barre liquide, rispetto di "movimento ridotto" |
| Accessibilità | Scala testo e HUD, contrasto alto, colori alternativi, meno particelle e bagliori, mano sinistra |
| Qualità | Bassa, media, alta, ultra o automatica |

### 11.2 Schermate e pagine

| Schermata | Script | Funzione | Mobile |
|---|---|---|---|
| Avvio | `ui/screens/boot.gd` | Logo, sessione, filmato | sì |
| Primo avvio | `ui/screens/onboarding.gd` | Filmato, lingua, account, nome, **razza**, nome della specie, come si diventa forti, DNA, corpo | sì |
| Menu | `ui/screens/main_menu.gd` | Navigazione, acquario vivo | sì |
| Gioca | `ui/pages/play_page.gd` | Gioca, Amici, codice partita, mondo di partenza | sì |
| La mia specie | `ui/pages/creatures_page.gd` | Tre esseri, forme per mondo, confronto, cronologia, importa ed esporta | sì |
| Evoluzione | `ui/pages/evolution_page.gd` | Albero delle parti e gradi dei potenziamenti (sola lettura dal menu) | sì |
| Missioni | `ui/pages/missions_page.gd` | 60 missioni, 17 obiettivi | sì |
| Amici | `ui/pages/friends_page.gd` | Codice, richieste, presenza, Raggiungi | sì |
| Party | `ui/pages/party_page.gd` | Solo con server dedicato | sì |
| Negozio | `ui/pages/shop_page.gd` | Aspetto con DNA; pacchetti a pagamento mostrati solo su Android e **non attivi** | sì |
| Profilo | `ui/pages/profile_page.gd` | Statistiche, registro DNA, partite, classifiche, account | sì |
| Impostazioni | `ui/pages/settings_page.gd` | Audio, grafica, comandi, accessibilità | sì |
| Editor | `ui/screens/creature_editor.gd` | Creazione, modifica, metamorfosi | disposizione dedicata a dita |

### 11.3 In partita

| Elemento | Script | Mostra |
|---|---|---|
| Distintivo | `hud/player_badge.gd` | Creatura, livello, specie, taglia, progresso |
| Vita ed energia | `hud/life_bar.gd` | Numeri e barra liquida |
| Bolle dei comandi | `hud/ability_bar.gd`, `hud/touch_controls.gd` | Attacco con carica, scatto, 3 abilità, ricariche |
| Bolle attive | `hud/boost_row.gd` | Tempo rimasto |
| Passaggio | `hud/passage_chip.gd` | Quanto manca al mondo successivo; al tocco apre l'elenco |
| Informazioni nel mondo | `hud/world_overlay.gd` | Nomi, vita e attacco degli altri, danni, frecce, guida alla camera più vicina |
| Mappa | `hud/world_map.gd` | Minimappa e mappa grande |
| Richieste | `hud/ask_card.gd` | Amicizia e party |
| Messaggi rapidi | `hud/comm_wheel.gd` | Ruota |
| Tutorial | `hud/tutorial.gd` | 9 passi |
| Diagnostica | `hud/debug_overlay.gd` | F3 |

Finestre (`hud/world_panels.gd`): pausa, Camera Evolutiva (potenzia / cambia corpo), passaggio, mappa, chi c'è, morte, strumenti della sandbox, più missioni e impostazioni.

### 11.4 I punti richiesti

| Punto | Come funziona oggi | Limiti |
|---|---|---|
| Creazione della creatura | Editor completo, 13 categorie | La pagina Biologia è l'ultima delle categorie: le specializzazioni sono poco in vista |
| Scelta della dieta | Tre schede con pregi, difetti, avviso di scelta definitiva e conferma | Una sola schermata, senza prova pratica |
| Personalizzazione | Colori, motivi, materiali, skin | — |
| Evoluzione | Albero a nove rami, ricerca, filtri, anteprima | Mostra **parti**, non caratteri biologici |
| Passaggio di mondo | Bolla, elenco, indicazioni sulla mappa, gonfiamento, editor con elenco di ciò che manca | — |
| Statistiche | `StatsPanel` con confronto prima/dopo | Barre relative, non tutte le statistiche |
| DNA | Saldo sempre visibile nelle pagine, registro nel profilo | — |
| Abilità | Bolle con ricarica e tasto | Al massimo tre, legate all'ordine delle parti |
| Inventario | **ASSENTE** come zaino di oggetti: esistono solo le parti possedute, dentro l'editor | — |
| Party | Pannello "Chi c'è", richieste, compagni sulla mappa | — |
| Morte e rinascita | Causa, uccisore, riepilogo, quattro scelte | — |

### 11.5 Comandi

Tastiera e mouse (WASD o cursore, Spazio scatto, clic attacco, Q E R abilità, F interagisci, M mappa, J missioni, P party, C ruota, Tab classifica, Esc pausa, Y/N richieste), controller, tocco con leva e bolle spostabili. Tutti rimappabili. I controller veri sono **NON VERIFICATI**.

### 11.6 Che cosa riusare per l'aggiornamento biologico

| Serve | Componente esistente | Adattamento |
|---|---|---|
| **Albero evolutivo delle specializzazioni** | `EvolutionTree` (`ui/widgets/evolution_tree.gd`) + `data/tree.json` | Disegna rami da una cellula centrale, con ricerca, zoom e scelta. Oggi i nodi sono parti e `spec:<id>`: aggiungere un tipo di nodo e le dipendenze tra nodi, che ora non esistono |
| **Scelta della specializzazione** | `Onboarding._step_race` e `_choice_button` | Schede con pregi, difetti, avviso "definitiva" e conferma: è già il flusso giusto |
| Scheda di un carattere | `CreatureEditor._bio_card` | Già usata per le sei specializzazioni nella pagina Biologia |
| Carattere con grado | `UpgradesPage.card` | Icona, grado, costo, blocco per livello |
| Confronto effetti | `StatsPanel`, `Meter` | Prima e dopo |
| Finestra in camera | `WorldPanels.chamber` | Terza scelta accanto a "Potenzia" e "Cambia corpo" |
| Selettore tra pochi stati | `Segmented` | — |
| Contenitori | `UI.panel`, `UI.chip`, `UI.button`, `MenuPage` | — |
| Conferme e avvisi | `SceneManager.modal`, `confirm`, `toast` | — |
| Effetto attivo in partita | `BoostRow` / `HudBubble` | Una bolla che si accende quando la condizione è vera |

Regole da rispettare: solo componenti di `UI`, testi solo tramite chiavi (`tools/loc.py`), area al tocco ≥ 54, nessuna informazione affidata al solo colore.

---

## 12. Sistemi biologici presenti e predisposizione

| Sistema | Stato | Che cosa c'è oggi | Che cosa riusare per farlo bene |
|---|---|---|---|
| Fotosintesi | **PARZIALE** | Specializzazione: energia 2,6 × luce/s e massa, sempre attiva, uguale per tutte le razze | `_environment`, `light_level`; aggiungere "fermo" (`motion.vel`), luce per punto, parti fotosintetiche |
| Crescita passiva | **PARZIALE** | Solo fotosintesi e calore | `add_mass` applica già appetito e limiti del mondo |
| Filtrazione dell'acqua | **PARZIALE** | Specializzazione che allarga la bocca ×1,9; bocca `mouth_filter`. Non filtra senza bocconi | `filter_radius`; nuova resa in base a `density` della regione e alla velocità |
| Assorbimento di nutrienti disciolti | **ASSENTE** | — | Campo continuo deterministico in `WorldDef` + `_environment`; i residui delle morti come fonte |
| Cannibalismo | **PARZIALE** | Si può mangiare chiunque, senza riconoscere la propria specie | `blueprint.line`, `party`, archetipo dell'anima |
| Necrofagia | **PARZIALE** | I resti sono "carne" uguale alle altre | Nuovo tipo di alimento in `foods.json` e nuova voce nelle diete, con età del resto |
| Detritivoria | **IMPLEMENTATA** come resa | Specializzazione e bocche da detriti | Aumentare i detriti dove muoiono gli organismi |
| Parassitismo | **PARZIALE** | Cura pari al 55% del danno, vita −12% | Agganciarsi a un ospite: nuovo stato in `SimCreature`, posizione legata, flag di rete |
| Simbiosi | **PARZIALE** | Aura che cura i compagni entro 260 u, 1,2% al secondo | `grid.query`, `party`; per la simbiosi tra specie serve un'alleanza temporanea |
| Tossicità offensiva | **IMPLEMENTATA** | Stile `venom` | `wounds`, già con chi l'ha causato e resistenza |
| Tossicità difensiva | **ASSENTE** | Le spine restituiscono danno, non veleno; ingoiare una preda tossica non ha effetti | `_swallow` e `_land`: applicare una ferita a chi morde o ingoia |
| Mimetizzazione | **PARZIALE** | Solo contro i bot, solo tra le alghe e da piccoli | `shelter()`, `cover`, colori del blueprint contro quelli della regione. L'invisibilità come abilità è esclusa per scelta |
| Corazze | **IMPLEMENTATA** | Difesa per settore, abilità, potenziamento | — |
| Spine | **IMPLEMENTATA** | Danno riflesso per settore | — |
| Agguati | **ASSENTE** | — | `last_activity`, velocità, `cover`; moltiplicatore in `Strikes._land` come per `rush` |
| Perforazione difese | **IMPLEMENTATA** | Per stile di attacco | Estendibile a parti o caratteri |
| Caccia cooperativa | **ASSENTE** tra bot; **PARZIALE** tra giocatori | Party senza bonus di caccia | `damagers` conosce già chi ha partecipato |
| Territorialità | **PARZIALE** | I bot tornano a casa | `brain.home`, `hotspots`; modalità `GUARDIAN` già scritta |
| Migrazione | **PARZIALE** | Bot verso luoghi ricchi, evento migrazione | `Soul.goal` |
| Adattamento alla luce | **PARZIALE** | Vista e fotosintesi | `light_level` |
| Adattamento all'oscurità | **PARZIALE** | Statistica `dark` di occhi e organi: annulla la penalità di luce | Aggiungere vantaggi attivi, per esempio danno o velocità al buio |
| Adattamento alla profondità | **ASSENTE** | Non esiste la profondità | Nuovo campo deterministico |
| Alimentazione sui fondali | **ASSENTE** | Alcuni alimenti sono "da fondale" solo nell'aspetto | Campo "vicinanza al fondale" + etichetta sugli alimenti |
| Resistenza ambientale | **IMPLEMENTATA** | Statistica `resist` | Dividerla per tipo (calore, tossine, regione) richiede nuove statistiche |
| Efficienza metabolica | **IMPLEMENTATA** | Statistica `metabolism`, parti e razza | Oggi pesa poco nei primi quattro mondi (5.7) |
| Modificatori temporanei | **IMPLEMENTATA** | Bolle, ferite, rallentamenti, ricariche | Ognuno ha un campo suo: non c'è un sistema generico |
| Modificatori permanenti | **IMPLEMENTATA** | Potenziamenti, razza, parti | `Upgrades.apply` |
| Accumulo di modificatori | **PARZIALE** | Parti con curva; potenziamenti moltiplicati; specializzazione unica | Regola generale da definire: somma nella curva o moltiplicazione |
| Passive condizionali | **ASSENTE** | L'unica condizione è la regione vulcanica | Un valutatore di condizioni in `_environment` |

**Il tassello mancante più importante** è un sistema generico di *caratteri* con condizione, effetto, durata e livello. Oggi ogni effetto è una variabile dedicata in `CreatureStats` o `SimCreature`.

---

## 13. Bilanciamento attuale

### 13.1 Criticità confermate dal codice o dai calcoli

| # | Criticità | Prova | Peso |
|---|---|---|---|
| 1 | **Duplicazione di massa tra complici.** Chi divora un giocatore prende il 100% dei suoi punti; la vittima rinasce con il 60–75% (50% nell'Oceano). Ripetendo, la vittima scende verso la taglia iniziale ma cede ogni volta almeno quella (10 / 100 / 139 / 139 / 140 simulata). Nella Costa e nella Barriera, a chi è già abbastanza grande da ingoiare un complice bastano una o due ingestioni per arrivare alla taglia del passaggio. Il limite dei 300 s riduce DNA e XP, non la massa | `_take_all`, `reborn`; tabella 8.8 | Alto |
| 2 | **Punti da giocatori senza sconti**: né appetito, né crescita di razza, né tetto del 12% | `_take_all` | Alto |
| 3 | **Crescere rende più veloci** dal secondo mondo (`stride` 0,3 contro esponente 0,105); nell'Oceano fino a 3 volte la velocità di partenza | Tabella 5.6 | Alto |
| 4 | **Fame inutile nei primi quattro mondi**, mortale all'improvviso per i giganti dell'Oceano | Tabella 5.7 | Medio |
| 5 | **Ordine fisso delle razze in bocconi**: 1 : 2,9 : 4 in ogni mondo, mentre l'attacco del carnivoro vale ×2,2 | Tabella 3.4 | Medio |
| 6 | **Le razze sono identiche in vita, velocità, corazza e rigenerazione**: nessuna identità difensiva o di movimento | Tabella 3.2 | Medio |
| 7 | **Erbivoro senza ingestione**: da gigante non può sfruttare la taglia sulle prede | `_can_swallow` | Medio |
| 8 | **Termotrofo inutile dopo la Goccia** | `_environment`, `biomes.json` | Medio |
| 9 | **Fotosintesi sempre attiva** e senza condizioni; decisiva da neonati, irrilevante dopo | Tabella 4.10 | Medio |
| 10 | **Calamita che annulla la dieta** (efficienza minima 0,35) | `_pull` | Basso |
| 11 | **Bonus party entro 1.500 u in ogni mondo**, anche nell'Oceano dove si vede molto più lontano | `party/active_range` | Basso |
| 12 | **I bot non usano specializzazioni** e hanno danno dimezzato: chi si allena contro di loro non incontra le stesse regole | 9.5 | Medio |
| 13 | **Dati dichiarati dagli ospiti** nelle partite aperte: potenziamenti, livello, massa non verificabili | `account_bridge_friends.gd` | Alto per la correttezza online |
| 14 | **Potenziamenti senza tetto**: il freno è solo il prezzo, che esplode dopo il grado 100 | Tabella 5.9 | Medio |
| 15 | **Esperienza dei gradi di specie ripetibile** dopo ogni morte | `_player_progress` | Basso |
| 16 | **Combattimento di gruppo**: un guardiano cresce solo del 18% per ogni giocatore in più | `event_director.gd` | Basso |

### 13.2 Statistiche troppo o troppo poco influenti

| Statistica | Valutazione | Motivo |
|---|---|---|
| Danno | Molto influente | Curva alta (tetto 4), moltiplicata da razza, potenziamento, colpo potente |
| Velocità | Molto influente | Decide inseguimenti e fughe, cresce anche con la taglia |
| Vita | Influente | — |
| Difesa | Influente ma localizzata | Protegge solo i settori coperti |
| Vista | Influente all'inizio | Il cerchio iniziale copre meno di metà dello schermo |
| Energia, metabolismo | Poco influenti nei primi mondi | Riserva metabolica al 35% |
| Resistenza | Poco influente | Regioni ostili leggere, calore solo nella Goccia |
| Supporto | Poco influente | Solo cura e abilità di gruppo |
| Stabilità | Poco influente | Correnti normali da 9 a 42 u/s contro velocità di 120–450 |
| Campo visivo (`fov`) | Nullo per i giocatori | Serve solo ai bot |
| `filter` | Nullo | Nessun codice lo legge |

### 13.3 Limiti ai moltiplicatori

| Moltiplicatore | Limite |
|---|---|
| Statistiche da parti | Curve con tetto (tabella 4.5) |
| Difesa | 62%, 88% con abilità |
| Resistenza | 85% |
| Risucchio | 80% |
| Rallentamento da parti | 50% |
| Efficienza di un alimento | 2,6 |
| Moltiplicatore di velocità da taglia | 0,35–4 |
| Potenziamenti attacco, vita, corazza | **Nessuno** oltre il livello dell'account |
| Cumulo turbo × slancio × scatto | **Nessuno**: 1,42 × 1,6 × 1,62 = 3,7 volte |

### 13.4 Accumulo di bonus permanenti

Al grado 100 in ogni ramo un giocatore ha attacco ×3, vita ×3, danno subìto ÷2: contro un pari taglia senza potenziamenti il vantaggio complessivo è circa **18 volte** (3 × 3 × 2). Il costo per arrivarci è di circa 124.000 DNA per ramo. Nuovi caratteri permanenti che moltiplicano le stesse statistiche peggiorerebbero questo divario: conviene che agiscano **dentro le curve** o in condizioni precise.

### 13.5 Ipotesi da verificare giocando

| Ipotesi | Perché resta aperta |
|---|---|
| L'erbivoro è la razza più forte nel lungo periodo | I giocatori automatici mostrano distanze più piccole del rapporto teorico: erbivoro 497/487 punti, onnivoro 472/413, carnivoro 370/316 in 10 minuti nella Goccia |
| Il carnivoro domina tra persone | Uccide in circa 4,5 colpi contro 10, ma serve una prova con persone |
| Le specializzazioni sono poco scelte | Nessun dato d'uso raccolto |
| Il cibo è percepito come troppo scarso o troppo abbondante | Cambiato più volte su indicazione del proprietario |
| La durata dei mondi è quella giusta | Misurata solo con giocatori automatici |
| Il divario di potenziamenti rovina le partite aperte | Dipende dai livelli reali dei giocatori |

---

## 14. Architettura tecnica e compatibilità

### 14.1 Flusso di un passo di simulazione (`SimWorld.tick`, 20 volte al secondo)

1. griglia di vicinanza ricostruita;
2. creature lontane messe a turno;
3. decisioni (`AiBrain.update`);
4. movimento dei bot (i giocatori si muovono quando arriva il comando);
5. raccolta del cibo e calamita;
6. contatti e ingestioni automatiche;
7. colpi in corso (`Strikes.resolve`);
8. vita, energia, ferite, ambiente (`_vitals`, `_environment`, `_player_progress`);
9. nubi, eventi, cibo, popolazione.

Costo misurato: da 2,6 ms (Goccia) a 3,8 ms (Oceano) per passo, con picco di 16 ms, su un PC da gioco. Budget disponibile: 50 ms.

### 14.2 Tutti gli script

Righe, classe, responsabilità, funzioni e variabili pubbliche, dipendenze da altre classi del progetto (estratte dai file).

#### `scripts/ai/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `ai_brain.gd` | AiBrain | 371 | Utility AI. Ogni organismo decide a intervalli irregolari usando solo ciò che può percepire: raggio e campo visivo derivano dalle sue statistiche, la vegetazione lo inganna. | `on_hurt`, `lure`, `travel`, `update` | `mode`, `goal`, `home`, `target_id`, `target_pos`, `aggression`, `curiosity`, `prudence`, `territorial`, `cooperation`, `skill` | Catalog, SimCreature, SimWorld, Strikes |

#### `scripts/audio/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `audio_manager.gd` | AudioManager | 168 | Bus audio, musica a strati, ambienti per bioma ed effetti. Tutti i suoni sono generati da tools/gen_audio.py. | `ui`, `sfx`, `at`, `music`, `ambience`, `warm`, `set_danger` | — | Catalog, SettingsManager, WorldDef |

#### `scripts/core/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `account_manager.gd` | AccountManager | 384 | Punto unico per profilo, creature, DNA e progressi. Si gioca sul profilo di questo dispositivo, che l'account in rete (CloudAccount) tiene al sicuro. Se è configurato un server dedicato il profilo sta invece nel suo backend: l'interfaccia riceve sempre lo stesso formato. | `dedicated`, `backend_url`, `check_backend`, `owned`, `level`, `line`, `race`, `upgrades`, `dna`, `stage_open`, `size_in`, `keep_size`, `form_for`, `creature` e altre 24 | `session_path`, `mode`, `profile`, `local`, `api`, `cloud`, `friends`, `online_ready` | BackendLink, Blueprint, Catalog, Cloud, CloudAccount, CloudFriends, LocalAccount, Progression, SettingsManager |
| `catalog.gd` | Catalog | 152 | Accesso statico ai dati di gioco (res://data/*.json). Gli stessi file sono letti dal backend Node: sono l'unica fonte di verità per i numeri. | `load_all`, `num`, `stage`, `biome_in`, `biomes_of`, `part`, `parts_in`, `starter_items`, `item_info` | `balance`, `parts`, `foods`, `food_ids`, `biomes`, `biome_ids`, `patterns`, `materials`, `palettes`, `missions`, `abilities`, `attacks` e altre 8 | PartDef |
| `local_account.gd` | LocalAccount | 465 | Profilo di gioco salvato su questo dispositivo: funziona sempre, anche senza rete. Con un account in rete CloudAccount ne tiene una copia. Applica le stesse regole del backend. | `exists`, `load_from_disk`, `read`, `line_in_use`, `cloud_doc`, `set_aside`, `remove_from_disk`, `save_to_disk`, `create`, `fresh`, `level`, `owned`, `record`, `add_xp` e altre 12 | `testing_path`, `path`, `d` | Blueprint, Catalog, MissionRules, Progression, Upgrades |
| `localization_manager.gd` | LocalizationManager | 91 | Lingua attiva. I testi stanno in locale/strings.csv; l'interfaccia usa solo chiavi. | `current`, `chosen`, `apply`, `choose`, `number`, `short`, `duration` | — | SettingsManager |
| `scene_manager.gd` | SceneManager | 301 | Navigazione tra schermate, transizioni, finestre modali e notifiche. | `go`, `reload`, `modal`, `close`, `close_all`, `has_modal`, `confirm`, `toast`, `check`, `quit_game` | `current_id`, `current` | AccountManager, AudioManager, FitScroll, LocalizationManager, NetworkManager, PartyManager, PortOpener, SettingsManager, UI, WorldMap |
| `settings_manager.gd` | SettingsManager | 268 | Impostazioni persistenti, profili di qualità e comandi rimappabili. | `read`, `quality_name`, `write`, `save`, `reset_group`, `apply_scale`, `safe_edges`, `uses_touch`, `binding`, `rebind`, `reset_bindings`, `key_label` | `values`, `persist`, `pretend` | UI |
| `store.gd` | Store | 77 | Acquisti con denaro reale: esistono solo su Android, con Google Play. Su PC non compare alcuna proposta. Finché Google Play Billing non è collegato buy() lo dichiara e basta: niente addebiti, niente accrediti. | `offers`, `levels_for`, `propose`, `pack_row`, `packs_for`, `buy` | — | AudioManager, Blueprint, Catalog, LocalizationManager, MenuPage, Progression, SceneManager, UI |

#### `scripts/creatures/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `blueprint.gd` | Blueprint | 619 | Blueprint versionato di una creatura. I dati restano un Dictionary JSON-compatibile: questa classe contiene creazione, migrazione, sanificazione, validazione ed espansione. Le statistiche non vengono mai serializzate: sono sempre ricalcolate (vedi StatsCalculator). | `default_creature`, `on_path`, `new_id`, `new_part`, `palette_colors`, `dress`, `migrate`, `sanitize`, `sanitize_nodes`, `place`, `expand`, `symmetry_spots`, `instance_weight`, `part_complexity` e altre 17 | — | Catalog, PartDef, PartInstance, Progression |
| `body_shape.gd` | BodyShape | 202 | Geometria del corpo derivata dai nodi di controllo. Spazio locale: testa verso +X, origine nel baricentro. t = 0 punta della testa, 1 punta della coda; s = -1 fianco sinistro (alto a schermo), +1 fianco destro. | `build`, `frame_at`, `point_at`, `dir_at`, `project`, `contains`, `outline` | `row_center`, `row_fwd`, `row_wl`, `row_wr`, `row_t`, `row_cap`, `node_pos`, `length`, `area`, `max_width`, `bound`, `hit_centers` e altre 1 | — |
| `creature_generator.gd` | CreatureGenerator | 323 | Genera creature casuali ma credibili, nei limiti di complessità del livello dato. Usato da bot, fauna ed editor (generazione casuale). | `random`, `evolve`, `random_name` | — | Blueprint, Catalog, PartDef, Progression |
| `creature_mesh_builder.gd` | CreatureMeshBuilder | 481 | Costruisce un'unica ArrayMesh per corpo e parti: una creatura = un draw call. Tutta l'animazione avviene in creature.gdshader grazie agli attributi custom:   CUSTOM0 = (tipo, t di ancoraggio, fase, ampiezza flessione)   CUSTOM1 = corpo: (offset laterale, n.x, n.y, largh. locale) \| parti: (ancora.x, ancora.y, angolo, extra) extra = stile + 10 * variante + 0.9 * luminosità (per MANDIBLE: verso di rotazione) | `build` | — | Blueprint, BodyShape, PartDef, PartInstance |
| `creature_stats.gd` | CreatureStats | 144 | Statistiche derivate da un blueprint. Moltiplicatori indipendenti dalla massa + funzioni di scala. | `radius`, `body_scale`, `heft`, `max_speed`, `turn_rate`, `power`, `max_health`, `max_energy`, `upkeep_per_s`, `attack_power`, `perception`, `field`, `lens`, `feel` | `speed`, `accel`, `agility`, `stability`, `health`, `energy`, `regen`, `upkeep`, `damage`, `armor`, `styles`, `growth` e altre 31 | Catalog |
| `creature_view.gd` | CreatureView | 147 | Rappresentazione animata di una creatura. Non contiene logica di gioco: riceve blueprint e stato di movimento e li traduce in uniform dello shader. | `set_blueprint`, `refresh_look`, `set_quality`, `set_fade`, `hurt`, `open_mouth`, `celebrate`, `dissolve`, `is_dissolved`, `animate` | `blueprint`, `shape`, `stats`, `detail`, `look_target`, `ambient`, `preview` | BodyShape, Catalog, CreatureMeshBuilder, CreatureStats, StatsCalculator |
| `part_def.gd` | PartDef | 59 | Definizione immutabile di un componente biologico del catalogo. | `from_dict`, `fits`, `title_key`, `p` | `id`, `category`, `shape`, `cost`, `complexity`, `rarity`, `level`, `zone`, `layer`, `cosmetic`, `ability`, `stats` e altre 7 | — |
| `part_instance.gd` | PartInstance | 21 | Copia concreta di una parte dopo l'espansione della simmetria. | — | `def`, `index`, `t`, `s`, `flip`, `rot`, `scale`, `len`, `wid`, `curve`, `variant`, `color` e altre 5 | PartDef |
| `stats_calculator.gd` | StatsCalculator | 149 | Da blueprint a CreatureStats. Rendimenti decrescenti per ogni statistica e compromessi legati alla forma. | `compute`, `sector_of`, `summary` | — | Blueprint, BodyShape, Catalog, CreatureStats |

#### `scripts/evolution/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `editor_model.gd` | EditorModel | 381 | Stato dell'editor: blueprint in lavorazione, selezione, cronologia e regole di validità. Non conosce l'interfaccia: tutte le modifiche passano da edit(). | `load_blueprint`, `edit`, `end_group`, `undo`, `era`, `flagged`, `swap_out`, `grow`, `suggest`, `shapes`, `redo`, `can_undo`, `can_redo`, `is_dirty` e altre 24 | `race`, `bp`, `baseline`, `owned`, `level`, `dna`, `selection`, `node`, `snap`, `shape` | AccountManager, Blueprint, BodyShape, Catalog, CreatureGenerator, PartDef, Progression |
| `progression.gd` | Progression | 175 | Curve di livello e limiti derivati. Funzioni pure, identiche a backend/src/rules.js. | `xp_for_level`, `level_from_xp`, `level_progress`, `creature_level`, `complexity_limit`, `cosmetic_limit`, `creature_slots`, `lines`, `line_of`, `beings`, `has_room`, `level_up_dna`, `tier_of`, `species_count` e altre 8 | — | Catalog |
| `upgrades.gd` | Upgrades | 88 | Potenziamenti comprati con il DNA: ogni famiglia di parti ha un grado, senza un tetto fisso ma mai oltre il livello dell'account. Il costo di ogni grado cresce, l'effetto vale per tutte le forme e in tutti i mondi. Stesse formule in backend/src/rules.js. | `track_of`, `cost`, `ready`, `affordable`, `gain`, `clean`, `apply`, `wild` | — | Catalog, CreatureStats, SimCreature |

#### `scripts/gameplay/sim/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `event_director.gd` | EventDirector | 382 | Eventi e minigiochi decisi dal server. Ogni evento ha posizione, raggio e durata; i minigiochi hanno anche un punteggio per ogni partecipante, un minimo da raggiungere e premi per i primi arrivati. Nascono in un punto qualunque della mappa e lì aspettano: cominciano quando qualcuno ci arriva, oppure svaniscono. | `update`, `start`, `public_info`, `ate`, `caught`, `doubles`, `visibility_at` | `enabled`, `active` | AiBrain, Catalog, CreatureGenerator, SimCreature, SimWorld |
| `food_field.gd` | FoodField | 75 | Alimenti in struttura ad array, indicizzati a celle. Le celle sono anche l'unità di interest management: il server invia il contenuto di una cella quando entra in vista. | `cell_of`, `add`, `remove`, `flush`, `ids_near` | `pos`, `type`, `value`, `alive`, `count`, `cells`, `added`, `removed` | — |
| `motion.gd` | Motion | 41 | Integrazione del moto condivisa da server e predizione client. Nessun accesso a stato globale mutabile. | `step`, `speed_mult_turn` | — | Catalog, CreatureStats, WorldDef |
| `passage.gd` | Passage | 80 | Che cosa serve per passare al mondo successivo: la taglia, tutte le regioni, un certo numero di luoghi e di sfide. Regioni, luoghi e sfide restano al giocatore anche se muore o esce; chi ha già superato un mondo ha bisogno solo della taglia. Il cammino è un dizionario {"b": {regione: true}, "z": luoghi, "g": sfide, "free": già superato}. | `empty`, `from_stats`, `all`, `clean_all`, `clean`, `progress`, `open`, `told`, `share` | — | Catalog, SimCreature, WorldDef |
| `pastures.gd` | Pastures | 311 | Il cibo appartiene al posto, non a chi gioca. La mappa è divisa in appezzamenti: molti quasi vuoti, qualcuno ricco, e i luoghi segnati sulla mappa hanno di più. Ciò che si mangia ricresce piano: chi resta fermo resta a digiuno. | `plot_of`, `busy`, `tick`, `survey`, `richness`, `plenty`, `open_next`, `count`, `welcome` | `side`, `plots` | Catalog, FoodField, SimCreature, SimWorld |
| `population.gd` | Population | 447 | Chi vive nel mondo, ovunque sia. Ogni concorrente e ogni branco ha un posto suo nella mappa, viaggia per conto suo e ci resta anche quando nessuno lo guarda. Vicino a un giocatore diventa una creatura vera, lontano da tutti torna un appunto di poche righe. | `busy`, `waiting`, `populate`, `look`, `tick`, `arrive`, `settle`, `lost`, `top`, `above`, `match_rivals` | `bots`, `herds`, `zones`, `want_bots`, `want_herds` | AiBrain, Catalog, CreatureGenerator, CreatureStats, SimCreature, SimWorld, StatsCalculator |
| `sim_creature.gd` | SimCreature | 190 | Stato autorevole di un organismo nella simulazione. | `pos`, `era`, `radius`, `set_blueprint`, `reset_life`, `count`, `count_max`, `base_mult`, `speed_mult`, `flags`, `boosted`, `boost_bits`, `shelter` | `id`, `kind`, `name`, `account`, `party`, `level`, `blueprint`, `bp_version`, `upgrades`, `grade`, `stats`, `motion` e altre 64 | AiBrain, Catalog, CreatureStats, Motion, Passage, Population, StatsCalculator, Strikes, Upgrades |
| `sim_world.gd` | SimWorld | 1.212 | Simulazione autorevole dell'ecosistema. Nessuna dipendenza da nodi, rete o interfaccia: la usano sia il server dedicato sia la modalità offline, attraverso GameServer. | `fill`, `filling`, `shown`, `neighbours`, `adopt`, `add_player`, `remove_creature`, `spawn_point`, `random_open_pos`, `bubble`, `scatter`, `near_hotspot`, `spawn_custom`, `swell` e altre 27 | `world`, `time`, `tick_count`, `creatures`, `foods`, `grid`, `events`, `rng`, `out`, `eaten`, `clouds`, `wild` e altre 11 | AiBrain, Catalog, CreatureGenerator, CreatureStats, EventDirector, FoodField, Motion, Passage, Pastures, Population, Progression, SimCreature, SpatialHash, StatsCalculator, Strikes, Upgrades, WorldDef |
| `spatial_hash.gd` | SpatialHash | 33 | Griglia uniforme ricostruita a ogni tick per le query di prossimità tra creature. | `clear`, `insert`, `query` | `cell` | SimCreature |
| `strikes.gd` | Strikes | 188 | Attacchi. Ogni colpo è voluto: premere dà un colpo subito, tenere premuto carica quello potente, che parte al rilascio. Il tipo di colpo dipende dalle parti montate (data/attacks.json); chi ne ha più di uno li alterna. | `hold`, `charge`, `style_of`, `impulse`, `rest`, `cost`, `launch`, `resolve`, `bleed` | — | Catalog, CreatureStats, SimCreature, SimWorld, StatsCalculator, WorldDef |
| `world_def.gd` | WorldDef | 543 | Mondo statico generato da (seme, bioma, raggio, stadio). Deterministico: server e client costruiscono la stessa geometria senza trasmetterla, anche su dispositivi diversi (telefono, Windows, Mac, browser). Per questo ogni posizione è arrotondata a una griglia esatta e ogni confronto usa numeri doppi: seno e coseno possono differire nell'ultima cifra da un sistema all'altro, un quarto di unità no. | `generate`, `regions`, `view_half`, `sight_scale`, `pack`, `with_geometry`, `cell_of`, `biome_at`, `biome_blend`, `current_at`, `within`, `is_open`, `resolve`, `rocks_near` e altre 5 | `seed_value`, `stage`, `scale`, `view`, `lens`, `widen`, `start_mass`, `main_biome`, `radius`, `sites`, `rocks`, `thickets` e altre 10 | Catalog, Protocol |

#### `scripts/gameplay/view/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `creature_layer.gd` | CreatureLayer | 170 | Traduce le entità di rete in creature animate. Nessuna regola di gioco: solo aspetto. | `setup`, `body`, `die`, `gulp`, `reset`, `update` | `client`, `bodies`, `swell`, `light` | CreatureView, GameClient, SettingsManager, SimCreature, UI |
| `distant_giants.gd` | DistantGiants | 96 | Chi vive negli stadi successivi, visto da qui: sagome enormi che passano sul fondo, molto più lontane di tutto il resto. Sono solo sfondo: non mordono e non si mordono. Se in partita c'è qualcuno più avanti, la sagoma è proprio la sua. | `update` | `client`, `list` | Catalog, CreatureGenerator, CreatureView, GameClient, SettingsManager, UI |
| `food_view.gd` | FoodView | 71 | Tutto il cibo visibile in un'unica chiamata di disegno. Gli slot liberi vengono riutilizzati. | `add`, `remove`, `set_grow`, `color_of` | — | Catalog, SettingsManager, WorldDecor |
| `fx_layer.gd` | FxLayer | 167 | Particelle leggere (un solo MultiMesh), onde circolari e nubi temporanee. | `burst`, `swallow`, `ring`, `strike`, `cloud` | `budget` | CreatureLayer, SettingsManager, WorldDecor |
| `player_controls.gd` | PlayerControls | 137 | Unifica mouse, tastiera, controller e touch in direzione, scatto e azioni. | `stick`, `update`, `vibrate` | `client`, `touch`, `to_screen`, `layer`, `body_px`, `enabled`, `device`, `moved` | CreatureLayer, GameClient, SettingsManager, SimCreature, TouchControls |
| `ring_course.gd` | RingCourse | 74 | Percorso di anelli: quello da raggiungere pulsa in oro, i passati restano accennati. | `passed`, `next` | `event`, `points` | UI |
| `world_decor.gd` | WorldDecor | 285 | Fondale del mondo: rocce, rifugi vegetali, piante sparse, Camere Evolutive, sorgenti termiche. Tutto deriva da WorldDef, quindi è identico per ogni client connesso allo stesso server. | `quad`, `strip`, `patch`, `build`, `stream`, `update`, `set_chamber` | `front`, `far`, `chambers`, `world` | Catalog, SettingsManager, UI, WorldDef |
| `world_screen.gd` | WorldScreen | 1.497 | Schermata di gioco: collega sessione di rete, resa del mondo, comandi e interfaccia. Args: {play:{stage}} \| {online, prefs} \| {friends:{code, coop, biome}} \| {offline:{...}} \| {sandbox, blueprint, back} ; tutorial | `rebuild`, `back_to_editor`, `to_screen`, `open_panel`, `guide_to`, `close_panel`, `asked_key`, `asked`, `ask`, `leave_party`, `edit_touch`, `open_editor`, `open_morph`, `respawn` e altre 1 | `client`, `controls`, `overlay`, `creatures`, `panel_id` | AccountManager, AskCard, AudioManager, Blueprint, BoostRow, Catalog, CommWheel, CreatureDisplay, CreatureEditor, CreatureLayer, DebugOverlay, DistantGiants, FoodView, FxLayer, GameClient, GameHud, GlassPanel, LocalNet, LocalizationManager, MenuPage, MissionRules, NetworkManager, Passage, PassageChip, PlayerControls, Progression, RingCourse, SceneManager, SettingsManager, SimCreature, SimWorld, Strikes, TouchControls, Tutorial, UI, Upgrades, WaterBackground, WorldDecor, WorldMap, WorldOverlay, WorldPanels |

#### `scripts/missions/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `mission_rules.gd` | MissionRules | 55 | Periodi e rotazione delle missioni. Gemello di missionPeriod/dailyMissions in backend/src/rules.js. | `day`, `period`, `daily`, `active`, `seconds_left`, `shown_progress` | `live` | Catalog |

#### `scripts/networking/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `account_bridge.gd` | AccountBridge | 45 | Confine tra server di gioco e dati persistenti. Tutti i metodi sono asincroni (await). Il server non accetta mai blueprint, saldo o livello dichiarati dal client: li chiede qui. | `authenticate`, `commit`, `fetch_creature`, `report`, `notify_leave`, `owner`, `relays`, `persistent` | — | — |
| `account_bridge_ephemeral.gd` | AccountBridgeEphemeral | 45 | SOLO SVILUPPO: server senza backend. Gli ospiti entrano con un blueprint verificato contro l'inventario iniziale più 2.000 DNA di acquisti. Nessuna progressione viene salvata. | `authenticate`, `fetch_creature`, `commit`, `notify_leave` | — | AccountBridge, Blueprint, Catalog |
| `account_bridge_friends.gd` | AccountBridgeFriends | 114 | Partite ospitate da un giocatore. Ogni amico porta la propria creatura e riceve le proprie ricompense, che vengono salvate sul SUO dispositivo: l'host non conserva dati degli altri. Il blueprint è verificato con le regole complete, ma inventario e livello sono dichiarati dal client: chi modifica il gioco può quindi avere parti non sue. | `authenticate`, `fetch_creature`, `commit`, `clean_reward`, `owner`, `relays`, `persistent` | `coop`, `trust_mass_until`, `roster` | AccountBridge, AccountManager, Blueprint, Catalog, Passage, Protocol, Upgrades |
| `account_bridge_http.gd` | AccountBridgeHttp | 60 | Ponte verso il backend online: biglietti monouso, ricompense idempotenti, creature salvate. | `authenticate`, `fetch_creature`, `commit`, `report`, `notify_leave`, `persistent` | — | AccountBridge, BackendLink, Blueprint, Passage |
| `account_bridge_local.gd` | AccountBridgeLocal | 26 | Ponte per le partite offline: usa la creatura attiva del giocatore. Con il profilo locale i progressi vengono salvati; con un account online la partita è un allenamento. | `authenticate`, `fetch_creature`, `commit`, `persistent` | — | AccountBridge, AccountManager, Blueprint, Passage |
| `backend_link.gd` | BackendLink | 48 | Client HTTP JSON verso il backend. Usato dal gioco (token di sessione) e dal server (segreto). | `call_api`, `fetch`, `post`, `internal` | `base_url`, `token`, `server_secret` | — |
| `cloud.gd` | Cloud | 56 | Chiamate alle funzioni pubbliche di Supabase: rubrica delle partite e account in rete. La chiave in data/rooms.json è pubblica: permette solo di chiamare le funzioni mv_*. | `config`, `learn`, `call_fn` | — | Catalog |
| `cloud_account.gd` | CloudAccount | 366 | Account in rete (Supabase): nome utente, password e una copia dei progressi. Si gioca sempre sul profilo di questo dispositivo, che funziona anche senza rete; la copia si aggiorna appena possibile. | `linked`, `resume`, `touch`, `hurry`, `pull`, `download`, `push`, `contains`, `keep_remote`, `keep_device`, `register`, `login`, `recover`, `logout` e altre 3 | `username`, `state`, `remote` | AccountManager, Blueprint, Cloud, LocalAccount, NetworkManager |
| `cloud_friends.gd` | CloudFriends | 186 | Amici dell'account in rete: codice amico, richieste e chi sta giocando adesso. Il codice amico si può dare a tutti; il codice di recupero della password è un'altra cosa. | `usable`, `shown_code`, `watch`, `expect`, `refresh`, `add`, `accept`, `remove`, `join` | `code`, `friends`, `incoming`, `outgoing`, `known`, `error` | AccountManager, Blueprint, Catalog, Cloud, CloudAccount, FriendsRoom, NetworkManager, PlayPage, Progression, SceneManager, UI |
| `friends_room.gd` | FriendsRoom | 321 | Partita ospitata da un giocatore. Con un codice (amici) il primo che entra ospita e gli altri si collegano a lui; con play() si entra nella partita aperta di chi sta già giocando oppure se ne apre una. Il servizio esterno fa solo da rubrica (chi ospita e a quale indirizzo): il gioco passa da un dispositivo all'altro. | `clean_code`, `random_code`, `enter`, `succeed`, `play`, `leave` | `code`, `role`, `host_name`, `listed`, `port`, `count`, `home`, `asleep`, `missed` | Blueprint, Catalog, Cloud, HostFinder, LocalNet, NatProbe, PortFan, PortOpener, Protocol, SettingsManager, Transport, TransportPeer, TransportRelay |
| `game_client.gd` | GameClient | 792 | Client di gioco: handshake, input, predizione del proprio organismo, riconciliazione e interpolazione delle entità remote. Nessun rendering: la vista legge da qui. | `start_local`, `start_url`, `start_transport`, `stop`, `request`, `next_press`, `attack`, `charge`, `attack_rest`, `ability`, `shown_mass`, `server_time`, `debug_drop`, `people` e altre 3 | `phase`, `world`, `stage`, `path`, `morph`, `my_id`, `borrowed`, `entities`, `food_pos`, `food_type`, `food_value`, `board` e altre 29 | Blueprint, Catalog, CreatureStats, FoodField, Motion, Passage, Protocol, SimCreature, SnapshotCodec, StatsCalculator, Strikes, Transport, TransportLag, TransportPeer, TransportRelay, Upgrades, WorldDef |
| `game_server.gd` | GameServer | 1.094 | Server di gioco autorevole: sessioni, input, interest management, snapshot e ricompense. Indipendente dal trasporto e dalla persistenza (Transport e AccountBridge). | `setup`, `world_at`, `max_players`, `player_count`, `held`, `farewell`, `shutdown`, `metrics` | `sims`, `sim`, `transport`, `bridge`, `config`, `match_id`, `sessions`, `draining`, `paused`, `stats` | AccountBridge, AiBrain, Blueprint, Catalog, CreatureGenerator, FoodField, FriendsRoom, Passage, Protocol, Session, SimCreature, SimWorld, SnapshotCodec, Strikes, Transport, Upgrades, WorldDef |
| `host_finder.gd` | HostFinder | 188 | Come un ospite raggiunge chi ospita: indirizzi diretti in ordine, passaggi multipli se una delle due reti cambia porta a ogni destinazione (PortFan), infine il punto di appoggio (TransportRelay). | `way_to`, `same_net`, `run`, `candidates` | `stopped`, `way` | FriendsRoom, PortFan, TransportPeer, TransportRelay |
| `local_net.gd` | LocalNet | 36 | iPhone: per parlare con i dispositivi della stessa Wi-Fi serve il permesso «Rete locale». La domanda del sistema compare al primo pacchetto e ferma il gioco: la si provoca prima di cercare le partite, così non cade nel mezzo di un collegamento. | `is_home`, `ask` | `blocked` | SettingsManager |
| `nat_probe.gd` | NatProbe | 110 | Scopre con quale indirizzo la porta UDP locale è vista da Internet (STUN, RFC 5389). Va eseguito PRIMA di aprire ENet sulla stessa porta: il router mantiene la stessa associazione. | `free_port`, `discover`, `request`, `parse`, `global6`, `local_addresses` | — | — |
| `network_manager.gd` | NetworkManager | 366 | Avvia e chiude le sessioni di gioco. Offline e sandbox usano lo stesso GameServer dell'online. "Gioca" (start_play) entra nella partita aperta di un altro giocatore oppure ne apre una; senza rete si gioca da soli. | `version`, `start_offline`, `start_sandbox`, `start_online`, `is_shared`, `is_host`, `can_hold`, `is_open`, `can_open`, `can_share`, `start_play`, `start_friends`, `stop` | `kind`, `client`, `server`, `server_info`, `room`, `heir`, `known_pings` | AccountBridgeFriends, AccountBridgeLocal, AccountManager, Catalog, Cloud, FriendsRoom, GameClient, GameServer, PartyManager, Passage, SettingsManager, Transport, TransportLocal, TransportMux, TransportRelay |
| `port_fan.gd` | PortFan | 102 | Collegamento diretto tra una rete che cambia porta a ogni destinazione (i dati mobili) e una che non la cambia (quasi tutte quelle di casa). Dalla prima partono molti passaggi insieme verso l'altra (PortFan); l'altra bussa a tante porte della prima finché ne trova uno (PortFan.Knock). Trovato il passaggio, il gioco usa proprio quella porta: nessun servizio in mezzo. | `open`, `poll`, `close` | `ip` | — |
| `port_opener.gd` | PortOpener | 69 | Chiede al router (UPnP) di aprire una porta UDP per la durata della partita. Tutto in un thread: la ricerca del router può richiedere qualche secondo. | `possible`, `open`, `close_later`, `finish`, `close` | `external` | — |
| `protocol.gd` | Protocol | 97 | Formato dei messaggi. Binario per i flussi ad alta frequenza, JSON per i messaggi rari. | `team_id`, `pack_json`, `unpack_json`, `quantize`, `dequantize_pos`, `quantize_mass`, `dequantize_mass`, `view_half` | — | Catalog, SimCreature |
| `session.gd` | Session | 63 | Stato di un client connesso, lato server. | `forget_view` | `peer`, `phase`, `account`, `display`, `level`, `party`, `blueprint`, `upgrades`, `creature`, `stage`, `morph`, `near` e altre 33 | Protocol, SimCreature |
| `snapshot_codec.gd` | SnapshotCodec | 121 | Codifica delta degli snapshot rispetto all'ultimo confermato dal client. | `encode`, `decode` | — | Protocol |
| `transport.gd` | Transport | 31 | Astrazione di trasporto. La logica di gioco non sa se sotto c'è memoria locale, ENet o WebSocket. I pacchetti ricevuti vengono accodati in inbox come [peer, bytes]. | `poll`, `send`, `kick`, `close`, `status` | `inbox`, `joined`, `left`, `bytes_out`, `bytes_in` | — |
| `transport_lag.gd` | TransportLag | 65 | Involucro di debug: latenza, jitter e perdita simulati in entrambe le direzioni. | `poll`, `send`, `close`, `status` | `link`, `latency_ms`, `jitter_ms`, `loss` | Protocol, Transport |
| `transport_local.gd` | TransportLocal | 38 | Coppia di estremità in memoria, per la modalità offline e i test. | `pair`, `send`, `close`, `status` | `other` | Transport |
| `transport_mux.gd` | TransportMux | 58 | Unisce più trasporti in un unico spazio di id: client ENet e WebSocket condividono la stessa simulazione. | `add`, `poll`, `send`, `kick`, `close` | — | Transport |
| `transport_peer.gd` | TransportPeer | 99 | Trasporto su MultiplayerPeer: ENet (nativi) o WebSocket (browser e reti restrittive). Il MultiplayerPeer è usato come semplice canale a pacchetti, senza RPC di Godot. | `listen_enet`, `listen_ws`, `connect_url`, `poll`, `send`, `kick`, `close`, `status`, `punch` | — | Transport |
| `transport_relay.gd` | TransportRelay | 239 | Collegamento attraverso il punto di appoggio (cartella relay/): per le reti che rifiutano quello diretto, per le VPN e per il browser. È un WebSocket sulla porta 443, quindi passa ovunque passi un sito. I pacchetti di un istante viaggiano insieme: [numero u16][ultimo ricevuto u16] e poi [lunghezza u32][dati]... | `service`, `room_of`, `is_room`, `host`, `join`, `poll`, `send`, `kick`, `close`, `status` | `why` | Cloud, Transport |

#### `scripts/party/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `party_manager.gd` | PartyManager | 92 | Amici, presenza e party. Interroga il backend con una sola richiesta periodica. | `available`, `refresh`, `call_api`, `in_party`, `is_leader`, `members` | `data`, `party`, `state` | AccountManager |

#### `scripts/ui/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `account_forms.gd` | AccountForms | 175 | Finestre per accesso, registrazione, recupero, cancellazione e scelta dei progressi. Usate da onboarding, menu e profilo. | `status`, `resolve`, `erase`, `open`, `show_recovery` | — | AccountManager, AudioManager, CloudAccount, FriendsPage, LocalizationManager, MenuPage, Progression, SceneManager, UI |
| `ui.gd` | UI | 392 | Design token e fabbriche di controlli "Aquatic Glass". Nessuna schermata definisce colori o misure proprie. | `font`, `text_size`, `muted`, `touch`, `reduced_motion`, `good`, `bad`, `build_theme`, `box`, `glass_material`, `style_glass`, `glass_box`, `panel`, `label` e altre 25 | `safe`, `theme` | GlassButton, GlassPanel, SettingsManager, TouchScroll, WebText |
| `web_text.gd` | WebText | 40 | Scrittura dal browser di un telefono o tablet: lì la tastiera si apre solo su un vero campo della pagina e coprirebbe quelli del gioco. Al tocco la pagina (site/play/index.html, funzione mvScrivi) ne mostra uno in alto e ci restituisce il testo. | `attach` | — | — |

#### `scripts/ui/hud/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `ability_bar.gd` | AbilityBar | 120 | Morso, abilità e scatto con mouse, tastiera o controller: le stesse bolle dei comandi a dita, con il tasto scritto sotto. | `dress` | `client`, `pad` | Catalog, GameClient, HudBubble, SettingsManager, Strikes, UI |
| `ask_card.gd` | AskCard | 112 | Richiesta di amicizia o di party arrivata da un altro giocatore: si risponde qui, senza fermare la partita. | `open`, `covers`, `push`, `reply` | — | AudioManager, HudBubble, SettingsManager, UI |
| `boost_row.gd` | BoostRow | 44 | Potenziamenti attivi: una bolla ciascuno, che si svuota col tempo che resta. | `color` | `client`, `side` | Catalog, GameClient, HudBubble, SimCreature, UI |
| `bubble.gd` | HudBubble | 133 | Bolla d'acqua della schermata di gioco: comandi, ricariche, potenziamenti, ritratto, cornice della mappa. Il liquido dentro è un'informazione (energia rimasta, ricarica, tempo): si legge con la coda dell'occhio. | `button`, `set_radius`, `put` | `radius`, `tint`, `level`, `icon`, `icon_size`, `icon_alpha`, `icon_tint`, `number`, `glow`, `ring`, `ring_tint`, `hollow` e altre 3 | AudioManager, UI |
| `comm_wheel.gd` | CommWheel | 88 | Ruota dei messaggi rapidi del party: tieni premuto, punta, rilascia. Al tocco: tocca una voce. | `open`, `close` | `stick`, `sticky` | AudioManager, UI, WorldOverlay |
| `debug_overlay.gd` | DebugOverlay | 58 | Prestazioni e rete in tempo reale (F3). Solo lettura: nessun comando. | — | `client`, `layer` | CreatureLayer, GameClient, NetworkManager, SettingsManager, UI |
| `hud.gd` | GameHud | 685 | Interfaccia di gioco. Due impaginazioni con le stesse informazioni: per mouse e tastiera, e per le dita (poche cose, grandi, lontane dai pollici; il resto sta nella pausa). | `setup`, `outline`, `set_touch`, `set_pad`, `covers`, `prompt`, `banner`, `count`, `current_event`, `toggle_board` | `client`, `map`, `abilities`, `compact`, `touch`, `board_open`, `center`, `passage` | AbilityBar, AccountManager, Blueprint, BoostRow, Catalog, CreatureLayer, GameClient, GlassPanel, HudBubble, LocalizationManager, Meter, MissionRules, NetworkManager, PassageChip, PlayerBadge, SettingsManager, UI, WorldMap, WorldOverlay |
| `life_bar.gd` | LifeBar | 48 | Barra piena di liquido: quando si perde qualcosa, il pezzo perso resta chiaro un istante e poi scivola via. | `create` | — | Meter, UI |
| `passage_chip.gd` | PassageChip | 61 | Quanto manca al mondo successivo: una bolla che si riempie. Toccandola si apre l'elenco di ciò che serve. | `flash`, `refresh`, `count_text` | `client`, `bubble` | Catalog, GameClient, GameHud, HudBubble, LocalizationManager, Passage, UI |
| `player_badge.gd` | PlayerBadge | 114 | Chi sei e come stai, in un colpo d'occhio: la tua creatura in una bolla, l'anello d'oro che si riempie fino alla prossima taglia, i punti grandi e la vita. Nessun riquadro: sotto si vede il mare. | — | `points`, `tier`, `length`, `life`, `force`, `health`, `energy`, `extra`, `client`, `orb` | CreatureDisplay, GameClient, GameHud, HudBubble, LifeBar, LocalizationManager, Progression, SettingsManager, UI |
| `touch_controls.gd` | TouchControls | 249 | Comandi per i pollici: bolle d'acqua. A sinistra la leva nasce dove si appoggia il dito e lo segue; a destra il morso, grande, con scatto e abilità ad arco attorno. Il liquido dentro ogni bolla dice quanto manca: l'energia per lo scatto, la ricarica per il resto. | `release`, `reset_layout` | `client`, `direction`, `held`, `editing`, `party`, `blocked` | AbilityBar, GameClient, HudBubble, SettingsManager, UI |
| `tutorial.gd` | Tutorial | 184 | Prima immersione: passi che avanzano solo quando il giocatore compie davvero l'azione. | `setup`, `covers` | `screen`, `client`, `controls`, `step` | AudioManager, Catalog, GameClient, GlassPanel, Meter, PlayerControls, SettingsManager, Strikes, UI, WorldOverlay |
| `world_map.gd` | WorldMap | 349 | Minimappa e mappa estesa. Mostra biomi, camere, eventi, party e ping. I giocatori veri si vedono sempre, in blu; le altre creature solo quando sono percepite. | `prepare`, `finish`, `paint`, `zoom_by` | `client`, `layer`, `overlay`, `full`, `waypoint`, `span` | Blueprint, Catalog, CreatureLayer, GameClient, GameHud, UI, WorldDecor, WorldDef, WorldOverlay, WorldPanels |
| `world_overlay.gd` | WorldOverlay | 275 | Informazioni ancorate al mondo ma disegnate in pixel: nomi, vita, frecce ai bordi, testi fluttuanti, ping. | `float_text`, `ping`, `ping_icon`, `ping_color`, `pings` | `client`, `layer`, `to_screen`, `guides`, `sight`, `feel`, `giants` | BoostRow, CreatureLayer, DistantGiants, GameClient, Progression, SettingsManager, SimCreature, UI |
| `world_panels.gd` | WorldPanels | 408 | Contenuti delle finestre aperte durante la partita. Ogni funzione restituisce un controllo pronto. | `title`, `tile`, `pause`, `chamber`, `room_code`, `page`, `passage`, `nearest_region`, `nearest_place`, `nearest_game`, `map`, `social`, `death`, `client_has_party` e altre 1 | — | AccountManager, Blueprint, Catalog, CreatureDisplay, CreatureLayer, GameClient, GlassButton, GlassSlider, LocalizationManager, MenuPage, Meter, NetworkManager, PartyManager, Passage, PassageChip, SceneManager, SettingsManager, UI, Upgrades, WorldMap, WorldOverlay |

#### `scripts/ui/pages/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `creatures_page.gd` | — | 281 | La mia specie: raccolta, dettagli, confronto, cronologia, scheda condivisibile, blueprint. | `build` | `selected`, `compare` | AccountManager, Blueprint, Catalog, CreatureDisplay, GlassButton, LocalAccount, Logo, MenuPage, Meter, Onboarding, Progression, SceneManager, StatsCalculator, StatsPanel, UI, WaterBackground |
| `evolution_page.gd` | — | 125 | Evoluzione: l'albero delle parti (ricerca, filtri, anteprima, sblocco permanente) e i gradi dei potenziamenti, che si comprano solo in partita nelle Camere Evolutive. | `build` | `selected`, `view`, `tab` | AccountManager, AudioManager, Blueprint, Catalog, CreatureEditor, EvolutionTree, MenuPage, PartThumb, SceneManager, Segmented, Store, UI, Upgrades |
| `friends_page.gd` | FriendsPage | 154 | Amici: codice, richieste, presenza e come raggiungerli. Con un server dedicato anche inviti e blocchi. | `build`, `state_text`, `copy_code` | — | AccountForms, AccountManager, Catalog, MenuPage, PartyManager, SceneManager, UI |
| `menu_page.gd` | MenuPage | 136 | Base delle pagine del menu: titolo, contenitori ricorrenti e ricostruzione quando cambiano i dati. | `build`, `rebuild`, `header`, `panel`, `row`, `dna_label`, `online_needed`, `ask_text` | `menu`, `args`, `on_close` | GlassPanel, LocalizationManager, SceneManager, UI |
| `missions_page.gd` | — | 85 | Missioni e obiettivi, con premi riscuotibili. | `build` | `tab` | AccountManager, AudioManager, Catalog, LocalizationManager, MenuPage, Meter, MissionRules, SceneManager, Segmented, UI |
| `party_page.gd` | — | 96 | Party: creazione, codice, inviti, ruoli, stato pronto, partita di gruppo. | `build` | — | AccountManager, Catalog, MenuPage, Meter, NetworkManager, PartyManager, SceneManager, SettingsManager, UI |
| `play_page.gd` | PlayPage | 250 | Pagina Gioca: due tasti. "Gioca" entra nella partita aperta di chi sta già giocando, oppure ne apre una; "Amici" apre una partita privata con un codice. | `build`, `launch` | `start_stage` | AccountManager, Catalog, FriendsPage, FriendsRoom, GlassButton, MenuPage, NetworkManager, SceneManager, Segmented, SettingsManager, UI |
| `profile_page.gd` | — | 233 | Profilo: identità, statistiche, registro DNA, partite, classifiche, account. | `build`, `reason_text` | `tab`, `board`, `scope` | AccountForms, AccountManager, Catalog, CloudAccount, EvolutionTree, FriendsPage, GlassToggle, LocalizationManager, MenuPage, Meter, Progression, SceneManager, Segmented, SettingsManager, UI |
| `settings_page.gd` | — | 201 | Impostazioni: audio, grafica, comandi, accessibilità, generali. Usata anche dalla pausa in partita. | `build` | `tab` | GlassSlider, GlassToggle, LocalizationManager, MenuPage, NetworkManager, SceneManager, Segmented, SettingsManager, UI |
| `shop_page.gd` | — | 93 | Negozio. L'aspetto si paga con il DNA guadagnato giocando. I pacchetti a pagamento compaiono solo dove gli acquisti sono previsti (Store.offers): finché il pagamento non è collegato, provarci lo dice e basta. | `build` | — | AccountManager, AudioManager, Blueprint, Catalog, CreatureDisplay, GlassButton, LocalizationManager, MenuPage, PartThumb, SceneManager, Store, UI |
| `upgrades_page.gd` | — | 92 | Potenziamenti: ogni famiglia di parti cresce con il DNA, un grado alla volta e senza un tetto fisso. Il limite è il livello dell'account. In partita la stessa pagina si apre nelle Camere Evolutive (args.done avvisa il server). | `build`, `grid`, `sells`, `percent`, `card`, `buttons` | — | AccountManager, AudioManager, LocalizationManager, MenuPage, Progression, SceneManager, Store, UI, Upgrades |

#### `scripts/ui/screens/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `boot.gd` | — | 75 | Avvio: logo dello studio, ripristino della sessione, poi filmato iniziale oppure menu. | — | — | AccountManager, SceneManager, SettingsManager, UI |
| `creature_editor.gd` | CreatureEditor | 1.269 | Editor delle creature. Su schermi ampi: inventario a sinistra, proprietà a destra. Finestre piccole: carosello in basso e pannello proprietà a scomparsa. | `rebuild`, `effects` | `draft`, `model`, `canvas`, `embedded`, `onboarding`, `morph`, `compact`, `touch` | AccountManager, AudioManager, Blueprint, Catalog, ColorField, CreatureDisplay, CreatureStats, EditorCanvas, EditorCard, EditorModel, GlassButton, GlassPanel, GlassSlider, GlassToggle, LocalizationManager, Meter, Onboarding, PartDef, PartThumb, Progression, SceneManager, Segmented, SettingsManager, StatsCalculator, StatsPanel, Store, UI, WaterBackground, WorldPanels |
| `main_menu.gd` | MainMenu | 331 | Menu principale: scena acquatica viva, barra superiore, navigazione e pagina attiva. | `rebuild`, `pages`, `open`, `notifications` | `page_id`, `page`, `compact`, `hero` | AccountForms, AccountManager, Aquarium, AudioManager, Catalog, CloudAccount, CreatureDisplay, GlassButton, LocalizationManager, Logo, MenuPage, Meter, PartyManager, Progression, SceneManager, SettingsManager, UI, WaterBackground |
| `onboarding.gd` | Onboarding | 414 | Primo avvio: filmato in-engine, lingua, tipo di profilo, nome, razza, come si diventa forti, DNA, prima creatura. Chi giocava già prima della 0.7 passa di qui una volta sola, per scegliere la razza. | `rebuild` | `step` | AccountForms, AccountManager, Aquarium, AudioManager, Blueprint, Catalog, CreatureDisplay, CreatureGenerator, FitScroll, GlassButton, LocalizationManager, Logo, Progression, SceneManager, SettingsManager, UI, WaterBackground |

#### `scripts/ui/widgets/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `aquarium.gd` | Aquarium | 75 | Vita di sfondo per menu e filmato: creature procedurali che nuotano, bolle e alghe. | `populate`, `plant_weeds` | `area`, `calm` | CreatureGenerator, CreatureView, SettingsManager, UI |
| `color_field.gd` | ColorField | 123 | Selettore colore: quadrato saturazione/luminosità, tinta, valori RGB ed esadecimale. | `set_color` | `color` | GlassSlider, UI |
| `creature_display.gd` | CreatureDisplay | 78 | Mostra una creatura viva dentro l'interfaccia, adattata allo spazio disponibile. | `make`, `set_blueprint` | `view`, `facing`, `swim`, `fill`, `interactive`, `live` | CreatureView, UI |
| `editor_canvas.gd` | EditorCanvas | 441 | Area di modifica: creatura viva al centro, maniglie per corpo e parti, zoom e panoramica. Mouse, tocco (pizzico per lo zoom), tastiera e controller. | `reset_view`, `center`, `scale_now`, `to_screen`, `to_body`, `zoom_by`, `extent`, `pick` | `model`, `body_mode`, `insets`, `view`, `zoom`, `pan` | AudioManager, Blueprint, Catalog, CreatureView, EditorModel, PartInstance, SettingsManager, UI |
| `editor_card.gd` | EditorCard | 17 | Scheda dell'inventario trascinabile sulla creatura. | — | `part_id` | Blueprint, GlassButton, PartThumb, SettingsManager |
| `evolution_tree.gd` | EvolutionTree | 254 | Albero evolutivo organico: nove rami che crescono da una cellula centrale. Trascina per spostare, rotella o pizzico per lo zoom, tocco per i dettagli. | `title`, `sync`, `matches`, `focus_on`, `first_match`, `fit`, `choose` | `zoom`, `pan`, `selected`, `query`, `filter`, `owned`, `level`, `dna` | AccountManager, AudioManager, Catalog, UI |
| `fit_scroll.gd` | FitScroll | 25 | Alto quanto il contenuto, ma mai più dello spazio disponibile: oltre quello, scorre. | `wrap` | `room` | TouchScroll |
| `glass_button.gd` | GlassButton | 146 | Pulsante di vetro: icona e testo opzionali, stati animati, focus visibile da tastiera e controller. | `setup`, `set_content`, `set_padding`, `set_text_key`, `set_icon_name`, `min_size` | `kind`, `radius`, `row`, `caption`, `glyph` | AudioManager, SettingsManager, UI |
| `glass_panel.gd` | GlassPanel | 45 | Contenitore con materiale vetro. Aggiorna da solo la sagoma e il profilo di qualità. | `set_padding`, `set_kind`, `set_accent` | `kind`, `radius` | SettingsManager, UI |
| `glass_slider.gd` | GlassSlider | 125 | Cursore orizzontale con area di trascinamento ampia, tastiera, controller e doppio clic per il valore iniziale. | `make`, `set_value` | `min_value`, `max_value`, `step`, `value`, `default_value`, `centered`, `track_texture` | UI |
| `glass_toggle.gd` | GlassToggle | 39 | Interruttore a capsula. | — | — | AudioManager, UI |
| `logo.gd` | Logo | 103 | Logotipo MICROVOLUTION disegnato a tratti: le "O" sono cellule con nucleo e flagello. | `make`, `resize` | `height`, `reveal` | UI |
| `meter.gd` | Meter | 50 | Barra animata con valore di confronto opzionale (statistiche dell'editor, vita, energia, XP). | `make`, `set_compare` | `value`, `compare`, `color`, `thickness` | UI |
| `part_thumb.gd` | PartThumb | 39 | Miniature di parti, pattern e materiali ottenute dallo stesso motore procedurale delle creature. | `part`, `skin` | — | Blueprint, Catalog, CreatureDisplay |
| `segmented.gd` | Segmented | 32 | Scelta esclusiva tra poche opzioni: [[valore, chiave testo, icona?], ...] | `select` | `value` | UI |
| `stats_panel.gd` | StatsPanel | 50 | Statistiche della creatura con confronto tra versione salvata e versione in modifica. | `show_stats` | — | CreatureStats, Meter, SettingsManager, StatsCalculator, UI |
| `touch_scroll.gd` | TouchScroll | 75 | Elenco che si trascina col dito anche quando il dito parte da un pulsante, con lo slancio al rilascio. Il pulsante sotto il dito non scatta se si è trascinato. Con il mouse resta un normale elenco con la rotella. | — | — | UI |
| `water_background.gd` | WaterBackground | 64 | Fondale animato, usato dai menu e dal mondo di gioco. Interpola da solo tra biomi. | `set_biomes` | `cam`, `zoom`, `brightness`, `drift`, `world_radius` | Catalog, SettingsManager, UI |

#### `server/`

| File | Classe | Righe | Responsabilità | Funzioni pubbliche | Variabili pubbliche | Dipendenze |
|---|---|---|---|---|---|---|
| `server_main.gd` | — | 141 | Server dedicato headless. Tutta la configurazione arriva da variabili d'ambiente (vedi docs/DEPLOYMENT.md). | — | `game` | AccountBridge, AccountBridgeEphemeral, AccountBridgeHttp, BackendLink, Catalog, GameServer, TransportMux, TransportPeer |

#### Backend

| File | Righe | Responsabilità |
|---|---|---|
| `backend/src/app.js` | 230 | Percorsi HTTP, controllo delle richieste |
| `backend/src/auth.js` | 119 | Registrazione, accesso, sessioni |
| `backend/src/data.js` | 16 | Lettura di `data/*.json` |
| `backend/src/db.js` | 40 | Apertura e transazioni SQLite |
| `backend/src/economy.js` | 200 | DNA, acquisti, potenziamenti, razze, missioni, invio dei premi |
| `backend/src/main.js` | 19 | Avvio |
| `backend/src/rules.js` | 167 | Gemello di `Blueprint`, `Progression`, `Upgrades`: validazione e costi |
| `backend/src/social.js` | 210 | Amici, party, blocchi, segnalazioni |

### 14.3 Criticità dei file principali

| File | Criticità |
|---|---|
| `world_screen.gd` (1.497 righe) | Coordina resa, comandi, finestre ed effetti: il file più grande e più intrecciato |
| `creature_editor.gd` (1.269) | Una sola classe per PC, tocco, metamorfosi e primo avvio |
| `sim_world.gd` (1.212) | Contiene regole di cibo, combattimento, premi e ambiente. Un sistema di caratteri andrebbe in un file proprio, chiamato da qui |
| `game_server.gd` (1.094) | Sessioni, mondi, premi, party. Ogni nuovo dato del giocatore passa da qui |
| `stats_calculator.gd` | Le specializzazioni sono lette chiave per chiave: una chiave nuova nei dati, senza codice, viene ignorata |
| `blueprint.gd` | `sanitize` scarta i campi sconosciuti senza avvisi |
| `protocol.gd`, `snapshot_codec.gd` | Byte di stato pieni |
| `backend/src/rules.js` | Copia delle regole: ogni modifica va fatta due volte e verificata con `parity` |
| `population.gd` | I bot lontani non mangiano né combattono: eventuali equilibri ecologici non si vedrebbero a distanza |

### 14.4 File di dati

| File | Voci | Contenuto |
|---|---|---|
| `data/balance.json` | 17 | Economia, progressione, limiti del corpo, massa, moto, vita, combattimento, potenziamenti, vista, curve, razze, specializzazioni, party, camere, rete, mondo |
| `data/stages.json` | 5 | I cinque mondi |
| `data/biomes.json` | 19 | Le regioni |
| `data/foods.json` | 38 | Alimenti e bolle |
| `data/parts.json` | 128 | Parti anatomiche |
| `data/attacks.json` | 9 | Stili di attacco |
| `data/abilities.json` | 8 | Abilità attive |
| `data/events.json` | 13 | Eventi, minigiochi, bolle |
| `data/missions.json` | 60 | Missioni |
| `data/achievements.json` | 17 | Obiettivi |
| `data/tree.json` | 9 | Rami dell'albero |
| `data/looks.json` | 3 | Motivi, materiali, tavolozze |
| `data/shop.json` | 2 | Pacchetti a pagamento non attivi |
| `data/rooms.json` | 11 | Rubrica delle partite e numero massimo di persone e bot |

### 14.5 Strutture dati in memoria

**Creatura** (`SimCreature`): identità (`id`, `kind`, `name`, `account`, `party`, `level`), corpo (`blueprint`, `stats`, `upgrades`, `grade`), moto (`motion.pos/vel/angle`), riserve (`mass`, `health`, `energy`), effetti a tempo (`fortify_until`, `surge_until`, `stun_until`, `slow_until`, `protect_until`, `boosts`, `wounds`), combattimento (`cooldowns`, `trigger`, `combo`, `damagers`), cammino (`path`, `visited`, `seen_biomes`), conteggi (`counters`, `pending_dna`, `pending_xp`, `life`), intelligenza (`brain`, `soul`).

**Statistiche** (`CreatureStats`): `speed, accel, agility, stability, health, energy, regen, upkeep, damage, armor, styles, growth, meal, sight, grade, defense, reflect, vision, dark_vision, fov, sense, resist, support, reach, slow, drain, diet{}, filter_radius, light_energy, light_mass, vent_energy, vent_mass, aura_heal, complexity, abilities, sector_defense[8], sector_reflect[8], area, hit_centers, hit_radii, mouth_offset`.

**Cibo** (`FoodField`): array paralleli `pos`, `type`, `value` e celle da 300 u.

**Mondo** (`WorldDef`): seme, raggio, centri delle regioni, `rocks`, `thickets`, `chambers`, `hotspots {pos, r, kind}`, sorgenti, corrente degli eventi.

**Evento**: `{id, type, pos, r, until, asleep, boss, joined, score, …}`.

**Profilo** (`LocalAccount.d`): `xp, dna, active, owned[], creatures[], stats{}, progress{}, ledger[], commits[], matches[], history{}, sizes{}, races{}, upgrades{}`, più identificativo e nome.

**Genetica**: blueprint, sezione 4.2. **Multiplayer**: sezione 10.3.

### 14.6 Codice e dati non usati

Verificato cercando ogni riferimento:

| Elemento | Nota |
|---|---|
| `economy/party_kill_factor` | Le uccisioni di compagni non danno nulla per un'altra via |
| `mass/start`, `mass/min`, `mass/respawn_keep`, `mass/respawn_bonus_max` | Sostituiti dai valori dei mondi |
| `motion/drag`, `motion/current_influence` | Mai letti |
| `vitals/food_energy` | Mai letto |
| `net/view_base` | Mai letto |
| `AiBrain.Mode.GUARDIAN` | Comportamento completo, mai creato |
| Campo `weapon` delle parti | Sostituito da `damage` e `hit` |
| Statistica `filter` (`mouth_basker`) | Mai letta: quella bocca non filtra davvero |
| Bioma: `level`, `status` | Mai letti |
| `bite` in `abilities.json` | Duplica valori di `attacks.json` |
| 18 testi `TIER_*` | Specie di versioni precedenti |

### 14.7 Duplicazioni e incongruenze

| Tema | Dettaglio |
|---|---|
| Regole in Godot e in Node | Volute, controllate da 1.476 confronti |
| Requisiti del corpo | In `stages.json`, applicati da due motori |
| `ECONOMY.md` | Indica 150 DNA per la metamorfosi, il gioco ne dà 200 |
| Backend | `/health` dichiara la versione 0.1.0 |
| Termini | "razza", "percorso", "dieta", `diet`, `path`, `races` indicano la stessa cosa in punti diversi |
| Commenti | Alcuni citano solo tre stadi (0–2), ma sono cinque |

### 14.8 Prove automatiche disponibili

3.188 verifiche unitarie, 1.476 confronti tra Godot e backend, 28 gruppi in tutto (`python tests/run_all.py`): regole, simulazione, salvataggi, mondi, economia, rete, sicurezza, primo avvio, partita, tocco, cinque mondi, account, amici, reti difficili. Alla chiusura della 0.7 **tutti i 28 gruppi sono passati**, due al secondo tentativo (uno per un errore della prova stessa, uno per il PC sovraccarico). Durante questo audit non sono state rieseguite.

Utili per il bilanciamento: `tests/duel.tscn` (scontri), `tests/growth.tscn` (crescita per razza), `tests/spread.tscn` (densità), `tests/spikes.tscn` (prestazioni).

---

## 15. Funzionalità pianificate e roadmap

### 15.1 Scritte nei documenti

| Voce | Fonte | Stato |
|---|---|---|
| Provare la 0.7 su telefoni veri | `ROADMAP.md` | **PIANIFICATA** |
| Pubblicare il punto di appoggio per due telefoni sui dati mobili | `ROADMAP.md` | Codice pronto e provato in locale; pubblicazione **PIANIFICATA** |
| Avviare l'app su un Mac | `ROADMAP.md` | **PIANIFICATA** |
| Google Play Billing con verifica della ricevuta | `ROADMAP.md`, `ECONOMY.md` | **PIANIFICATA**; oggi `Store.buy` dichiara che i pagamenti non sono attivi |
| Chiave di firma definitiva e scheda del negozio | `ROADMAP.md` | **PIANIFICATA** |
| Tarare durata dei mondi e cibo su partite vere | `ROADMAP.md` | **PIANIFICATA** |
| Meno dati con 16 giocatori nella stessa zona | `ROADMAP.md` | **PIANIFICATA** |
| Server sempre acceso, Postgres, Docker | `ROADMAP.md`, `docs/DEPLOYMENT.md` | File presenti, **NON VERIFICATI** |
| Account Apple, certificato Windows, pagamenti su PC | `ROADMAP.md` | Dipendono dal proprietario |

Nel codice **non ci sono** commenti TODO, FIXME o HACK. **Nessun documento descrive specializzazioni biologiche oltre alle sei esistenti.**

### 15.2 Decisioni già prese

- Il server decide, il client mostra; un solo percorso di codice per tutte le modalità.
- Tre razze con rapporti fissi: crescita 2 / 1 / 0,5, attacco 1 / 1 / 2.
- Razza scelta una volta per essere, tre esseri per account; livello, DNA e potenziamenti condivisi.
- Potenziamenti solo nella Camera Evolutiva, grado massimo pari al livello, attacco e vita raddoppiati al grado 50.
- Una freccia guida sempre alla camera più vicina.
- Nessun tetto alla massa nell'ultimo mondo; la grandezza vera si ferma a 30 metri.
- Classifica unica, non per mondo.
- Nessuna abilità di invisibilità.
- Cibo raro e legato ai luoghi; passaggi tra mondi impegnativi.
- Chi viene ucciso in un colpo cede tutti i suoi punti a chi l'ha mangiato.
- Aspetto a pagamento solo estetico; niente acquisti finti; niente pagamenti su PC per ora.

### 15.3 Questioni aperte utili al nuovo aggiornamento

1. Le specializzazioni devono restare scambiabili o diventare un percorso permanente?
2. Si legano all'essere (come la razza), alla forma o all'account?
3. Una sola attiva o un albero con più nodi?
4. Dipendono dalla razza?
5. Si introduce una vera profondità o si continua con regioni che la rappresentano?
6. I bot devono seguire le stesse specializzazioni?
7. Come frenare la massa ceduta tra giocatori complici?
8. La fame deve contare anche nei primi mondi?

---

## 16. Riepilogo finale

### 16.1 Stato delle meccaniche

| Meccanica | Stato |
|---|---|
| Movimento, scatto, correnti | **IMPLEMENTATA** |
| Alimentazione per tipo di cibo e razza | **IMPLEMENTATA** |
| Crescita, specie, grandezza vera | **IMPLEMENTATA** |
| Cinque mondi con passaggio e metamorfosi | **IMPLEMENTATA** |
| Editor con 128 parti | **IMPLEMENTATA** |
| Razze permanenti per essere | **IMPLEMENTATA** |
| Specializzazioni biologiche | **PARZIALE** (sei, una alla volta, scambiabili) |
| Potenziamenti permanenti | **IMPLEMENTATA** |
| Livelli, DNA, missioni, obiettivi | **IMPLEMENTATA** |
| Attacchi in nove stili, colpo potente | **IMPLEMENTATA** |
| Sette abilità dalle parti | **IMPLEMENTATA** |
| Ingestione | **IMPLEMENTATA** |
| Difese per settore, spine, resistenza | **IMPLEMENTATA** |
| Veleno, sanguinamento, stordimento, rallentamento | **IMPLEMENTATA** |
| Fame | **PARZIALE** (decisiva solo per i giganti dell'Oceano) |
| Luce e campo visivo | **IMPLEMENTATA** |
| Mimetizzazione | **PARZIALE** (solo verso i bot) |
| Profondità, temperatura, pressione, ossigeno | **ASSENTE** |
| Nutrienti disciolti, decomposizione | **ASSENTE** |
| Agguati, tossicità difensiva, caccia cooperativa dei bot | **ASSENTE** |
| Passive condizionali | **ASSENTE** |
| Mutazioni casuali, ereditarietà | **ASSENTE** |
| 20 eventi e 5 minigiochi | **IMPLEMENTATA** |
| Bot e branchi su tutta la mappa | **IMPLEMENTATA** |
| Partite aperte, tra amici, party | **IMPLEMENTATA** |
| Server dedicato | **PARZIALE** (solo in locale) |
| Pagamenti reali | **PIANIFICATA** |
| Telefoni, iPhone, Mac, Linux con la 0.7 | **NON VERIFICATA** |

### 16.2 Statistiche

Definizioni e formule: 4.5. Limiti: 13.3. Riassunto:

| Statistica | Chi la usa | Tetto | Potenziamento |
|---|---|---|---|
| Velocità, accelerazione, agilità | `Motion` | curve 0,75 / 0,9 / 0,8 | Velocità |
| Vita | `CreatureStats.max_health` | curva 0,9 | Vita |
| Danno | `attack_power` | curva 4 | Attacco |
| Difesa / corazza | `SimWorld.damage` | 0,62 / nessuno | Corazza |
| Spine | `Strikes._land` | 0,6 | — |
| Energia, rigenerazione | `_vitals` | curva 0,9 | Energia |
| Consumo, metabolismo | `upkeep_per_s` | 0,4 | — |
| Vista, buio, sensi | `field`, `feel` | 0,7 / 0,9 / 0,9 | Vista |
| Resistenza | ferite, stordimento, ambiente | 0,85 | — |
| Portata, rallentamento, risucchio | attacchi | 0,8 / 0,5 / 0,8 | — |
| Supporto | abilità Rigenerazione | 0,6 | — |
| Resa del cibo | `_consume` | 2,6 per alimento | Bocca |
| Crescita | `add_mass`, `_take_all`, `prize` | dalla razza | — |

### 16.3 Habitat

Tabelle complete in 2.1 (mondi) e 7.2 (regioni). Sintesi:

| Regione | Mondi | Luce | Pericolo | Corrente | Cibo prevalente |
|---|---|---|---|---|---|
| Acque luminose | Goccia | 1 | 0 | 26 | Alga, Plancton, Diatomea |
| Foresta di alghe | Goccia | 0,75 | 0 | 12 | Alga, Spora, Diatomea |
| Distesa di sedimenti | Goccia | 0,5 | 0 | 18 | Detriti, Colonia di batteri, Minerale |
| Bocche idrotermali | Goccia | 0,4 | 1,6 | 34 | Minerale, Colonia di batteri, Detriti |
| Abisso | Goccia | 0,08 | 0,5 | 10 | Detriti, Resti organici, Colonia di batteri |
| Barriera corallina | Goccia | 0,85 | 0 | 20 | Plancton, Alga, Diatomea |
| Prateria di posidonia | Acque basse, Costa | 1 | 0 | 24 | Posidonia, Uva di mare, Chiocciola di mare |
| Bosco di laminarie | Costa, Barriera | 0,78 | 0 | 14 | Foglia di laminaria, Chiocciola di mare, Uva di mare |
| Laguna di sabbia | Acque basse | 1 | 0 | 20 | Larva di crostaceo, Gamberetto, Posidonia |
| Radici di mangrovia | Acque basse | 0,62 | 0 | 9 | Detriti, Verme marino, Posidonia |
| Bosco di gorgonie | Barriera | 0,88 | 0 | 18 | Polipo di corallo, Gamberetto, Uva di mare |
| Mare aperto | Oceano | 0,95 | 0 | 42 | Krill, Acciuga, Sargasso |
| Scarpata profonda | Barriera, Oceano | 0,26 | 0,4 | 16 | Calamaro, Gamberetto, Medusina |
| Estuario | Acque basse, Costa | 0,8 | 0 | 38 | Verme marino, Detriti, Posidonia |
| Scogliera | Costa | 0,95 | 0 | 30 | Cozza, Posidonia, Granchio |
| Giardino di coralli | Barriera | 1 | 0 | 16 | Polipo di corallo, Gamberetto, Uva di mare |
| Mare dei sargassi | Barriera, Oceano | 0,9 | 0 | 22 | Sargasso, Gamberetto, Granchio |
| Monte sommerso | Oceano | 0,55 | 0 | 36 | Calamaro, Acciuga, Riccio di mare |
| Acque gelide | Oceano | 0,75 | 0,3 | 28 | Krill, Acciuga, Medusina |

### 16.4 Alimenti

Tabella completa in 6.1. Sintesi per tipo:

| Tipo | Alimenti | Massa (tabella) | Chi li mangia |
|---|---|---|---|
| Piante | Alga, Plancton, Spora, Posidonia, Foglia di laminaria, Uva di mare, Diatomea, Polipo di corallo, Sargasso | 0,38–1,5 | erbivoro, onnivoro |
| Carne | Resti organici, Carne, Gamberetto, Rotifero, Larva di crostaceo, Verme marino, Chiocciola di mare, Cozza, Granchio, Stella marina, Riccio di mare, Medusina, Krill, Acciuga, Calamaro | 0,7–2,4 | onnivoro, carnivoro |
| Detriti | Detriti, Colonia di batteri | 0,42–0,6 | onnivoro; gli altri con la specializzazione |
| Minerali | Minerale | 0,5–0,5 | tutti, quasi solo energia |
| Per tutti | Nettare, Elica di DNA, Uova di pesce, Perla, Boccone d'oro | 1–5 | tutti |
| Bolle | Calamita, Punti doppi, Turbo, Scudo, Banchetto, Onda d'urto | 0–0 | solo giocatori |

### 16.5 Gameplay loop attuale

Scegliere razza e corpo → mangiare → crescere → esplorare regioni e luoghi, superare sfide → guadagnare DNA → potenziarsi in una Camera Evolutiva → raggiungere la taglia → metamorfosi → mondo successivo → crescita senza fine nell'Oceano. La morte riporta indietro la taglia, mai i progressi.

### 16.6 Vincoli tecnici da rispettare

1. Numeri in `data/*.json`; stesse regole nel backend; `parity` a zero differenze.
2. Il server decide; nessun dato del client è creduto senza controllo.
3. Offline, amici e dedicato usano lo stesso codice.
4. Le statistiche devono risultare identiche su client e server.
5. `WorldDef.generate` deterministica e senza stato condiviso: gira su più thread e su motori diversi (Windows e browser). Ogni nuovo campo ambientale deve usare solo seme e posizione.
6. Cambio di formato di rete: aumentare `net/protocol` e `Protocol.VERSION`.
7. Byte di stato pieni (10.3).
8. Blueprint ≤ 16 KB, schema 3.
9. Passo di simulazione entro 50 ms anche con molte creature: niente ricerche costose per ogni creatura a ogni passo.
10. Testi tramite chiavi in due lingue, interfaccia solo con componenti `UI`.
11. Salvataggi esistenti sempre leggibili: ogni campo nuovo deve avere un valore predefinito.

### 16.7 Problemi di bilanciamento, in ordine

1. Punti ceduti per intero tra giocatori, con possibile duplicazione.
2. Velocità che aumenta con la taglia.
3. Vantaggi dei potenziamenti che si moltiplicano tra loro.
4. Razze senza identità oltre a cibo, crescita e attacco.
5. Fame assente e poi improvvisa.
6. Specializzazioni sbilanciate tra loro e nel tempo (termotrofo, fotosintetico).

### 16.8 Che cosa si estende con poco lavoro

| Funzione | Perché |
|---|---|
| Nuove specializzazioni con le chiavi già lette | Solo dati e testi |
| Nuove parti anatomiche con statistiche esistenti | Solo dati e testi, forme già disponibili |
| Nuovi alimenti e quote per regione | Solo dati, più un'icona |
| Nuove regioni e nuovi eventi simili agli esistenti | Dati e testi; `WorldDef` li legge |
| Tossicità difensiva | `wounds` + due punti in `Strikes._land` e `_swallow` |
| Agguato (danno se fermi o nascosti) | Un fattore in `Strikes._land` |
| Vantaggi al buio | `light_level` + `dark_vision` |
| Bonus di caccia in gruppo | `damagers` + `_active_party` |
| Specializzazioni ai bot | `CreatureGenerator` può già scrivere `spec` |
| Fotosintesi solo da fermi | `motion.vel` in `_environment` |

### 16.9 Che cosa richiede sistemi nuovi

| Funzione | Che cosa manca |
|---|---|
| Albero genetico permanente con più caratteri | Dati, dizionario per essere, funzione di applicazione, sincronizzazione, backend, interfaccia (10.7, 11.6) |
| Passive condizionali generiche | Valutatore di condizioni e durata, stato di rete |
| Profondità, pressione, temperatura | Campi deterministici in `WorldDef`, resa grafica, regole |
| Nutrienti disciolti | Griglia o campo per zona, consumo e ricarica |
| Decomposizione e catena alimentare | Età dei resti, trasformazione in detriti |
| Parassitismo con ospite, simbiosi tra specie | Relazione tra due creature, movimento legato, rete |
| Mimetizzazione tra giocatori | Decisione del server su chi vede chi |
| Mutazioni ed ereditarietà | Generazione controllata dal server, storia genetica |
| Evoluzione dei bot tra mondi | Passaggio di `Soul` tra simulazioni |

### 16.10 Informazioni mancanti o non verificabili

| Informazione | Motivo |
|---|---|
| Comportamento della 0.7 su telefoni, iPhone, Mac e Linux | Mai eseguita su quei dispositivi |
| Collegamento tra due case diverse e due telefoni su dati mobili | Mai provato in modo controllato; il punto di appoggio non è pubblicato |
| Modalità Rivali con molte persone, server con 16 persone | Mai provata con persone vere |
| Durata reale dei mondi, razza preferita, uso delle specializzazioni | Nessuna raccolta di dati di gioco |
| Qualità dell'audio e comandi con controller fisici | Non verificabili senza ascolto e dispositivi |
| Prestazioni su dispositivi deboli | Misure solo su un PC da gioco |
| Schema Postgres e Dockerfile | Presenti, mai eseguiti |
| Quantità di cibo e creature | Misurate con un seme e un solo giocatore: altri mari danno numeri diversi |

---

## Appendice A. Eventi e minigiochi

`data/events.json`, `scripts/gameplay/sim/event_director.gd`. Nascono in punti lontani tra loro e fuori dalla vista; restano "addormentati" 280–560 s e cominciano quando un giocatore si avvicina a 1,7 volte la sua vista. Attivi insieme: da 5 a 22 secondo la grandezza della mappa. Il 45% sono minigiochi.

| Evento | Durata s | Raggio | Minigioco | Contenuto | Premio: porzioni / DNA / XP | Dove |
|---|---|---|---|---|---|---|
| Fioritura di alghe `bloom` | 70 | 460 | no | 130 × Alga | — | Acque luminose, Foresta di alghe, Barriera corallina, Prateria di posidonia, Bosco di laminarie, Laguna di sabbia, Radici di mangrovia, Bosco di gorgonie, Estuario, Scogliera, Giardino di coralli, Mare dei sargassi |
| DNA alla deriva `rare` | 60 | 300 | no | 9 × Elica di DNA | — | Acque luminose, Foresta di alghe, Distesa di sedimenti, Bocche idrotermali, Abisso, Barriera corallina, Prateria di posidonia, Bosco di laminarie, Laguna di sabbia, Radici di mangrovia, Bosco di gorgonie, Mare aperto, Scarpata profonda, Estuario, Scogliera, Giardino di coralli, Mare dei sargassi, Monte sommerso, Acque gelide |
| Notte luminosa `glow` | 75 | 520 | no | 10 × Nettare | — | Abisso, Barriera corallina, Bosco di gorgonie, Scarpata profonda, Giardino di coralli, Monte sommerso |
| Migrazione `migration` | 80 | 420 | no | 14 animali | — | Acque luminose, Foresta di alghe, Distesa di sedimenti, Barriera corallina |
| Predatore antico `predator` | 150 | 500 | no | guardiano, premio per quota di danno | 0 / 122 / 260 | Acque luminose, Foresta di alghe, Bocche idrotermali, Abisso, Barriera corallina, Prateria di posidonia, Bosco di laminarie, Radici di mangrovia, Bosco di gorgonie, Mare aperto, Scarpata profonda, Scogliera, Giardino di coralli, Mare dei sargassi, Monte sommerso, Acque gelide |
| Banco di pesci `shoal` | 85 | 560 | no | 26 animali | — | Prateria di posidonia, Bosco di laminarie, Laguna di sabbia, Radici di mangrovia, Bosco di gorgonie, Mare aperto, Estuario, Scogliera, Giardino di coralli, Mare dei sargassi, Monte sommerso, Acque gelide |
| Corrente impetuosa `current` | 45 | 900 | no | corrente 150 | — | Acque luminose, Distesa di sedimenti, Prateria di posidonia, Laguna di sabbia, Mare aperto, Estuario, Scogliera, Mare dei sargassi, Monte sommerso, Acque gelide |
| Acque torbide `murk` | 50 | 1.100 | no | visibilità ×0,55 | — | Distesa di sedimenti, Radici di mangrovia, Scarpata profonda, Estuario, Acque gelide |
| Eruzione `eruption` | 40 | 520 | no | 60 × Minerale, danno 2,5% della vita al secondo vicino al centro | — | Bocche idrotermali |
| Pioggia di calamite `magnets` | 45 | 480 | no | 5 × Calamita, 40 × Alga | — | ovunque |
| Bolle a sorpresa `gifts` | 50 | 520 | no | 7 bolle | — | ovunque |
| Corsa all'oro `goldrush` | 45 | 540 | no | 26 × Boccone d'oro | — | ovunque |
| Banchetto `feast` | 50 | 580 | no | 70 × Alga, 70 × Resti organici, tutto vale il doppio | — | ovunque |
| Carcassa di balena `whalefall` | 80 | 430 | no | 95 × Resti organici | — | ovunque |
| Gorgo `vortex` | 48 | 760 | no | 9 × Boccone d'oro, 50 × Plancton, vortice 210 | — | ovunque |
| Pesce d'oro `golden` | 75 | 420 | sì | fuggitivo più veloce di te in scatto (×1,34), poi si stanca | 6 / 122 / 160 | ovunque |
| Corsa agli anelli `rings` | 70 | 260 | sì | 7 anelli | 4 / 94 / 140 | ovunque |
| Re della corrente `king` | 45 | 340 | sì | 6 × Boccone d'oro | 4,5 / 94 / 140 | ovunque |
| Abbuffata `frenzy` | 40 | 1.150 | sì | 90 × Alga, 90 × Resti organici | 4,5 / 81 / 120 | ovunque |
| Assedio `siege` | 40 | 620 | sì | 4 cacciatori da 0,5 a 0,8 volte il giocatore | 5 / 135 / 200 | ovunque |

Premi dei minigiochi: 100% al primo, 60% al secondo, 35% al terzo (quota di "porzioni" della tabella). Il podio conta come sfida per il passaggio.

## Appendice B. Missioni

| Tipo | Missione | Contatore | Obiettivo | DNA | XP |
|---|---|---|---|---|---|
| Introduzione | Mangia 10 particelle di cibo | `food_eaten` | 10 | 80 | 40 |
| Introduzione | Raggiungi massa 25 | `max_mass` | 25 | 105 | 60 |
| Introduzione | Evolvi in una Camera Evolutiva | `evolutions` | 1 | 130 | 80 |
| Introduzione | Sopravvivi 3 minuti | `survival_s` | 180 | 105 | 60 |
| Giornaliera | Mangia 30 alghe | `algae_eaten` | 30 | 115 | 120 |
| Giornaliera | Mangia 20 particelle di plancton | `plankton_eaten` | 20 | 105 | 110 |
| Giornaliera | Sopravvivi 10 minuti in totale | `survival_s` | 600 | 145 | 150 |
| Giornaliera | Sconfiggi 5 creature | `kills` | 5 | 155 | 160 |
| Giornaliera | Raggiungi massa 90 | `max_mass` | 90 | 145 | 150 |
| Giornaliera | Mangia 15 detriti | `detritus_eaten` | 15 | 105 | 110 |
| Giornaliera | Usa 15 abilità | `abilities_used` | 15 | 90 | 100 |
| Giornaliera | Prendi 4 potenziamenti | `boosts_taken` | 4 | 105 | 120 |
| Giornaliera | Gioca a 3 minigiochi | `games_played` | 3 | 130 | 140 |
| Giornaliera | Nuota per una lunga distanza | `distance` | 30.000 | 105 | 110 |
| Settimanale | Mangia 400 particelle di cibo | `food_eaten` | 400 | 455 | 700 |
| Settimanale | Sconfiggi 40 creature | `kills` | 40 | 585 | 900 |
| Settimanale | Ottieni 1.500 XP in party | `party_xp` | 1.500 | 650 | 900 |
| Settimanale | Partecipa a 8 eventi | `events_joined` | 8 | 520 | 800 |
| Settimanale | Vinci 5 minigiochi | `games_won` | 5 | 585 | 900 |
| Settimanale | Scopri 15 zone speciali | `zones_found` | 15 | 390 | 650 |
| Permanente | Raggiungi la massa 300 nella goccia | `max_mass` | 300 | 520 | 800 |
| Permanente | Diventa Dominante | `max_mass` | 160 | 260 | 400 |
| Permanente | Lascia la goccia con un corpo nuovo | `ascensions` | 1 | 650 | 1.000 |
| Permanente | Arriva alla Costa | `world` | 2 | 780 | 1.200 |
| Permanente | Arriva nell'Oceano | `world` | 4 | 1.950 | 4.000 |
| Permanente | Diventa un Pesciolino (massa 10.000) | `max_mass` | 10.000 | 1.170 | 2.200 |
| Permanente | Diventa un Leviatano (massa 100.000) | `max_mass` | 100.000 | 5.200 | 10.000 |
| Permanente | Raggiungi 1.000.000 di punti | `max_mass` | 1.000.000 | 7.800 | 15.000 |
| Permanente | Raggiungi 100.000.000 di punti | `max_mass` | 100.000.000 | 15.600 | 30.000 |
| Permanente | Cattura 5 pesci d'oro | `golden_caught` | 5 | 520 | 700 |
| Permanente | Vinci 15 minigiochi | `games_won` | 15 | 910 | 1.400 |
| Permanente | Attraversa 100 anelli | `rings_passed` | 100 | 455 | 700 |
| Permanente | Mangia 60 prede in un solo boccone | `swallowed` | 60 | 390 | 600 |
| Permanente | Cattura 25 pesci | `fish_eaten` | 25 | 455 | 700 |
| Permanente | Crea 5 specie | `species_created` | 5 | 260 | 300 |
| Permanente | Sblocca 20 elementi | `parts_unlocked` | 20 | 390 | 500 |
| Permanente | Vivi 15 minuti senza morire | `best_life_s` | 900 | 455 | 700 |
| Regione | Sopravvivi 4 minuti nella Foresta di alghe | `biome_forest_s` | 240 | 155 | 180 |
| Regione | Sopravvivi 4 minuti nei sedimenti | `biome_sediment_s` | 240 | 180 | 200 |
| Regione | Sopravvivi 4 minuti nella Barriera | `biome_reef_s` | 240 | 210 | 240 |
| Regione | Sopravvivi 3 minuti alle Bocche idrotermali | `biome_volcanic_s` | 180 | 285 | 320 |
| Regione | Sopravvivi 3 minuti nell'Abisso | `biome_abyss_s` | 180 | 340 | 380 |
| Regione | Sopravvivi 4 minuti nella Prateria di posidonia | `biome_meadow_s` | 240 | 310 | 400 |
| Regione | Resta 4 minuti nell'Estuario | `biome_estuary_s` | 240 | 325 | 420 |
| Regione | Resta 4 minuti nella Scogliera | `biome_cliffs_s` | 240 | 340 | 440 |
| Regione | Resta 4 minuti nel Giardino di coralli | `biome_coralgarden_s` | 240 | 390 | 520 |
| Regione | Resta 4 minuti nel Mare dei sargassi | `biome_sargasso_s` | 240 | 415 | 560 |
| Regione | Resta 4 minuti sul Monte sommerso | `biome_seamount_s` | 240 | 495 | 680 |
| Regione | Resta 4 minuti nelle Acque gelide | `biome_coldsea_s` | 240 | 520 | 720 |
| Regione | Sopravvivi 4 minuti tra le Mangrovie | `biome_mangrove_s` | 240 | 325 | 420 |
| Regione | Sopravvivi 4 minuti nel Bosco di laminarie | `biome_kelpwood_s` | 240 | 340 | 440 |
| Regione | Sopravvivi 4 minuti nella Laguna di sabbia | `biome_lagoon_s` | 240 | 340 | 440 |
| Regione | Sopravvivi 4 minuti nel Giardino di gorgonie | `biome_gorgonia_s` | 240 | 365 | 480 |
| Regione | Sopravvivi 4 minuti in Mare aperto | `biome_openblue_s` | 240 | 390 | 520 |
| Regione | Sopravvivi 3 minuti sulla Scarpata profonda | `biome_dropoff_s` | 180 | 440 | 600 |
| Evoluzione | Sblocca una specializzazione | `specializations` | 1 | 195 | 250 |
| Evoluzione | Evolvi 10 volte in partita | `evolutions` | 10 | 390 | 500 |
| Squadra | Resta vicino al party per 10 minuti | `party_s` | 600 | 260 | 300 |
| Squadra | Raccogli 90 cibi con il party | `party_food` | 90 | 285 | 350 |
| Squadra | Sconfiggi un Predatore antico in party | `party_boss` | 1 | 455 | 600 |

## Appendice C. Obiettivi

| Obiettivo | Contatore | Valore | DNA | XP |
|---|---|---|---|---|
| Primo boccone | `food_eaten` | 1 | 130 | 20 |
| Brucatore: 300 alghe | `algae_eaten` | 300 | 325 | 300 |
| Cacciatore: 25 vittorie | `kills` | 25 | 260 | 300 |
| Superpredatore: 250 vittorie | `kills` | 250 | 1.040 | 1.500 |
| Colosso: massa 300 | `max_mass` | 300 | 390 | 500 |
| Antico: 30 minuti di vita | `best_life_s` | 1.800 | 520 | 800 |
| Nomade: 500.000 unità percorse | `distance` | 500.000 | 390 | 500 |
| Simbiosi: un'ora in party | `party_s` | 3.600 | 520 | 700 |
| Fuori dalla goccia: massa 500 | `max_mass` | 500 | 520 | 700 |
| Leviatano: massa 100.000 | `max_mass` | 100.000 | 5.200 | 10.000 |
| Milionario: 1.000.000 di punti | `max_mass` | 1.000.000 | 6.500 | 12.000 |
| Oltre ogni misura: un miliardo di punti | `max_mass` | 1.000.000.000 | 19.500 | 40.000 |
| Campione degli abissi: 30 minigiochi vinti | `games_won` | 30 | 1.170 | 1.600 |
| Attrazione fatale: 60 potenziamenti | `boosts_taken` | 60 | 520 | 700 |
| Gran bocca: 500 prede in un boccone | `swallowed` | 500 | 520 | 700 |
| Architetto: 10 specie create | `species_created` | 10 | 390 | 400 |
| Collezionista: 40 sblocchi | `parts_unlocked` | 40 | 1.300 | 1.500 |

## Appendice D. Albero evolutivo attuale

Nove rami in `data/tree.json`. I nodi non hanno dipendenze: contano solo livello e DNA.

| Ramo | Nodi |
|---|---|
| Locomozione | Plica natatoria, Flagello corto, Fila di ciglia, Doppio flagello, Pinna laterale, Pinna dorsale, Flagello lungo, Zampa a remo, Pinna caudale, Membrana ondulante, Sifone a getto, Pinna pettorale, Coda a falce, Pinna a nastro, Pinna a frangia, Pinna ad ala, Pinna a getto |
| Nutrizione | Bocca erbivora, Bocca onnivora, Bocca carnivora, Bocca detritivora, Raschiatore, Ventosa, Becco, Proboscide, Bocca segmentata, Becco frantumatore, Becco a uncino, Macina, Filtratore (specializzazione), Detritivoro (specializzazione) |
| Difesa | Spina corta, Placca, Membrana spessa, Aculei, Scudetti ossei, Scudo osseo, Scaglie dure, Strato gelatinoso, Bracci difensivi, Guscio, Corazza di squame, Pelle spessa, Strato di grasso, Squame di cristallo |
| Percezione | Occhio sporgente, Antenna, Occhio infossato, Recettori, Sensore di luce, Occhio composto, Tentacolo sensibile, Barbigli, Organo vibratorio, Occhio luminoso, Grappolo di occhi, Occhio notturno, Anello sensore, Occhio di pesce, Linea laterale, Occhio di falco, Organo sonar, Occhio abissale |
| Metabolismo | Vacuolo energetico, Corda dorsale, Mitocondri, Branchie, Vescica natatoria, Doppio cuore, Fotosintetico (specializzazione) |
| Attacco | Zanna laterale, Mandibole, Corno a lancia, Tentacolo prensile, Filamenti collosi, Ghiandola a nube, Bocca parassita, Lame, Organo elettrico, Mascelle, Rostro, Pungiglione, Chele, Coda a mazza, Corno a trivella, Mascella a sega, Corona di tentacoli, Pinne a lama, Cellule tempesta, Fauci abissali, Parassita (specializzazione) |
| Adattamento | Pelle a impulsi, Termotrofo (specializzazione) |
| Estetica | Macchie, Fascia, Anelli, Noduli, Cresta, Cornetti, Filamenti, Tentacoli decorativi, Occhio ornato, Velo, Fascia dorsale, Fotofori, Esca luminosa, Piuma di vetro, Vela dorsale |
| Cooperazione | Simbionte, Simbiotico (specializzazione) |

## Appendice E. Motivi e materiali

| Tipo | Nome | Livello | DNA |
|---|---|---|---|
| Motivo | Nessuno | 1 | 0 |
| Motivo | Maculato | 1 | 0 |
| Motivo | Striato | 1 | 0 |
| Motivo | Marmorizzato | 2 | 80 |
| Motivo | Punteggiato | 1 | 0 |
| Motivo | Cellulare | 2 | 80 |
| Motivo | Reticolato | 3 | 100 |
| Motivo | Segmentato | 1 | 40 |
| Motivo | Ondulato | 2 | 80 |
| Motivo | A chiazze | 4 | 120 |
| Motivo | Venature | 4 | 120 |
| Motivo | Radiale | 3 | 100 |
| Motivo | Asimmetrico | 5 | 140 |
| Motivo | Scaglie | 5 | 140 |
| Motivo | Anelli | 3 | 100 |
| Motivo | Frecce | 6 | 160 |
| Motivo | Labirinto | 8 | 200 |
| Motivo | Costellazione | 10 | 240 |
| Motivo speciale | Italia | 1 | 2.000 |
| Motivo speciale | Stati Uniti | 1 | 2.500 |
| Motivo speciale | Francia | 1 | 2.000 |
| Motivo speciale | Germania | 1 | 2.000 |
| Motivo speciale | Spagna | 1 | 2.000 |
| Motivo speciale | Giappone | 1 | 2.000 |
| Motivo speciale | Brasile | 1 | 2.500 |
| Motivo speciale | Regno Unito | 1 | 2.500 |
| Motivo speciale | Pagliaccio | 1 | 3.000 |
| Motivo speciale | Ape | 1 | 1.500 |
| Motivo speciale | Tigre | 1 | 1.800 |
| Motivo speciale | Anguria | 1 | 1.800 |
| Motivo speciale | Arcobaleno | 1 | 4.000 |
| Motivo speciale | Oro | 1 | 5.000 |
| Motivo speciale | Galassia | 1 | 5.000 |
| Motivo speciale | Lava | 1 | 6.000 |
| Materiale | Membrana | 1 | 0 |
| Materiale | Gelatina | 1 | 0 |
| Materiale | Velluto | 2 | 60 |
| Materiale | Chitina | 3 | 120 |
| Materiale | Perla | 5 | 180 |
| Materiale | Vetro | 7 | 220 |
| Materiale | Abissale | 9 | 260 |
| Materiale | Opale | 12 | 320 |
| Materiale | Pelle | 1 | 0 |
| Materiale | Pelle lucida | 1 | 0 |
| Materiale | Cuoio | 1 | 0 |
| Materiale | Pelle oceanica | 1 | 0 |

## Appendice F. Come sono stati ottenuti i numeri

Script temporanei, tenuti fuori dal progetto, hanno istanziato le classi del gioco in modalità senza finestra e con una cartella dati separata. Hanno calcolato: statistiche iniziali per razza e mondo, tabella delle masse, bocconi necessari, fame da fermi, in nuoto e in scatto, crescita passiva delle specializzazioni, effetto di ogni parte, rendimenti decrescenti, rapporti e guadagni di ingestione, colpi necessari per abbattere, generazione dei mondi con seme 6, popolazione dopo 20 secondi. Nessun file del gioco, salvataggio o configurazione è stato modificato; l'unico file nuovo nel progetto è questo rapporto.
