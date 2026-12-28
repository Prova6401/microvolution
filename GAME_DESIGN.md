# Regole del gioco

## Ciclo
Scegliere una razza, mangiare, crescere, combattere o fuggire, entrare in una Camera Evolutiva, modificare la creatura, potenziarla con il DNA, ripartire. DNA, livello e taglia restano tra una partita e l'altra; morendo si perde una parte della taglia.

## Percorso evolutivo (`diets` in `data/balance.json`)
Un account ha tre posti: tre esseri, ognuno con il suo nome e la sua razza, scelta alla nascita e definitiva. Le forme dello stesso essere nei vari mondi hanno la stessa razza. Livello, DNA, parti e potenziamenti sono dell'account.

| | Erbivoro | Onnivoro | Carnivoro |
|---|---|---|---|
| Crescita | ×2 | ×1 | ×0,5 |
| Attacco | ×0,85 | ×1 | ×2, anche dopo i potenziamenti |
| Vita | ×1,2 | ×1 | ×0,85 |
| Velocità | ×1 | ×1 | ×1,08 |
| Consumo | ×0,9 | ×1 | ×1 |
| Quanto dev'essere più piccolo chi si ingoia | ×1,35 | ×1 | ×0,95 |
| Mangia | solo piante | tutto | solo carne |

L'erbivoro può uccidere un carnivoro ma non se ne nutre. Può ingoiare chi è molto più piccolo, solo con un colpo potente e con una resa di un quarto (`herb_gulp`). In cambio le piante ricrescono in fretta attorno a lui, sempre fuori dalla sua vista (`browse_ticks`, `browse_near`).

## Genoma (`data/genetics.json`, `genetics.gd`, `biology.gd`)
A ogni metamorfosi si sceglie un carattere tra i quattro della propria razza per quel passaggio. È permanente, gratuito e appartiene all'essere, non all'account: 12 caratteri per passaggio, 48 in tutto, 256 combinazioni per razza.

- **Due sistemi distinti.** I caratteri genetici sono per sempre. I sei adattamenti fisiologici (`spec`) si comprano e si cambiano nell'editor. Quando fanno la stessa cosa usano lo stesso codice, e il più debole conta per il 35% (`limits.same`).
- **Ogni carattere ha un difetto** e almeno una condizione o un modo di giocare in cui rende. Gli effetti sono dati (`fx`: che cosa, quanto, quando); nessun carattere ha codice suo sparso in giro.
- **Limiti.** La somma dei soli caratteri permanenti e quella con le condizioni del momento hanno due tetti (`limits.*.perm` e `.all`): attacco +35% e +50%, vita +45%, velocità +25% e +35%, crescita +40% e +50%, consumo −35% e −45%.
- **Condizioni graduali.** Luce, buio, vegetazione, fondale, mare aperto e torbidità accendono gli effetti in proporzione, mai di colpo su un confine.
- **Scelte mancanti.** Chi ha già superato dei mondi sceglie al primo ingresso i caratteri che gli spettano.
- **Concorrenti.** Ne hanno quanti il loro mondo consente, adatti alla regione in cui vivono, e li usano: cercano luce, carcasse, nutrienti, ripari, compagni.

## Ambiente
`WorldDef.eco_at` descrive ogni punto: luce, vegetazione, riparo, fondale, mare aperto, profondità, nutrienti, temperatura, torbidità, corrente (`eco` in `data/biomes.json`). Ai confini i valori sfumano. È calcolato dal seme, quindi è uguale per tutti.

- **Carcasse** (`carcasses.gd`): fresche per 35 secondi, guaste per 45, detrito per 60. Ogni fase vale meno della precedente (×0,65); un terzo di ciò che resta diventa nutrienti.
- **Nutrienti disciolti**: vivono negli appezzamenti del cibo, si consumano e tornano in due minuti e mezzo.
- **Fotosintesi e osmosi** danno energia in proporzione a luce e nutrienti. La massa che ne viene ha un tetto legato a quanto si è mangiato davvero (`passive`): da fermi non si passa di mondo.
- **Filtrazione**: toglie dal mare le particelle che raccoglie, con un ritmo massimo e di più se si nuota.

