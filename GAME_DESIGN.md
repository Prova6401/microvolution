# Regole del gioco

## Ciclo
Mangiare, crescere, combattere o fuggire, entrare in una Camera Evolutiva, modificare la creatura, ripartire. DNA, livello e taglia restano tra una partita e l'altra; morendo si perde una parte della taglia.

## Cinque mondi (`data/stages.json`)
| | Goccia | Acque basse | Costa | Barriera | Oceano |
|---|---|---|---|---|---|
| Massa mostrata | 10 → 300 | 300 → 2.500 | 2.500 → 10.000 | 10.000 → 35.000 | da 35.000, senza fine |
| Per passare: regioni | tutte (6) | tutte (4) | tutte (4) | tutte (5) | — |
| Per passare: luoghi | 12 | 35 | 45 | 45 | — |
| Per passare: sfide | 2 | 4 | 5 | 6 | — |
| Taglia che resta morendo | 60% | 75% | 75% | 75% | 50% |
| Raggio della mappa | 16.000 | 40.000 | 60.000 | 80.000 | 110.000 |
| Camere Evolutive | 30 | 140 | 210 | 290 | 430 |
| Massa mostrata / simulata | 1 | 3 | 18 | 72 | 250 |
| Ambienti | Acque luminose, Foresta di alghe, Barriera corallina, Distesa di sedimenti, Bocche idrotermali, Abisso | Laguna di sabbia, Radici di mangrovia, Estuario, Prateria di posidonia | Scogliera, Estuario, Prateria di posidonia, Bosco di laminarie | Giardino di coralli, Bosco di gorgonie, Bosco di laminarie, Scarpata profonda, Mare dei sargassi | Mare aperto, Monte sommerso, Acque gelide, Scarpata profonda, Mare dei sargassi |

La crescita è continua: il mondo dopo comincia alla stessa grandezza in cui finisce quello prima. Le creature del mondo precedente ci sono ancora, piccole, e si ingoiano in un boccone (da 2,5 volte più leggere in su). Chi appartiene ai mondi successivi si vede solo sullo sfondo, sfocato e intoccabile (`distant_giants.gd`): in primo piano nuotano solo creature del proprio mondo o di quelli prima.

**Un mondo che esiste anche quando nessuno guarda** (`Population`, `Pastures`). Ogni concorrente e ogni branco ha un nome, una taglia e un posto nella mappa, e continua a viaggiare anche lontano da tutti: da 400 nella goccia a 4.000 nell'oceano. Diventano creature vere solo attorno a chi gioca, e tornano un appunto quando restano indietro. Nessuno viene mai spostato verso un giocatore; quando uno muore, un altro nasce altrove. La classifica conta tutti.

