# Regole del gioco

## Ciclo
Mangiare, crescere, combattere o fuggire, entrare in una Camera Evolutiva, modificare la creatura, ripartire. Il DNA e il livello restano tra una partita e l'altra; la massa si perde morendo.

## Cinque mondi (`data/stages.json`)
| | Goccia | Acque basse | Costa | Barriera | Oceano |
|---|---|---|---|---|---|
| Massa mostrata | 10 → 300 | 300 → 2.500 | 2.500 → 10.000 | 10.000 → 35.000 | da 35.000, senza fine |
| Raggio della mappa | 16.000 | 40.000 | 60.000 | 80.000 | 110.000 |
| Camere Evolutive | 30 | 140 | 210 | 290 | 430 |
| Massa mostrata / simulata | 1 | 3 | 18 | 72 | 250 |
| Ambienti | Acque luminose, Foresta di alghe, Barriera corallina, Distesa di sedimenti, Bocche idrotermali, Abisso | Laguna di sabbia, Radici di mangrovia, Estuario, Prateria di posidonia | Scogliera, Estuario, Prateria di posidonia, Bosco di laminarie | Giardino di coralli, Bosco di gorgonie, Bosco di laminarie, Scarpata profonda, Mare dei sargassi | Mare aperto, Monte sommerso, Acque gelide, Scarpata profonda, Mare dei sargassi |

La crescita è continua: il mondo dopo comincia alla stessa grandezza in cui finisce quello prima. Le creature del mondo precedente ci sono ancora, piccole, e si ingoiano in un boccone (da 2,5 volte più leggere in su). Chi appartiene ai mondi successivi si vede solo sullo sfondo, sfocato e intoccabile (`distant_giants.gd`): in primo piano nuotano solo creature del proprio mondo o di quelli prima. Cibo e branchi seguono i giocatori, perché le mappe sono troppo grandi per riempirle tutte.

**Metamorfosi.** Alla massa di passaggio la creatura si gonfia per 3,2 secondi, intoccabile, poi si apre l'editor e non si esce finché il corpo non è adatto al mondo nuovo. Le parti da piccolo organismo (ciglia, flagelli, occhi semplici…) non reggono più e vengono tolte; servono coda, arti, branchie e un corpo più affusolato, sempre più da pesce (`needs` in `stages.json`, stesse regole nel backend). Una proposta già pronta e gratuita è sempre disponibile. Durante la modifica il mondo aspetta se si gioca da soli; in compagnia si resta intoccabili. DNA, statistiche e missioni della partita proseguono.

Chi muore rinasce nel mondo in cui era. Un mondo raggiunto una volta si può scegliere come partenza.

**Quanto si cresce.** Ogni boccone rende al massimo una piccola parte della propria massa (`meal_max`), un corpo grande consuma di più (`decay`), e il cibo si rinnova lontano dai bordi e dai giocatori fermi. Nell'ultimo oceano non c'è un tetto. Quello che si trova cresce insieme al giocatore (`swell_exponent`) e alcuni concorrenti lo inseguono (`rival_mass`), così resta sempre qualcuno alla sua altezza. Il corpo smette di ingrandirsi sullo schermo quando coprirebbe la mappa; i punti no.

**Potenziamenti.** Calamita (il cibo vola verso di te), punti doppi, turbo, scudo, banchetto (cibo tutto attorno), onda (allontana chi è vicino). Si trovano nel mare e negli eventi, e li vedono tutti.

## Eventi e sfide (`data/events.json`)
| Tipo | Che cosa succede |
|---|---|
| Sfide | Corsa agli anelli, Re della corrente (restare nel cerchio), Abbuffata (mangiare di più), Assedio (resistere ai cacciatori). Punteggio, classifica e premio ai primi |
| Tesori | Pesce d'oro, calamite, doni, corsa all'oro, banchetto, balena affondata, fioritura, DNA raro, nettare |
| Mare vivo | Migrazione, banco, superpredatore, vortice, corrente, acqua torbida, eruzione |

## Livelli di crescita (massa mostrata)
Micro 0, Piccolo 25, Sviluppato 80, Dominante 160, Larva 300, Girino 900, Protopesce 2.500, Corazzato 5.000, Pesciolino 10.000, Pesce 16.000, Pesce predatore 25.000, Pesce grande 35.000, Gigante 50.000, Titano 70.000, Leviatano 100.000, Behemoth 200.000, Colosso 500.000, Sovrano degli oceani 1 milione, Leggenda vivente 2,5, Forza della natura 5, Isola vivente 10, Continente vivente 25, Pianeta vivente 50, Divinità del mare 100 milioni.

## Creatura
Corpo da 3 a 10 segmenti, fino a 48 parti (109 disponibili, ognuna adatta a certi mondi), colori, motivi, materiali. Le parti cambiano le statistiche con rendimenti decrescenti; la complessità massima cresce con il livello del giocatore. Diete: erbivora, onnivora, carnivora. Sei specializzazioni.

## Cibo
32 tipi: alghe, plancton e detriti nella goccia; larve, vermi, uova, molluschi, crostacei, piante marine, pesciolini, meduse e carne nei mondi successivi. La dieta decide quanto rende ognuno.

## Obiettivi
60 missioni (introduzione, giornaliere, settimanali, permanenti, di ambiente, di squadra, di evoluzione) e 17 obiettivi, in `data/missions.json` e `data/achievements.json`.

## Modalità
"Gioca": partita aperta contro bot e chi sta giocando (fino a 8 persone), da soli se manca la rete. "Amici": in squadra (5) o rivali (8) con un codice partita, oppure "Raggiungi" su un amico della lista. Dall'elenco dei giocatori in partita si chiedono amicizia e party: l'altro risponde da un avviso, senza fermarsi. Chi ospita può uscire: la partita passa a un altro. Sandbox senza ricompense dalla pagina Creature, tutorial al primo avvio. Il server dedicato esiste ed è provato in locale, non pubblicato.