## Combattimento (`data/attacks.json`, `strikes.gd`)
Vita e attacco crescono con la massa (`power_exponent`), con le parti e con i potenziamenti. Il tipo di attacco lo decidono bocca e armi: morso, beccata, stretta, risucchio, trafittura, taglio, frustata, scossa, veleno; ognuno ha portata, angolo, ritmo ed effetti suoi. Una pressione è un colpo. Tenendo premuto almeno 0,4 secondi il rilascio dà un colpo potente, fino a 2,6 volte il danno dopo 1,1 secondi, che costa energia. Un colpo non toglie mai più di una parte della vita di una persona (`max_hit_player`). Durata degli scontri: `tests/duel.tscn`.

**Ingoiare un'altra persona** dà solo la massa che la vittima perde davvero, qualunque sia il bonus del momento, e quella massa non finisce anche nella carcassa.

**Mole** (`inertia` in `stages.json`, `motion.gd`). Crescendo in un mondo si nuota più forte in linea retta, ma lo scatto rende meno e costa di più, e virata e ripartenza rallentano. Inseguimenti misurati con `tests/chase.tscn`.

## Potenziamenti permanenti (`upgrades` in `data/balance.json`)
Attacco, vita, corazza, velocità, vista, bocca, energia. Nessun tetto, tranne il livello dell'account. Attacco e vita crescono del 2% a grado, la corazza dell'1%, sempre in linea retta: il doppio arriva al grado 50. Gli altri rallentano, perché velocità e vista infinite romperebbero il gioco. Cinque gradi danno al massimo il 10%, così potenziarsi serve sempre e non rende banali gli scontri. Gli abitanti di ogni mondo hanno gradi propri (`wild`).

Si comprano solo in partita, dentro una Camera Evolutiva: entrandoci si sceglie tra potenziarsi e cambiare il corpo. Una freccia indica sempre la Camera più vicina (`_guide_chamber`) e chi comincia nasce vicino a una (`home_near`).

## DNA per strada (`strand_*` in `data/balance.json`)
Circa ogni minuto, a chi si sposta compare un filamento di DNA appena oltre ciò che vede, nella direzione in cui va: tre eliche nella goccia, una in più per ogni mondo.

## Campo visivo (`sight` in `data/balance.json`)
Attorno alla creatura si vede un cerchio, oltre è buio. Lo allargano occhi, sensi e potenziamento della vista. Il server manda solo ciò che sta dentro il cerchio o che i sensi percepiscono.

## Cinque mondi (`data/stages.json`)
| | Goccia | Acque basse | Costa | Barriera | Oceano |
|---|---|---|---|---|---|
| Massa mostrata | 10 → 300 | 300 → 2.500 | 2.500 → 10.000 | 10.000 → 35.000 | da 35.000, senza fine |
| Per passare: regioni | tutte (6) | tutte (4) | tutte (4) | tutte (5) | — |
| Per passare: luoghi | 12 | 35 | 45 | 45 | — |
| Per passare: sfide | 2 | 4 | 5 | 6 | — |
| Taglia che resta morendo | 60% | 75% | 75% | 75% | 50% |
| Raggio della mappa | 16.000 | 40.000 | 60.000 | 80.000 | 110.000 |
| Camere Evolutive | 45 | 200 | 300 | 410 | 600 |
| Massa mostrata / simulata | 1 | 3 | 18 | 72 | 250 |
| Ambienti | Acque luminose, Foresta di alghe, Barriera corallina, Distesa di sedimenti, Bocche idrotermali, Abisso | Laguna di sabbia, Radici di mangrovia, Estuario, Prateria di posidonia | Scogliera, Estuario, Prateria di posidonia, Bosco di laminarie | Giardino di coralli, Bosco di gorgonie, Bosco di laminarie, Scarpata profonda, Mare dei sargassi | Mare aperto, Monte sommerso, Acque gelide, Scarpata profonda, Mare dei sargassi |