**Il passaggio** (`Passage`, campo `path` in `stages.json`). La taglia da sola non basta: bisogna aver nuotato in tutte le regioni del mondo, scoperto un certo numero di luoghi (zone fertili, zone contese, nicchie) e superato alcune sfide (podio in un minigioco, o almeno l'8% dei danni a un guardiano). Il cammino appartiene al giocatore, non alla vita: resta dopo la morte e tra una partita e l'altra, nelle statistiche del profilo (`w1_b_lagoon`, `w1_zones`, `w1_games`). Un mondo già superato chiede solo la taglia. Sullo schermo c'è una bolla che si riempie; toccandola si apre l'elenco di ciò che manca, e da lì si segna sulla mappa la regione, il luogo o la sfida più vicina.

**Metamorfosi.** Completato il passaggio la creatura si gonfia per 3,2 secondi, intoccabile, poi si apre l'editor e non si esce finché il corpo non è adatto al mondo nuovo. Le parti da piccolo organismo (ciglia, flagelli, occhi semplici…) non reggono più e vengono tolte; servono coda, arti, branchie e un corpo più affusolato, sempre più da pesce (`needs` in `stages.json`, stesse regole nel backend). Una proposta già pronta e gratuita è sempre disponibile. Durante la modifica il mondo aspetta se si gioca da soli; in compagnia si resta intoccabili. DNA, statistiche e missioni della partita proseguono.

Chi muore rinasce nel mondo in cui era, con una parte della taglia (`keep`). Chi esce riparte dalla taglia che aveva; se lo stavano attaccando, da quella che avrebbe avuto morendo. Un mondo raggiunto una volta si può scegliere come partenza.

**Quanto si cresce.** Una persona ingoiata cede tutti i suoi punti; bot e animali solo una parte (`feed`), il cibo un'altra (`graze`). Tutto rende sempre meno man mano che ci si allontana dalla taglia di partenza del mondo (`slow`): il primo pasto conta, il centesimo quasi niente. Ogni boccone rende al massimo una piccola parte della propria massa (`meal_max`), un corpo grande consuma di più (`decay`), e il cibo mangiato impiega minuti a ricrescere. Nell'ultimo oceano non c'è un tetto. Quello che si trova cresce insieme al giocatore (`swell_exponent`) e alcuni concorrenti, sparsi per la mappa, crescono con lui (`rival_mass`), così resta sempre qualcuno alla sua altezza. Il corpo smette di ingrandirsi sullo schermo quando coprirebbe la mappa; i punti no.

**Potenziamenti.** Calamita (il cibo vola verso di te), punti doppi, turbo, scudo, banchetto (cibo tutto attorno), onda (allontana chi è vicino). Si trovano nel mare e negli eventi, e li vedono tutti.

## Eventi e sfide (`data/events.json`)
| Tipo | Che cosa succede |
|---|---|
| Sfide | Corsa agli anelli, Re della corrente (restare nel cerchio), Abbuffata (mangiare di più), Assedio (resistere ai cacciatori). Punteggio, classifica e premio ai primi |
| Tesori | Pesce d'oro, calamite, doni, corsa all'oro, banchetto, balena affondata, fioritura, DNA raro, nettare |
| Mare vivo | Migrazione, banco, superpredatore, vortice, corrente, acqua torbida, eruzione |

Nascono in un punto qualunque della mappa (`per_zone`, `count`), lontani tra loro e mai sotto gli occhi di qualcuno. Aspettano qualche minuto (`wait_s`): cominciano quando un giocatore è quasi arrivato (`wake`), altrimenti svaniscono e ne nasce un altro altrove. La mappa grande mostra tutte le sfide e i guardiani; tesori e fenomeni si scoprono solo da vicino.

## Livelli di crescita (massa mostrata)
Micro 0, Piccolo 25, Sviluppato 80, Dominante 160, Larva 300, Girino 900, Protopesce 2.500, Corazzato 5.000, Pesciolino 10.000, Pesce 16.000, Pesce predatore 25.000, Pesce grande 35.000, Gigante 50.000, Titano 70.000, Leviatano 100.000, Behemoth 200.000, Colosso 500.000, Sovrano degli oceani 1 milione, Leggenda vivente 2,5, Forza della natura 5, Isola vivente 10, Continente vivente 25, Pianeta vivente 50, Divinità del mare 100 milioni.

## Creatura
Corpo da 3 a 10 segmenti, fino a 48 parti (109 disponibili, ognuna adatta a certi mondi), colori, motivi, materiali. Le parti cambiano le statistiche con rendimenti decrescenti; la complessità massima cresce con il livello del giocatore. Diete: erbivora, onnivora, carnivora. Sei specializzazioni.

## Cibo
32 tipi: alghe, plancton e detriti nella goccia; larve, vermi, uova, molluschi, crostacei, piante marine, pesciolini, meduse e carne nei mondi successivi. La dieta decide quanto rende ognuno.

È raro e appartiene ai luoghi (`world` in `balance.json`). La mappa è divisa in appezzamenti: metà quasi vuoti, un terzo normali, pochi ricchi (`food_mix`), uguali per tutti; nel primo mondo i vuoti sono meno poveri (`barren`), e chi arriva trova sempre qualche boccone adatto alla sua bocca. Zone fertili e contese ne hanno di più, le nicchie nascoste offrono bocconi pregiati. Una zona svuotata torna piena in cinque minuti (`food_regrow_s`), anche se nessuno la guarda. Ogni boccone vale tre volte la tabella (`food_worth`).

## Obiettivi
60 missioni (introduzione, giornaliere, settimanali, permanenti, di ambiente, di squadra, di evoluzione) e 17 obiettivi, in `data/missions.json` e `data/achievements.json`.

## Modalità
"Gioca": partita aperta contro bot e chi sta giocando (fino a 8 persone), da soli se manca la rete. "Amici": in squadra (5) o rivali (8) con un codice partita, oppure "Raggiungi" su un amico della lista. Dall'elenco dei giocatori in partita si chiedono amicizia e party: l'altro risponde da un avviso, senza fermarsi. Chi ospita può uscire: la partita passa a un altro. Sandbox senza ricompense dalla pagina Creature, tutorial al primo avvio. Il server dedicato esiste ed è provato in locale, non pubblicato.