La crescita è continua: il mondo dopo comincia alla stessa grandezza in cui finisce quello prima. Le creature del mondo precedente ci sono ancora, piccole, e si ingoiano in un boccone (da 2,5 volte più leggere in su). Chi appartiene ai mondi successivi si vede solo sullo sfondo, sfocato e intoccabile (`distant_giants.gd`): in primo piano nuotano solo creature del proprio mondo o di quelli prima.

**Un mondo che esiste anche quando nessuno guarda** (`Population`, `Pastures`). Ogni concorrente e ogni branco ha un nome, una taglia e un posto nella mappa, e continua a viaggiare anche lontano da tutti: da 400 nella goccia a 4.000 nell'oceano. Diventano creature vere solo attorno a chi gioca, e tornano un appunto quando restano indietro. Nessuno viene mai spostato verso un giocatore; quando uno muore, un altro nasce altrove. La classifica conta tutti.

**Il passaggio** (`Passage`, campo `path` in `stages.json`). La taglia da sola non basta: bisogna aver nuotato in tutte le regioni del mondo, scoperto un certo numero di luoghi (zone fertili, zone contese, nicchie) e superato alcune sfide (podio in un minigioco, o almeno l'8% dei danni a un guardiano). Il cammino appartiene al giocatore, non alla vita: resta dopo la morte e tra una partita e l'altra, nelle statistiche del profilo (`w1_b_lagoon`, `w1_zones`, `w1_games`). Un mondo già superato chiede solo la taglia. Sullo schermo c'è una bolla che si riempie; toccandola si apre l'elenco di ciò che manca, e da lì si segna sulla mappa la regione, il luogo o la sfida più vicina.

**Metamorfosi.** Completato il passaggio la creatura si gonfia per 3,2 secondi, intoccabile, poi si apre l'editor e non si esce finché il corpo non è adatto al mondo nuovo. Le parti da piccolo organismo (ciglia, flagelli, occhi semplici…) non reggono più e vengono tolte; servono coda, arti, branchie e un corpo più affusolato, sempre più da pesce (`needs` in `stages.json`, stesse regole nel backend). Una proposta già pronta e gratuita è sempre disponibile. Durante la modifica il mondo aspetta se si gioca da soli; in compagnia si resta intoccabili. DNA, statistiche e missioni della partita proseguono.

Chi muore rinasce nel mondo in cui era, con una parte della taglia (`keep`). Chi esce riparte dalla taglia che aveva; se lo stavano attaccando, da quella che avrebbe avuto morendo. Un mondo raggiunto una volta si può scegliere come partenza.

**Quanto si cresce.** Una persona ingoiata cede tutti i suoi punti; bot e animali solo una parte (`feed`), il cibo un'altra (`graze`). Tutto rende sempre meno man mano che ci si allontana dalla taglia di partenza del mondo (`slow`): il primo pasto conta, il centesimo quasi niente. Ogni boccone rende al massimo una piccola parte della propria massa (`meal_max`), un corpo grande consuma di più (`decay`), e il cibo mangiato impiega minuti a ricrescere. Nell'ultimo oceano non c'è un tetto. Quello che si trova cresce insieme al giocatore (`swell_exponent`) e alcuni concorrenti, sparsi per la mappa, crescono con lui (`rival_mass`), così resta sempre qualcuno alla sua altezza. Il corpo smette di ingrandirsi sullo schermo quando coprirebbe la mappa; i punti no.

**Bolle da raccogliere.** Calamita (il cibo vola verso di te), punti doppi, turbo, scudo, banchetto (cibo tutto attorno), onda (allontana chi è vicino). Si trovano nel mare e negli eventi, e li vedono tutti.

## Eventi e sfide (`data/events.json`)
| Tipo | Che cosa succede |
|---|---|
| Sfide | Corsa agli anelli, Re della corrente (restare nel cerchio), Abbuffata (mangiare di più), Assedio (resistere ai cacciatori). Punteggio, classifica e premio ai primi |
| Tesori | Pesce d'oro, calamite, doni, corsa all'oro, banchetto, balena affondata, fioritura, DNA raro, nettare |
| Mare vivo | Migrazione, banco, superpredatore, vortice, corrente, acqua torbida, eruzione |

Nascono in un punto qualunque della mappa (`per_zone`, `count`), lontani tra loro e mai sotto gli occhi di qualcuno. Aspettano qualche minuto (`wait_s`): cominciano quando un giocatore è quasi arrivato (`wake`), altrimenti svaniscono e ne nasce un altro altrove. La mappa grande mostra tutte le sfide e i guardiani; tesori e fenomeni si scoprono solo da vicino.

## Specie e grandezza
52 specie con cinque gradi ciascuna, dal protobatterio alla creatura-oceano (`tiers` in `data/balance.json`). Accanto ai punti c'è la grandezza vera (`sizes`): 0,1 µm all'inizio, 0,5 mm all'uscita dalla goccia, 12 cm sulla costa, 1,2 m nella barriera, 25 m a 10 milioni di punti, 30 m al massimo.

## Animali veri e simili (`data/species.json`, `species.gd`)
- 98 animali disegnati a mano: 14 nella goccia, 18 nelle acque basse, 20 sulla costa, 20 nella barriera, 26 nell'oceano. Compaiono anche nei due mondi successivi, dove sono piccoli.
- Chi nasce in un mondo è un animale vero sei volte su dieci (`species/real_share`), altrimenti una creatura inventata. La specie dipende da taglia, indole, ambiente e da ciò che mangia, con le stesse proporzioni di carnivori ed erbivori di prima.
- Ogni esemplare varia un poco in tinta e proporzioni; il 12% ha la livrea di una specie vicina.
- **Simili:** il 4% degli abitanti è della stirpe di un giocatore, e tre branchi stanno vicino a dove comincia. È simile anche chi appartiene allo stesso animale: un corpo passa per una specie quando le somiglia almeno all'80%, contando soprattutto le parti.
- Tra simili non ci si attacca e non ci si mangia, in nessuna direzione. Chi ha il carattere Cannibale può farlo, e allora l'altro può difendersi. Tra due giocatori la regola non vale.

## Creatura
Corpo da 3 a 10 segmenti, fino a 48 parti (186 disponibili, ognuna adatta a certi mondi), colori, motivi, materiali. Le parti cambiano le statistiche con rendimenti decrescenti; la complessità massima cresce con il livello del giocatore. Sei adattamenti fisiologici, più i quattro caratteri del genoma. Le skin (`skin` in `data/looks.json`) cambiano solo i colori.

## Cibo
36 tipi: alghe, plancton e detriti nella goccia; larve, vermi, uova, molluschi, crostacei, piante marine, pesciolini, meduse e carne nei mondi successivi. La dieta decide quanto rende ognuno; le etichette (`tags` in `data/foods.json`: alga, macroalga, erba, fitoplancton, particella, guscio, fondale, carcassa…) dicono su quali agiscono i caratteri genetici.

È raro e appartiene ai luoghi (`world` in `balance.json`). La mappa è divisa in appezzamenti: metà quasi vuoti, un terzo normali, pochi ricchi (`food_mix`), uguali per tutti; nel primo mondo i vuoti sono meno poveri (`barren`), e chi arriva trova sempre qualche boccone adatto alla sua bocca. Zone fertili e contese ne hanno di più, le nicchie nascoste offrono bocconi pregiati. Una zona svuotata torna piena in cinque minuti (`food_regrow_s`), anche se nessuno la guarda. Ogni boccone vale tre volte la tabella (`food_worth`).

## Obiettivi
60 missioni (introduzione, giornaliere, settimanali, permanenti, di ambiente, di squadra, di evoluzione) e 17 obiettivi, in `data/missions.json` e `data/achievements.json`.

## Modalità
"Gioca": partita aperta contro bot e chi sta giocando (fino a 8 persone), da soli se manca la rete. "Amici": in squadra (5) o rivali (8) con un codice partita, oppure "Raggiungi" su un amico della lista. Dall'elenco dei giocatori in partita si chiedono amicizia e party: l'altro risponde da un avviso, senza fermarsi. Chi ospita può uscire: la partita passa a un altro. Sandbox senza ricompense dalla pagina Creature, tutorial al primo avvio. Il server dedicato esiste ed è provato in locale, non pubblicato.
