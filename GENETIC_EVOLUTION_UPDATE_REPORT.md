# MICROVOLUTION 0.8.0 — Rapporto dell'aggiornamento genetico

28/12/2026. Base di partenza: 0.7.0 (commit `e40f7bf`). Pubblicata lo stesso giorno come [0.8.0](https://github.com/gattomorto24/microvolution/releases/tag/v0.8.0).

**In breve.** L'aggiornamento è completo e integrato: 48 caratteri permanenti, scelta durante la metamorfosi, ambiente, carcasse, nutrienti, concorrenti, rete, salvataggi, testi e grafica. Le prove eseguite sono passate; tre gruppi in rete sono falliti una volta con il PC carico e sono passati ripetuti da soli. Non è mai stata provata su un telefono, un Mac o un Linux veri.

**Da fare:**
1. eseguire `backend/sql/supabase_accounts.sql` sul progetto Supabase vero (non l'ho fatto: è un'operazione di produzione);
2. provarlo su un telefono vero e con più persone: qui i numeri vengono da giocatori automatici su un PC.

Chi ha la 0.7 non può giocare insieme a chi ha la 0.8: il protocollo di rete passa da 9 a 10.

---

## 1. Funzionalità implementate

| Capitolo della richiesta | Che cosa c'è adesso |
|---|---|
| §2 Struttura | Quattro scelte permanenti e gratuite, una per metamorfosi, quattro alternative per razza. Appartengono all'essere, non all'account né al corpo |
| §3 Razze | Moltiplicatori di vita, velocità, attacco, consumo e ingestione per razza, in `data/balance.json` |
| §4 Due sistemi | "Caratteri genetici permanenti" e "Adattamenti fisiologici" (le sei specializzazioni di prima). Dove fanno la stessa cosa condividono il codice; il più debole conta per il 35% |
| §5–8 Caratteri | Tutti e 48, elencati al capitolo 4 |
| §9 Ambiente | Profilo di ogni punto della mappa, con passaggi graduali tra le regioni |
| §10–14 Cibo | Etichette biologiche sugli alimenti, quattro alimenti nuovi, carcasse, nutrienti disciolti, fotosintesi unica, filtrazione vera |
| §15 Ingestione | Rapporti per razza, erbivoro con colpo potente, minimo sotto cui non si scende, massa tra giocatori limitata a quella persa |
| §16–17 Effetti e limiti | Un solo sistema guidato dai dati, due tetti per ogni statistica |
| §18 Velocità e fame | Mole, scatto e consumo rivisti, misurati con inseguimenti simulati |
| §19 Concorrenti | Genoma adatto al luogo e comportamento che lo usa |
| §20–23 Interfaccia | Scelta nella metamorfosi, pagina Genoma, indicatori, 16 mutazioni visibili |
| §24–25 Salvataggi e rete | Migrazione senza perdite, scelte arretrate, protocollo 10 |
| §27–28 Testi | Italiano e inglese; consigli che compaiono una volta sola, quando servono |

---

## 2. Architettura genetica definitiva

```
data/genetics.json ── Catalog ── Genetics ──┬─ CreatureStats   effetti permanenti, una volta sola, con tetto
     48 caratteri                           ├─ Biology         condizioni del momento: luce, riparo, compagni, viaggio…
     limiti e parametri                     ├─ AiBrain         che cosa cerca chi ha quel carattere
                                            ├─ GeneView        carte, pagina Genoma, totali
                                            └─ GeneLooks       mutazioni sul corpo
backend/src/rules.js  stesse regole di scelta, controllate da tests/unit/parity.mjs
```

- **Un carattere è solo dati**: razza, passaggio, effetti (`fx`: che cosa, quanto, quando), segno nell'HUD, aspetto, ciò che cerca. Nessuno ha codice sparso in giro.
- **Ordine dei calcoli:** parti del corpo → razza → potenziamenti → caratteri permanenti → adattamento fisiologico → condizioni del momento → abilità. Si riparte sempre dalla base: entrare e uscire da una regione non accumula nulla.
- **Condizioni graduali:** luce, buio, vegetazione, fondale, mare aperto e torbidità accendono un effetto da 0 a 100%.
- **Dove stanno i dati di chi gioca:** `genetics` nel profilo, un gruppo di quattro posti per essere, separato dal corpo. Modificare o cambiare corpo non li tocca.

### Tetti
| Voce | Solo permanenti | Con le condizioni del momento |
|---|---|---|
| Attacco | −45% … +35% | −50% … +50% |
| Vita | −35% … +45% | −35% … +45% |
| Velocità | −38% … +25% | −45% … +35% |
| Accelerazione | −30% … +25% | −35% … +30% |
| Virata | −30% … +25% | −35% … +30% |
| Crescita | −40% … +40% | −45% … +50% |
| Consumo | −35% … +40% | −45% … +50% |
| Guarigione | −40% … +40% | −40% … +50% |
| Danno evitato | +0% … +30% | −10% … +40% |

Altri tetti: ingestione facilitata −20% in tutto e mai sotto un rapporto di 2; difesa dall'ingestione +40%; resa di un alimento tra ×0,6 e ×1,6; raggio di filtrazione ×2,4; danni restituiti dagli aculei al massimo il 20% del colpo; veleno, una ferita sola per volta, la più forte.

---

## 3. Limiti delle razze
| Moltiplicatore | Carnivoro | Onnivoro | Erbivoro |
|---|---|---|---|
| Crescita | ×0,5 | ×1 | ×2 |
| Attacco | ×2 | ×1 | ×0,85 |
| Vita | ×0,85 | ×1 | ×1,2 |
| Velocità | ×1,08 | ×1 | ×1 |
| Consumo | ×1 | ×1 | ×0,9 |
| Rapporto per inghiottire | ×0,95 | ×1 | ×1,35 |

---

## 4. I 48 caratteri, con i valori effettivi

"Crescita" è una misura, non una previsione: differenza di massa dopo 5 minuti rispetto allo stesso corpo senza caratteri, nel mondo in cui si sceglie, guidato dall'IA, media di due mari. **Con due partite l'incertezza è di decine di punti percentuali**: serve a trovare caratteri inutili o fuori scala, non a fare classifiche. I caratteri difensivi e quelli da caccia possono valere molto anche senza far crescere di più.

### Carnivoro

**Passaggio 1 — verso Acque basse**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Cannibale**<br>`carn_cannibal` | Resa della carne della tua razza +25%<br>Attacco contro la tua razza +10% | Resa delle altre prede −15%<br>Vita massima −5% | Caccia gli altri carnivori, chiunque li abbia creati. | +10% |
| **Necrofago**<br>`carn_scavenger` | Resa delle carcasse +40%<br>Fiuto per le carcasse +30% | Attacco −12%<br>Resa delle prede vive −10% | Segui le battaglie degli altri e arriva quando sono finite. | +12% |
| **Fagocitante**<br>`carn_engulfing` | Taglia delle prede da inghiottire +10%<br>Portata della bocca +10% | Velocità −12%<br>Agilità nelle virate −8% | Avvicinati piano e chiudi la bocca una volta sola. | +12% |
| **Tossigeno**<br>`carn_toxigenic` | Danno aggiunto dalla tossina +18% | Crescita dal cibo −15%<br>Consumo di energia +8% | Mordi, allontanati e lascia lavorare il veleno. | +3% |

**Passaggio 2 — verso Costa**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Agguato**<br>`carn_ambusher` | Primo colpo da un nascondiglio +25% | Velocità −10% | Aspetta nascosto due secondi: il primo colpo vale di più. | −5% |
| **Inseguitore**<br>`carn_pursuer` | Velocità +18%<br>Accelerazione +10% | Vita massima −15%<br>Energia per lo scatto +10% | Scegli una preda e non darle tregua. | +12% |
| **Parassita opportunista**<br>`carn_parasite` | Si attacca ai corpi più grandi: per 3 secondi, ogni 12 | Attacco −20%<br>Vita massima −10% | Cerca giganti distratti, attaccati e stacca in tempo. | +4% |
| **Perforatore**<br>`carn_piercer` | Difese nemiche ignorate +20% | Rapidità dei colpi −12%<br>Energia per colpire +8% | Attacca chi si crede al sicuro nella sua corazza. | +4% |

**Passaggio 3 — verso Barriera**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Cacciatore di branco**<br>`carn_pack_hunter` | Attacco +20% · cacciando in gruppo | Attacco −10% · da solo | Gioca in gruppo o vicino a chi ha il tuo stesso istinto. | +6% |
| **Costrittore**<br>`carn_constrictor` | Rallenta la preda per 2 secondi +20% | Velocità −12%<br>Rapidità dei colpi −10% | Basta raggiungerla una volta: poi non scappa più. | +4% |
| **Mimetico**<br>`carn_camouflaged` | Difficile da notare tra le piante +35%<br>Primo colpo dalla vegetazione +10% | Vita massima −10% | Resta nel verde e lascia che la preda si avvicini. | +4% |
| **Necrofago avanzato**<br>`carn_advanced_scavenger` | Fiuto per le carcasse +30%<br>Resa delle carcasse +25% | Attacco −12% | Vai di carcassa in carcassa seguendo la traccia sullo schermo. | +8% |

**Passaggio 4 — verso Oceano**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Predatore apicale**<br>`carn_apex` | Attacco +30%<br>Resa delle prede vive +10% | Crescita dal cibo −20%<br>Consumo di energia +15% | Caccia sempre: chi si ferma ha fame. | +0% |
| **Predatore abissale**<br>`carn_abyssal` | Vista al buio +60%<br>Consumo di energia −25% · al buio<br>Attacco +15% · al buio | Velocità −15% · in piena luce<br>Campo visivo −10% · in piena luce | Caccia nelle acque scure e passa in fretta da quelle luminose. | +5% |
| **Predatore pelagico**<br>`carn_pelagic` | Velocità +22% · in mare aperto<br>Stabilità nelle correnti +25% | Vita massima −18%<br>Agilità nelle virate −12% · tra scogli e piante fitte | Porta la caccia dove non ci sono ostacoli. | +7% |
| **Macrofago**<br>`carn_macrophage` | Taglia delle prede da inghiottire +15%<br>Resa delle prede grandi +10% | Velocità −20% | Sei lento: scegli bene la preda e taglia la strada. | +7% |

### Onnivoro

**Passaggio 1 — verso Acque basse**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Mixotrofo**<br>`omni_mixotroph` | Energia dalla luce: fino a 2 al secondo<br>Dopo i pasti la luce aggiunge massa | Resa di ogni cibo comune −12%<br>Velocità −5% | Alterna pasti e soste nelle acque luminose. | −15% |
| **Generalista**<br>`omni_generalist` | Resa di ogni cibo comune +15%<br>Penalità dell'ambiente −35% | Attacco −10% | Mangia ciò che trovi, ovunque ti trovi. | −2% |
| **Detritivoro**<br>`omni_detritivore` | Resa dei detriti +40%<br>Resistenza ad ambiente e veleni +15% · nelle acque torbide | Velocità −10%<br>Resa delle piante −10% | Vivi dove gli altri non vogliono stare. | −12% |
| **Osmotrofo**<br>`omni_osmotroph` | Energia dai nutrienti disciolti: fino a 2.2 al secondo<br>Dopo i pasti i nutrienti aggiungono massa | Vita massima −15%<br>Attacco −10% | Cerca estuari e carcasse decomposte, e spostati quando l'acqua si impoverisce. | +0% |

**Passaggio 2 — verso Costa**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Filtratore**<br>`omni_filter_feeder` | Portata del filtro +35% | Attacco −15%<br>Velocità −8% | Nuota nelle nuvole di plancton senza inseguire niente. | +4% |
| **Opportunista**<br>`omni_opportunist` | Resa con dieta varia +20% | Resa mangiando sempre lo stesso −10% | Alterna piante, carne e detriti. | −3% |
| **Simbionte**<br>`omni_symbiont` | Guarigione +15% · con compagni vicini<br>Cura i compagni di gruppo: 0.5% di vita al secondo | Attacco −12%<br>Vita massima −8% | Resta vicino agli amici e tienili in vita. | +1% |
| **Necrofago opportunista**<br>`omni_scavenger` | Resa delle carcasse +30%<br>Resa dei detriti +30% | Attacco −10%<br>Resa delle prede vive −5% | Raccogli ciò che le battaglie si lasciano dietro. | +2% |

**Passaggio 3 — verso Barriera**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Bentonico**<br>`omni_benthic` | Resa del cibo dei fondali +25%<br>Resistenza ad ambiente e veleni +10% · vicino al fondale | Velocità −12% · in mare aperto | Esplora i fondali ed evita il mare aperto. | +20% |
| **Durofago**<br>`omni_durophage` | Resa del cibo con guscio +25%<br>Difese nemiche ignorate +15% | Rapidità dei colpi −12% | Rompi granchi e prede corazzate con colpi lenti ma pesanti. | +10% |
| **Territoriale**<br>`omni_territorial` | Attacco +20% · nel tuo territorio<br>Guarigione +10% · nel tuo territorio | Crescita dal cibo −12% · fuori dal tuo territorio | Scegli un luogo ricco, restaci quindici secondi e proteggilo. | +2% |
| **Migratore**<br>`omni_migratory` | Velocità +15% · durante un lungo viaggio<br>Energia per nuotare −20% · durante un lungo viaggio | Vita massima −10% | Attraversa il mare in linea retta, da un luogo all'altro. | −8% |

**Passaggio 4 — verso Oceano**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Cosmopolita**<br>`omni_cosmopolitan` | Penalità dell'ambiente −30%<br>Consumo di energia −15% · in ambienti difficili | Attacco −10% | Vai dove gli altri consumano troppo per restare. | −6% |
| **Macrofiltratore**<br>`omni_macrofilter` | Resa delle particelle +35%<br>Portata del filtro +25%<br>Particelle filtrate al secondo +40% | Velocità −18%<br>Attacco −12% | Nuota lento e costante nelle acque più ricche di particelle. | −5% |
| **Gigante opportunista**<br>`omni_opportunistic_giant` | Crescita dal cibo +25%<br>Resa con dieta varia +10% | Attacco −20%<br>Consumo di energia +10% | Mangia di tutto e lascia la guerra agli altri. | +12% |
| **Gigante corazzato**<br>`omni_armor_giant` | Protezione dai danni +20%<br>Vita massima +15% | Velocità −20%<br>Agilità nelle virate −10% | Avanza e resisti: il tempo è dalla tua parte. | −4% |

### Erbivoro

**Passaggio 1 — verso Acque basse**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Alghivoro**<br>`herb_algivore` | Resa delle alghe +30%<br>Fiuto per le piante +15% | Velocità −10%<br>Resa delle altre piante −10% | Passa da un'alga all'altra e lascia il resto. | −8% |
| **Fotosimbionte**<br>`herb_photosymbiont` | Energia dalla luce: fino a 2.4 al secondo<br>Dopo i pasti la luce aggiunge massa<br>Consumo di energia −10% · alla luce | Crescita dal cibo −15% · al buio<br>Velocità −8% | Mangia, poi riposa nelle acque più luminose. | −17% |
| **Coloniale**<br>`herb_colonial` | Vita massima +25%<br>Guarigione +10% | Velocità −15%<br>Agilità nelle virate −8% | Resisti ai morsi e guarisci con calma. | +1% |
| **Mucillaginoso**<br>`herb_mucilage` | Protezione dai danni +15%<br>Resistenza ai veleni +30% | Crescita dal cibo −12%<br>Velocità −8% | Pascola tranquillo dove gli altri rischiano. | −19% |

**Passaggio 2 — verso Costa**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Pascolatore**<br>`herb_grazer` | Resa di piante basse e praterie +25%<br>Raggio di raccolta +15% · tra le piante | Velocità −10% · dove non ci sono piante | Resta nelle praterie e nelle foreste sommerse. | +5% |
| **Fitoplanctivoro**<br>`herb_phytoplanktivore` | Resa del fitoplancton +30%<br>Portata del filtro +20% | Attacco −15%<br>Resa delle grandi alghe −10% | Cerca acque luminose e verdi, anche al largo. | −13% |
| **Corazzato**<br>`herb_armored` | Vita massima +25%<br>Protezione dai danni +8% | Velocità −18%<br>Accelerazione −8% | Non scappare: lasciali provare. | −7% |
| **Tossina difensiva**<br>`herb_defensive_toxin` | Danno restituito come veleno +20% | Crescita dal cibo −15%<br>Consumo di energia +8% | Colori vivaci e nessuna fretta: sei un pessimo pasto. | −2% |

**Passaggio 3 — verso Barriera**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Macroalghivoro**<br>`herb_macroalgivore` | Resa delle grandi alghe +30%<br>Fiuto per le piante +20% | Velocità −12%<br>Resa delle alghe microscopiche −10% | Segui la traccia verso le foreste di alghe. | −5% |
| **Gregario**<br>`herb_gregarious` | Protezione dai danni +18% · in branco<br>Guarigione +10% · in branco | Protezione dai danni −10% · da solo | Tieniti vicino al gruppo o ai tuoi simili. | −9% |
| **Evasivo**<br>`herb_evasive` | Velocità +20%<br>Accelerazione +15%<br>Agilità nelle virate +15% | Vita massima −15% | Mangia ai margini e sparisci al primo pericolo. | +2% |
| **Spinoso**<br>`herb_spined` | Danno da contatto restituito +15%<br>Difficoltà a essere inghiottito +15% | Velocità −12%<br>Crescita dal cibo −8% | Rendi ogni morso un cattivo affare. | −4% |

**Passaggio 4 — verso Oceano**

| Carattere | Pregi | Difetti | Come si gioca | Crescita |
|---|---|---|---|---|
| **Megaerbivoro**<br>`herb_mega` | Crescita dal cibo +30%<br>Resa delle piante +10% | Velocità −22%<br>Consumo di energia +15% | Cresci senza fretta: la tua difesa è la taglia. | +10% |
| **Filtratore di fitoplancton**<br>`herb_phytoplankton_filter` | Resa del fitoplancton +35%<br>Portata del filtro +25%<br>Particelle filtrate al secondo +40% | Attacco −18%<br>Agilità nelle virate −10% | Nuota al largo, dove non cresce altro. | +12% |
| **Gigante corazzato**<br>`herb_armored_giant` | Vita massima +35%<br>Difficoltà a essere inghiottito +20% | Velocità −22%<br>Agilità nelle virate −12% | Occupa lo spazio e lascia che si stanchino. | −5% |
| **Migratore oceanico**<br>`herb_ocean_migrant` | Velocità +18% · durante un lungo viaggio<br>Energia per nuotare −20% · durante un lungo viaggio<br>Resa delle piante +15% · in acque appena raggiunte | Vita massima −18% | Non fermarti: ogni acqua nuova nutre di più. | +7% |

### Sinergie
Due caratteri che lavorano insieme non danno un bonus in più: si segnala al giocatore che i loro effetti si sommano bene, dentro i tetti.

| Insieme | Che cosa succede |
|---|---|
| Necrofago + Necrofago avanzato | Naso e stomaco lavorano insieme: trovi le carcasse prima degli altri e le sfrutti fino in fondo. |
| Fagocitante + Macrofago | La bocca si apre al massimo: puoi inghiottire prede che a nessun altro starebbero in bocca. |
| Tossigeno + Costrittore | Rallentata e avvelenata, la preda perde vita proprio mentre non riesce a scappare. |
| Agguato + Mimetico | Ti notano tardi e il tuo primo colpo pesa di più. |
| Inseguitore + Predatore pelagico | In mare aperto nessuno riesce a seminarti. |
| Agguato + Predatore abissale | Nel buio aspetti senza consumare e colpisci con più forza. |
| Inseguitore + Cacciatore di branco | Raggiungi la preda per primo e il branco la finisce. |
| Cannibale + Predatore apicale | Gli altri carnivori diventano le tue prede migliori. |
| Fotosintetico (adattamento) + Fotosimbionte<br>Fotosintetico (adattamento) + Mixotrofo | La pelle e le alghe che ospiti raccolgono luce insieme. Contano entrambe, ma la seconda solo in parte. |
| Detritivoro + Necrofago opportunista | Ogni fase di una carcassa ti nutre, dalla carne fresca al detrito. |
| Filtratore + Macrofiltratore<br>Fitoplanctivoro + Filtratore di fitoplancton<br>Filtratore (adattamento) + Filtratore<br>Filtratore (adattamento) + Fitoplanctivoro | Due filtri uno dentro l'altro: nelle nuvole di plancton non ti sfugge quasi niente. |
| Necrofago opportunista + Bentonico | Sul fondale trovi carcasse, detriti e prede con il guscio. |
| Opportunista + Gigante opportunista | Più vari la dieta, più diventi grande. |
| Simbionte + Territoriale | Difendi il tuo luogo e tieni in vita chi lo difende con te. |
| Migratore + Cosmopolita<br>Evasivo + Migratore oceanico | Leggero e instancabile: puoi vivere sempre in viaggio. |
| Corazzato + Gigante corazzato<br>Bentonico + Gigante corazzato | Corazza su corazza: per abbatterti serve molto tempo. |
| Coloniale + Gregario | Resisti da solo e in branco diventi un muro. |
| Tossina difensiva + Spinoso | Pungi, avveleni e ti metti di traverso: mangiarti non conviene mai. |
| Pascolatore + Megaerbivoro | Raccogli in fretta e tutto diventa taglia. |
| Alghivoro + Macroalghivoro | Le alghe grandi e piccole sono tutte tue, e le senti da lontano. |

---

## 5. Meccaniche ambientali

`WorldDef.eco_at(punto)` dà luce, vegetazione, riparo, fondale, mare aperto, profondità, nutrienti, temperatura, torbidità e corrente, da 0 a 1. Dipende solo dal seme della mappa e dalla posizione, quindi è uguale su ogni dispositivo.

| Regione | Mondi | Luce | Vegetazione | Fondale | Mare aperto | Profondità | Nutrienti | Temperatura | Torbidità |
|---|---|---|---|---|---|---|---|---|---|
| Acque luminose | Goccia | 1 | 0,35 | 0,1 | 0,6 | 0,05 | 0,25 | 0,55 | 0 |
| Foresta di alghe | Goccia | 0,75 | 0,9 | 0,3 | 0,1 | 0,2 | 0,35 | 0,5 | 0,1 |
| Distesa di sedimenti | Goccia | 0,5 | 0,25 | 0,95 | 0,05 | 0,45 | 0,8 | 0,45 | 0,9 |
| Bocche idrotermali | Goccia | 0,4 | 0,2 | 0,7 | 0,1 | 0,7 | 0,6 | 0,95 | 0,3 |
| Abisso | Goccia | 0,08 | 0,15 | 0,5 | 0,3 | 1 | 0,45 | 0,2 | 0,2 |
| Barriera corallina | Goccia | 0,85 | 0,5 | 0,7 | 0,2 | 0,2 | 0,3 | 0,6 | 0 |
| Prateria di posidonia | Acque basse, Costa | 1 | 0,85 | 0,75 | 0,05 | 0,1 | 0,3 | 0,55 | 0,1 |
| Bosco di laminarie | Costa, Barriera | 0,78 | 0,95 | 0,5 | 0,1 | 0,25 | 0,35 | 0,45 | 0,05 |
| Laguna di sabbia | Acque basse | 1 | 0,3 | 0,95 | 0,05 | 0,05 | 0,35 | 0,7 | 0,25 |
| Radici di mangrovia | Acque basse | 0,62 | 0,8 | 0,7 | 0 | 0,1 | 0,7 | 0,7 | 0,7 |
| Bosco di gorgonie | Barriera | 0,88 | 0,6 | 0,7 | 0,15 | 0,35 | 0,3 | 0,55 | 0 |
| Mare aperto | Oceano | 0,95 | 0,05 | 0 | 1 | 0,3 | 0,15 | 0,5 | 0 |
| Scarpata profonda | Barriera, Oceano | 0,26 | 0,1 | 0,3 | 0,6 | 0,9 | 0,4 | 0,2 | 0,15 |
| Estuario | Acque basse, Costa | 0,8 | 0,5 | 0,8 | 0,1 | 0,15 | 0,9 | 0,6 | 0,8 |
| Scogliera | Costa | 0,95 | 0,4 | 0,75 | 0,15 | 0,25 | 0,3 | 0,5 | 0 |
| Giardino di coralli | Barriera | 1 | 0,6 | 0,8 | 0,1 | 0,15 | 0,25 | 0,65 | 0 |
| Mare dei sargassi | Barriera, Oceano | 0,9 | 0,8 | 0 | 0,75 | 0,15 | 0,3 | 0,6 | 0 |
| Monte sommerso | Oceano | 0,55 | 0,2 | 0,7 | 0,55 | 0,7 | 0,5 | 0,3 | 0,1 |
| Acque gelide | Oceano | 0,75 | 0,15 | 0,35 | 0,6 | 0,4 | 0,6 | 0,05 | 0 |

- **Confini.** I valori delle regioni vicine si mescolano in proporzione alla distanza. Durante le prove ho trovato e corretto un difetto: vicino a tre regioni il valore poteva dipendere da chi lo chiedeva per primo.
- **Fotosintesi.** Una sola formula per adattamento e caratteri: luce × taglia × andatura × combattimento. Rende di più da fermi (×1,25), molto meno scattando (×0,45) o combattendo (×0,4).
- **Massa senza mangiare.** Esce da una riserva che si riempie solo mangiando: al massimo il 40% di ciò che si è guadagnato con il cibo e mai oltre il 12% della propria massa. Non dà DNA né esperienza.
- **Nutrienti disciolti.** Stanno negli appezzamenti già usati dal cibo, solo dove c'è qualcuno. Si consumano, si dividono tra chi beve e tornano in 150 secondi.
- **Temperatura.** Passare in acque molto più calde o fredde fa consumare di più per circa mezzo minuto, finché ci si abitua.
- **Sorgenti calde** anche in Estuario, Scogliera, Scarpata profonda e Monte sommerso: il termotrofo resta utile dopo la Goccia.
- **Territorio.** Ci si stabilisce restando 15 secondi vicino a un luogo naturale; si può spostare dopo 150 secondi.
- **Migrazione.** Conta la strada fatta davvero in linea retta: girare in tondo non vale.

### Carcasse
| Fase | Durata | Che cos'è | Resa |
|---|---|---|---|
| Fresca | 35 s | carne | piena |
| Guasta | 45 s | resti (`carrion`), ancora carne | ×0,65 |
| Detrito | 60 s | detrito, per chi lo digerisce | ×0,65 di nuovo |
| Sciolta | — | nutrienti nell'acqua | 35% di ciò che resta |

Ogni carcassa ha origine, quantità, età e un totale che può cedere: i moltiplicatori di chi mangia non possono superarlo. Al massimo 220 per mondo. La balena affondata usa lo stesso sistema.

---

## 6. Alimenti e attributi

Quattro nuovi: **resti** (`carrion`), **fitoplancton** (`phyto`), **tappeto d'alghe** (`turf`), **neve marina** (`snow`). In tutto 36, più sei bolle.

**Corretto:** il polipo di corallo era una pianta, adesso è carne. Per non togliere cibo agli erbivori, nelle regioni di corallo cresce il tappeto d'alghe. Fitoplancton e zooplancton sono distinti. Identificativi, missioni e salvataggi non cambiano.

| Alimento | Tipo | Etichette | Massa | Energia |
|---|---|---|---|---|
| Alga | pianta | alga, microscopico | 0,55 | 5 |
| Plancton | pianta | fitoplancton, microscopico, particella sospesa | 0,38 | 4 |
| Spora | pianta | alga, microscopico, particella sospesa | 0,9 | 8 |
| Detriti | detrito | detrito, fondale | 0,6 | 5 |
| Resti organici | carne | carcassa, tessuto | 1,6 | 11 |
| Minerale | minerale | minerale | 0,5 | 16 |
| Nettare | per tutti | raro | 3,2 | 26 |
| Elica di DNA | per tutti | raro | 1 | 12 |
| Posidonia | pianta | prateria, fondale | 0,6 | 6 |
| Foglia di laminaria | pianta | alga, macroalga, prateria | 1 | 8 |
| Uva di mare | pianta | alga, macroalga, fondale | 1,5 | 10 |
| Carne | carne | carcassa, tessuto | 1,6 | 11 |
| Gamberetto | carne | crostaceo | 0,9 | 8 |
| Uova di pesce | per tutti | raro | 3 | 24 |
| Colonia di batteri | detrito | detrito, particella sospesa | 0,42 | 4 |
| Diatomea | pianta | alga, microscopico | 0,75 | 7 |
| Rotifero | carne | zooplancton, particella sospesa | 0,85 | 8 |
| Larva di crostaceo | carne | zooplancton, particella sospesa, crostaceo | 0,7 | 7 |
| Verme marino | carne | tessuto, fondale | 1,1 | 8 |
| Chiocciola di mare | carne | mollusco, guscio, fondale | 1,35 | 10 |
| Cozza | carne | mollusco, guscio, fondale | 1,5 | 10 |
| Granchio | carne | crostaceo, guscio, fondale | 2 | 13 |
| Stella marina | carne | tessuto, fondale | 1,7 | 11 |
| Polipo di corallo | carne | tessuto, fondale | 1,1 | 9 |
| Riccio di mare | carne | guscio, fondale | 1,5 | 10 |
| Sargasso | pianta | alga, macroalga, prateria | 1,3 | 9 |
| Medusina | carne | zooplancton, tessuto | 1,2 | 8 |
| Krill | carne | zooplancton, particella sospesa, crostaceo | 0,95 | 8 |
| Acciuga | carne | tessuto | 2,1 | 13 |
| Calamaro | carne | mollusco, tessuto | 2,4 | 14 |
| Perla | per tutti | raro | 3,4 | 26 |
| Boccone d'oro | per tutti | raro | 5 | 14 |
| Carne decomposta **(nuovo)** | carne | carcassa, tessuto | 1,2 | 7 |
| Fitoplancton **(nuovo)** | pianta | fitoplancton, microscopico, particella sospesa | 0,7 | 7 |
| Alghe basse **(nuovo)** | pianta | alga, prateria, fondale | 1 | 8 |
| Neve marina **(nuovo)** | detrito | detrito, particella sospesa | 0,8 | 6 |

---

## 7. Combattimento e ingestione
- **Agguato:** due secondi quasi fermi tra le piante o contro uno scoglio, poi il primo colpo vale di più. Ricarica in 8 secondi.
- **Veleno:** quattro secondi, una ferita sola per volta. **Tossina difensiva:** chi morde si avvelena, al massimo il 6% della sua vita; chi inghiotte il 12%.
- **Aculei:** si aggiungono a quelli delle parti montate, con un tetto comune.
- **Perforazione:** ignora una parte delle difese ordinarie, mai scudi e invulnerabilità.
- **Costrizione:** rallenta del 20% per 2 secondi, ogni 5.
- **Parassita:** serve un ospite almeno 2,2 volte più grande. Per 3 secondi, ogni 12, gli prende vita, energia e massa. La massa passa dall'uno all'altro, non si crea, e l'ospite non scende sotto il 15% della vita.
- **Ingestione:** rapporto del mondo × razza × caratteri di chi mangia × difese di chi è mangiato, mai sotto 2. L'erbivoro ci riesce solo con un colpo potente e ne ricava un quarto.
- **Tra giocatori:** si riceve solo la massa che la vittima perde davvero, con qualunque bonus, e quella massa non va anche nella carcassa.
- **Mole:** crescendo in un mondo lo scatto rende meno e costa di più, virata e ripartenza rallentano.

---

## 8. Concorrenti del computer
Ne hanno uno nelle Acque basse, due nella Costa, tre nella Barriera, quattro nell'Oceano, scelti dal loro seme tra quelli che convengono dove vivono: chi ricompare è sempre lo stesso. Gli animali comuni hanno un profilo semplificato.

Che cosa fanno: chi vive di luce o nutrienti cerca il posto giusto e ci resta; il necrofago va alle carcasse; chi tende agguati si apposta tra le piante e aspetta; il parassita sceglie ospiti grandi; il gregario raggiunge i compagni; il migratore viaggia; il territoriale torna a casa; algivori, pascolatori e filtratori vanno dove c'è il loro cibo. Nessuna scansione dell'intera popolazione: usano la griglia dei vicini già presente.

---

## 9. Multiplayer
- Protocollo 10: i caratteri viaggiano una volta sola con l'aspetto; lo stato del momento è un campo di segni.
- Il server controlla razza, passaggio, mondo raggiunto e posto libero. Le scelte del client sono solo richieste.
- Chi entra con scelte arretrate le completa prima di nuotare.
- **Nessuno diventa invisibile alle persone.** La mimetizzazione inganna solo i concorrenti del computer; sullo schermo la creatura è più tenue. Chi è pronto all'agguato non viene segnalato.
- I caratteri passano con il cambio di chi ospita e tra un mondo e l'altro.

---

## 10. Migrazione dei salvataggi
- Un profilo della 0.7 si apre senza perdere niente. Per ogni mondo già superato compare una scelta; se si interrompe, si riprende.
- Adattamenti già comprati, DNA, corpi e potenziamenti restano.
- Un carattere scelto non cambia più. Morire, uscire, modificare il corpo non lo toccano.
- Se due dispositivi hanno scelto cose diverse, il gioco chiede quale profilo tenere: non le mescola.
- Dati rovinati o impossibili si scartano uno per uno, il resto si conserva.
- Backend: `backend/sql/003_genetics.sql` e la versione Postgres. Supabase: `mv_acc_save` rimette i caratteri già salvati se un salvataggio prova a cambiarli. **Provato solo sulla copia locale.**

---

## 11. Risultati dei test
Solo prove eseguite davvero, su Windows, con la 0.8.

| Prova | Esito |
|---|---|
| Prove unitarie precedenti (`unit1`–`unit4`) | passate, ripetute dopo le modifiche a velocità e mole |
| Prove della genetica (`genes1`–`genes3`): 48 caratteri, 768 combinazioni nei limiti, luce, nutrienti, filtrazione, carcasse, parassita, agguato, tossine, aculei, gruppo, viaggio, territorio, massa tra giocatori, salvataggi, bot, rete | passate, 3 gruppi su 3, ripetute alla fine; comprendono la prova nuova sulla mole (`bulk`) |
| Parità tra gioco e backend, traduzioni, backend (22 prove), sicurezza, punto di appoggio, rete di base | passate |
| Primo avvio, profilo vecchio, partita, tocco, negozio, uscita, chiusura | 8 gruppi su 8 |
| Dalla goccia all'oceano con le quattro scelte (`sea`) | passata, anche dopo le modifiche alla mole |
| Profilo della 0.7 che recupera le scelte (`genes`) | passata, anche dopo le modifiche alla mole |
| Account e partite in rete | `account`, `open`, `friends`, `hard_open`, `hard_friends`, `online` passati al primo giro. `mates`, `friends_sea`, `asks` falliti mentre giravano altre misure (creazione dell'account troppo lenta, attesa tra due mondi), **passati ripetuti da soli**. La causa più probabile è il carico: non l'ho dimostrato |
| Stesso mondo su Windows e nel browser (`tests/worlds.py`) | 25 confronti su 25 |
| Pacchetto Windows: installazione in una cartella a parte, avvio, disinstallazione | passata, nessun errore e nessun file rimasto |
| Partita aperta con tre giochi e il motore finale (`friends_flow.py --open --release`) | passata |
| Pacchetti Mac, Linux e Android: contenuto, versione, architetture, firma | controllati come file, mai avviati |

**Fotogrammi al secondo**, GTX 1080, qualità alta, 0.7 → 0.8: barriera 207 → 185, oceano 214 → 202. Una misura per versione.

**Picchi della simulazione**, un minuto di gioco, quattro misure insieme (limite 50 ms), 0.7 → 0.8: goccia in media 4,4 → 3,8 ms, picco 13,9 → 19,4 ms; oceano in media 5,5 → 6,8 ms, picco 30,1 → 29,4 ms.

**Quanta vita e quanto cibo si vedono** (`tests/spread.tscn`, solo 0.8, valori mediani):

| Mondo | Creature sullo schermo | Schermo senza creature | Cibo sullo schermo | Nuoto fino alla sfida più vicina |
|---|---|---|---|---|
| Goccia | 2 | 22% | 9 | 8 s |
| Acque basse | 3 | 14% | 6 | 159 s |
| Costa | 1 | 37% | 8 | 61 s |
| Barriera | 6 | 11% | 5 | 192 s |
| Oceano | 2 | 37% | 11 | 76 s |

**Non eseguiti sulla 0.8:** telefoni veri, Mac e Linux veri, Supabase vero.

---

## 12. Risultati di bilanciamento

### Crescita in 10 minuti, 0.7 → 0.8
Giocatore automatico, un solo mare (seme 11). Dal secondo mondo nella 0.8 ha i caratteri della prima colonna di ogni passaggio.

| Mondo | Razza | 0.7 | 0.8 | Morti | ms per passo |
|---|---|---|---|---|---|
| Goccia | Erbivoro | 507 | 535 | 0 → 0 | 4,0 → 5,2 |
| Goccia | Onnivoro | 175 | 506 | 1 → 0 | 2,6 → 5,6 |
| Goccia | Carnivoro | 187 | 154 | 2 → 1 | 2,3 → 3,4 |
| Acque basse | Erbivoro | 1.158 | 1.346 | 1 → 0 | 2,8 → 3,2 |
| Acque basse | Onnivoro | 913 | 906 | 0 → 0 | 2,3 → 2,8 |
| Acque basse | Carnivoro | 704 | 725 | 2 → 0 | 1,8 → 2,8 |
| Costa | Erbivoro | 4.737 | 6.009 | 2 → 0 | 2,2 → 2,9 |
| Costa | Onnivoro | 3.642 | 4.298 | 2 → 0 | 2,3 → 3,5 |
| Costa | Carnivoro | 3.610 | 3.005 | 0 → 2 | 2,0 → 1,9 |
| Barriera | Erbivoro | 18.132 | 17.948 | 0 → 0 | 2,5 → 3,5 |
| Barriera | Onnivoro | 20.823 | 18.453 | 0 → 0 | 2,8 → 3,2 |
| Barriera | Carnivoro | 11.471 | 13.544 | 3 → 1 | 2,8 → 3,8 |
| Oceano | Erbivoro | 83.581 | 64.000 | 0 → 0 | 3,6 → 4,5 |
| Oceano | Onnivoro | 46.231 | 51.801 | 0 → 1 | 2,9 → 3,5 |
| Oceano | Carnivoro | 59.089 | 41.343 | 0 → 1 | 3,0 → 3,9 |

### Durata degli scontri, 0.7 → 0.8 (secondi)
| Mondo | Razza | Vita | Attacco | Preda metà | Pari taglia | Sei volte più grande |
|---|---|---|---|---|---|---|
| Goccia | Erbivoro | 16 → 19 | 3,7 → 3,1 | 1,4 | 3,5 | 6,1 |
| Goccia | Onnivoro | 16 | 3,7 | 1,4 | 3,5 → 2,8 | 6,1 → 6,2 |
| Goccia | Carnivoro | 16 → 14 | 7,3 | 0,8 → 0,5 | 1,3 → 0,8 | 2,8 |
| Acque basse | Erbivoro | 93 → 112 | 25 → 21 | 1,5 → 0,6 | 2,6 → 2,9 | 8,6 → 8,1 |
| Acque basse | Onnivoro | 93 | 25 | 1,5 → 0,6 | 2,6 → 2,0 | 8,6 → 7,0 |
| Acque basse | Carnivoro | 93 → 79 | 50 | 0,6 | 2,0 | 4,2 |
| Costa | Erbivoro | 265 → 318 | 67 → 57 | 3,0 | 5,3 | 11,8 |
| Costa | Onnivoro | 265 | 67 | 3,0 | 5,3 → 4,5 | 11,8 → 11,0 |
| Costa | Carnivoro | 265 → 225 | 134 | 1,4 | 2,3 | 6,0 → 5,4 |
| Barriera | Erbivoro | 617 → 740 | 102 → 87 | 3,0 → 3,8 | 5,2 → 5,1 | 13,5 → 13,6 |
| Barriera | Onnivoro | 617 | 102 | 3,0 | 5,2 → 4,5 | 13,5 → 12,0 |
| Barriera | Carnivoro | 617 → 524 | 204 | 1,5 | 3,0 | 7,5 → 6,0 |
| Oceano | Erbivoro | 1018 → 1222 | 184 → 156 | 2,9 | 5,9 | 14,0 → 11,2 |
| Oceano | Onnivoro | 1018 | 184 | 2,9 → 2,3 | 5,9 → 5,1 | 14,0 → 9,8 |
| Oceano | Carnivoro | 1018 → 866 | 367 | 1,4 → 0,9 | 3,0 → 2,0 | 6,6 → 6,7 |

### Fuga da chi è più grande (0.8)
Un carnivoro insegue un erbivoro per 25 secondi, 12 volte. Prese in linea retta · prese quando chi scappa scarta di lato.

| Mondo | 1,5 volte | 3 volte | 8 volte | 20 volte |
|---|---|---|---|---|
| Goccia | 1/12 (8 s) · 5/12 (17 s) | 1/12 (17 s) · 2/12 (19 s) | 0/12 · 0/12 | 1/12 (25 s) · 3/12 (10 s) |
| Acque basse | 1/12 (23 s) · 10/12 (18 s) | 4/12 (20 s) · 4/12 (12 s) | 12/12 (8 s) · 12/12 (4 s) | 12/12 (6 s) · 12/12 (2 s) |
| Costa | 0/12 · 8/12 (17 s) | 2/12 (22 s) · 4/12 (9 s) | 12/12 (9 s) · 12/12 (3 s) | 12/12 (4 s) · 12/12 (3 s) |
| Barriera | 0/12 · 11/12 (18 s) | 2/12 (21 s) · 1/12 (25 s) | 12/12 (10 s) · 12/12 (4 s) | 10/12 (3 s) · 12/12 (2 s) |
| Oceano | 0/12 · 7/12 (16 s) | 1/12 (19 s) · 2/12 (10 s) | 12/12 (8 s) · 12/12 (4 s) | 12/12 (3 s) · 12/12 (2 s) |

Dalla Costa in poi chi è fino a tre volte più grande si semina quasi sempre in linea retta. **Chi è otto volte più grande prende ancora quasi sempre**, ma in linea retta gli servono da 8 a 10 secondi: nella 0.7 ne bastavano 2 o 3. La stessa prova sulla 0.7:

| Mondo | 1,5 volte | 3 volte | 8 volte | 20 volte |
|---|---|---|---|---|
| Goccia | 1/12 (24 s) · 1/12 (7 s) | 0/12 · 0/12 | 0/12 · 0/12 | 0/12 · 0/12 |
| Acque basse | 1/12 (24 s) · 5/12 (20 s) | 2/12 (22 s) · 12/12 (6 s) | 12/12 (3 s) · 12/12 (4 s) | 12/12 (2 s) · 12/12 (1 s) |
| Costa | 0/12 · 4/12 (20 s) | 1/12 (18 s) · 11/12 (6 s) | 12/12 (3 s) · 12/12 (2 s) | 12/12 (1 s) · 12/12 (1 s) |
| Barriera | 0/12 · 6/12 (23 s) | 2/12 (18 s) · 10/12 (4 s) | 12/12 (3 s) · 12/12 (2 s) | 12/12 (2 s) · 12/12 (1 s) |
| Oceano | 0/12 · 11/12 (22 s) | 2/12 (11 s) · 12/12 (4 s) | 12/12 (2 s) · 12/12 (1 s) | 12/12 (1 s) · 12/12 (1 s) |

Con i caratteri fatti per questo (Inseguitore contro Evasivo) cambia poco, tranne nella Costa, dove l'inseguitore prende più spesso e, se è otto volte più grande, in 3 secondi:

| Mondo | 1,5 volte | 3 volte | 8 volte | 20 volte |
|---|---|---|---|---|
| Goccia | 1/12 (8 s) · 5/12 (17 s) | 1/12 (17 s) · 2/12 (19 s) | 0/12 · 0/12 | 1/12 (25 s) · 3/12 (10 s) |
| Acque basse | 1/12 (23 s) · 10/12 (18 s) | 4/12 (20 s) · 4/12 (12 s) | 12/12 (8 s) · 12/12 (4 s) | 12/12 (6 s) · 12/12 (2 s) |
| Costa | 1/12 (9 s) · 11/12 (5 s) | 5/12 (17 s) · 9/12 (6 s) | 12/12 (3 s) · 12/12 (2 s) | 12/12 (3 s) · 12/12 (1 s) |
| Barriera | 0/12 · 12/12 (20 s) | 1/12 (16 s) · 0/12 | 12/12 (10 s) · 12/12 (4 s) | 11/12 (5 s) · 11/12 (2 s) |
| Oceano | 0/12 · 8/12 (19 s) | 1/12 (16 s) · 2/12 (14 s) | 12/12 (8 s) · 11/12 (3 s) | 12/12 (3 s) · 12/12 (2 s) |

### Genomi completi nell'Oceano
| Razza | Mondo | Genoma | Massa finale | Rispetto a nessuno | Morti | Prede | Bocconi |
|---|---|---|---|---|---|---|---|
| Carnivoro | Oceano | (nessuno) | 41.800 | +0% | 0 | 17 | 86,5 |
| Carnivoro | Oceano | divoratore | 40.299 | −4% | 0 | 10,5 | 66 |
| Carnivoro | Oceano | ombra | 37.385 | −11% | 1,5 | 9,5 | 66,5 |
| Carnivoro | Oceano | spazzino | 42.404 | +1% | 0,5 | 14,5 | 96,5 |
| Onnivoro | Oceano | (nessuno) | 44.585 | +0% | 0,5 | 4,5 | 100 |
| Onnivoro | Oceano | luce | 43.343 | −3% | 0 | 5,5 | 69,5 |
| Onnivoro | Oceano | fondale | 39.043 | −12% | 0,5 | 1,5 | 55 |
| Erbivoro | Oceano | (nessuno) | 48.945 | +0% | 0 | 0,5 | 207,5 |
| Erbivoro | Oceano | fortezza | 42.910 | −12% | 0 | 0 | 137,5 |
| Erbivoro | Oceano | luce | 66.962 | +37% | 0 | 0 | 353 |

L'erbivoro "luce" (Fotosimbionte, Evasivo, Filtratore di fitoplancton, Migratore oceanico) cresce il 37% in più di chi non ha caratteri: è la combinazione più forte misurata e la prima da tenere d'occhio. Gli altri genomi stanno tra −12% e +1%. Nel mondo in cui si sceglie, nessun carattere da solo si allontana più del 20%.

### Chi resta fermo e chi gioca, 5 minuti
"Attivo" è lo stesso essere guidato da un giocatore automatico semplice; gli altri non si muovono mai. **Restare fermi non fa crescere quasi niente**, nemmeno con luce o nutrienti. In cinque minuti il guadagno più alto è stato di circa l'8%, di un erbivoro senza caratteri a cui è arrivato un po' di cibo davanti; nella maggior parte dei casi si muore.

| Razza | Mondo | Genoma | Massa finale | Rispetto a nessuno | Morti | Prede | Bocconi |
|---|---|---|---|---|---|---|---|
| Onnivoro | Acque basse | (nessuno) | 299 | +0% | 3 | 0 | 0 |
| Onnivoro | Costa | (nessuno) | 2.501 | +0% | 2 | 0 | 0 |
| Onnivoro | Oceano | (nessuno) | 35.136 | +0% | 1 | 0 | 6 |
| Onnivoro | Acque basse | (nessuno) attivo | 589 | +0% | 1 | 34 | 106 |
| Onnivoro | Costa | (nessuno) attivo | 3.646 | +0% | 1 | 11 | 166 |
| Onnivoro | Oceano | (nessuno) attivo | 46.070 | +0% | 0 | 25 | 82 |
| Onnivoro | Acque basse | luce | 299 | +0% | 3 | 0 | 0 |
| Onnivoro | Costa | luce | 2.501 | +0% | 2 | 0 | 0 |
| Onnivoro | Oceano | luce | 35.018 | +0% | 4 | 0 | 6 |
| Onnivoro | Acque basse | luce attivo | 584 | −1% | 0 | 20 | 58 |
| Onnivoro | Costa | luce attivo | 4.009 | +10% | 0 | 18 | 123 |
| Onnivoro | Oceano | luce attivo | 57.362 | +25% | 0 | 30 | 95 |
| Onnivoro | Acque basse | nutrienti | 299 | +0% | 5 | 0 | 0 |
| Onnivoro | Costa | nutrienti | 2.501 | +0% | 2 | 0 | 0 |
| Onnivoro | Oceano | nutrienti | 35.016 | +0% | 4 | 0 | 6 |
| Onnivoro | Acque basse | nutrienti attivo | 874 | +48% | 0 | 20 | 124 |
| Onnivoro | Costa | nutrienti attivo | 3.363 | −8% | 1 | 8 | 117 |
| Onnivoro | Oceano | nutrienti attivo | 44.465 | −3% | 0 | 26 | 65 |
| Erbivoro | Acque basse | (nessuno) | 324 | +0% | 4 | 0 | 4 |
| Erbivoro | Costa | (nessuno) | 2.501 | +0% | 2 | 0 | 0 |
| Erbivoro | Oceano | (nessuno) | 35.496 | +0% | 0 | 0 | 4 |
| Erbivoro | Acque basse | (nessuno) attivo | 999 | +0% | 0 | 0 | 259 |
| Erbivoro | Costa | (nessuno) attivo | 4.411 | +0% | 0 | 0 | 264 |
| Erbivoro | Oceano | (nessuno) attivo | 56.307 | +0% | 0 | 0 | 353 |
| Erbivoro | Acque basse | luce | 316 | −3% | 4 | 0 | 2 |
| Erbivoro | Costa | luce | 2.501 | +0% | 2 | 0 | 0 |
| Erbivoro | Oceano | luce | 36.149 | +2% | 0 | 0 | 7 |
| Erbivoro | Acque basse | luce attivo | 1.069 | +7% | 0 | 0 | 216 |
| Erbivoro | Costa | luce attivo | 4.542 | +3% | 1 | 0 | 252 |
| Erbivoro | Oceano | luce attivo | 50.025 | −11% | 1 | 0 | 297 |

### I caratteri delle prime metamorfosi, nell'Oceano
Due mari per carattere, 5 minuti. Differenze di massa rispetto a chi non ha caratteri: sotto il 15% circa possono essere caso. **Necrofago opportunista (+30%)** è l'unico sopra il 20%: insieme al genoma "luce" dell'erbivoro è il primo da ricontrollare sulle partite vere.

| Razza | Carattere | Scelto in | Lì | Nell'Oceano | Morti nell'Oceano |
|---|---|---|---|---|---|
| Carnivoro | Cannibale | Acque basse | +10% | −5% | 0,5 |
| Carnivoro | Necrofago | Acque basse | +12% | +11% | 0 |
| Carnivoro | Fagocitante | Acque basse | +12% | +0% | 0 |
| Carnivoro | Tossigeno | Acque basse | +3% | +0% | 0,5 |
| Onnivoro | Mixotrofo | Acque basse | −15% | −2% | 0 |
| Onnivoro | Generalista | Acque basse | −2% | +16% | 0 |
| Onnivoro | Detritivoro | Acque basse | −12% | +2% | 0 |
| Onnivoro | Osmotrofo | Acque basse | +0% | +13% | 0,5 |
| Erbivoro | Alghivoro | Acque basse | −8% | +8% | 0 |
| Erbivoro | Fotosimbionte | Acque basse | −17% | +8% | 0 |
| Erbivoro | Coloniale | Acque basse | +1% | +2% | 0 |
| Erbivoro | Mucillaginoso | Acque basse | −19% | −2% | 0 |
| Carnivoro | Agguato | Costa | −5% | −2% | 0 |
| Carnivoro | Inseguitore | Costa | +12% | +3% | 0 |
| Carnivoro | Parassita opportunista | Costa | +4% | +5% | 0 |
| Carnivoro | Perforatore | Costa | +4% | +5% | 0,5 |
| Onnivoro | Filtratore | Costa | +4% | −5% | 0,5 |
| Onnivoro | Opportunista | Costa | −3% | +3% | 0 |
| Onnivoro | Simbionte | Costa | +1% | +6% | 0 |
| Onnivoro | Necrofago opportunista | Costa | +2% | +30% | 0 |
| Erbivoro | Pascolatore | Costa | +5% | +13% | 0 |
| Erbivoro | Fitoplanctivoro | Costa | −13% | +7% | 0 |
| Erbivoro | Corazzato | Costa | −7% | −5% | 0 |
| Erbivoro | Tossina difensiva | Costa | −2% | +1% | 0 |
| Carnivoro | Cacciatore di branco | Barriera | +6% | +7% | 0 |
| Carnivoro | Costrittore | Barriera | +4% | −8% | 0,5 |
| Carnivoro | Mimetico | Barriera | +4% | +2% | 0 |
| Carnivoro | Necrofago avanzato | Barriera | +8% | +2% | 0 |
| Onnivoro | Bentonico | Barriera | +20% | +5% | 0 |
| Onnivoro | Durofago | Barriera | +10% | +9% | 0,5 |
| Onnivoro | Territoriale | Barriera | +2% | +16% | 0 |
| Onnivoro | Migratore | Barriera | −8% | +0% | 0 |
| Erbivoro | Macroalghivoro | Barriera | −5% | +7% | 0 |
| Erbivoro | Gregario | Barriera | −9% | +0% | 0 |
| Erbivoro | Evasivo | Barriera | +2% | +10% | 0 |
| Erbivoro | Spinoso | Barriera | −4% | +1% | 0 |

---

## 13. Problemi ancora presenti
- Chi è otto o più volte più grande resta difficile da seminare senza ripari.
- Il bilanciamento dei caratteri si basa su poche partite automatiche.
- **La simulazione pesa di più in quasi tutti i mondi:** nella tabella del capitolo 12 il passo sale di solito di circa 1 ms, fino a 3 ms nella Goccia (il limite è 50 ms). Anche i fotogrammi al secondo calano, del 6-11%, e restano sopra 180 su questo PC. Su un telefono non è misurato. Il passo di simulazione nell'oceano è passato da 3,39 ms senza caratteri a 3,76 ms con i caratteri.

## 14. Parti incomplete e perché
- Nessuna prova su telefoni, Mac e Linux veri: non sono disponibili qui.
- La funzione aggiornata non è sul database vero: serve il permesso del proprietario.

## 15. Differenze rispetto alla richiesta
- **Gruppo biologico** del cannibale: coincide con la razza.
- **Gregario isolato:** la penalità è sulla difesa (−10%).
- **Mimetizzazione:** non nasconde ai giocatori umani, per una decisione precedente del proprietario.
- **Alleati:** stesso gruppo di gioco, oppure stesso carattere sociale senza scontri negli ultimi 30 secondi.
- **Sinergie:** sono spiegate al giocatore ma non aggiungono un bonus a parte.
- **Pressione e ossigeno:** non introdotti, come la richiesta permetteva.

---

## 16. File creati
- `backend/sql/003_genetics.sql`
- `backend/sql/postgres_003_genetics.sql`
- `data/genetics.json`
- `scripts/creatures/gene_looks.gd`
- `scripts/evolution/genetics.gd`
- `scripts/gameplay/sim/biology.gd`
- `scripts/gameplay/sim/carcasses.gd`
- `scripts/ui/hud/gene_row.gd`
- `scripts/ui/pages/genome_page.gd`
- `scripts/ui/screens/gene_choice.gd`
- `scripts/ui/widgets/gene_view.gd`
- `site/img/geni_en-m.webp`
- `site/img/geni_en.webp`
- `site/img/geni_it-m.webp`
- `site/img/geni_it.webp`
- `tests/builds.py`
- `tests/chase.gd`
- `tests/chase.tscn`
- `tests/unit/genes.gd`
- `tests/unit/genes.tscn`
- `tools/gene_icons.py`
- `GENETIC_EVOLUTION_UPDATE_REPORT.md`
- `assets/icons/ui/`: 48 icone dei caratteri e 10 di condizioni e pagine

## 17. File modificati
- `AGENTS.md`
- `ARCHITECTURE.md`
- `CHANGELOG.md`
- `DEVELOPMENT_STATUS.md`
- `ECONOMY.md`
- `GAME_DESIGN.md`
- `NETWORKING.md`
- `README.md`
- `ROADMAP.md`
- `TEST_REPORT.md`
- `UI_DESIGN_SYSTEM.md`
- `assets/shaders/food.gdshader`
- `backend/package.json`
- `backend/sql/supabase_accounts.sql`
- `backend/src/app.js`
- `backend/src/data.js`
- `backend/src/economy.js`
- `backend/src/rules.js`
- `backend/test/backend.test.js`
- `data/balance.json`
- `data/biomes.json`
- `data/events.json`
- `data/foods.json`
- `data/stages.json`
- `docs/BUILD.md`
- `docs/DEPLOYMENT.md`
- `export_presets.cfg`
- `installer/microvolution.iss`
- `locale/strings.csv`
- `project.godot`
- `scripts/ai/ai_brain.gd`
- `scripts/core/account_manager.gd`
- `scripts/core/catalog.gd`
- `scripts/core/local_account.gd`
- `scripts/core/scene_manager.gd`
- `scripts/core/settings_manager.gd`
- `scripts/creatures/creature_mesh_builder.gd`
- `scripts/creatures/creature_stats.gd`
- `scripts/creatures/creature_view.gd`
- `scripts/creatures/stats_calculator.gd`
- `scripts/gameplay/sim/event_director.gd`
- `scripts/gameplay/sim/food_field.gd`
- `scripts/gameplay/sim/motion.gd`
- `scripts/gameplay/sim/pastures.gd`
- `scripts/gameplay/sim/population.gd`
- `scripts/gameplay/sim/sim_creature.gd`
- `scripts/gameplay/sim/sim_world.gd`
- `scripts/gameplay/sim/strikes.gd`
- `scripts/gameplay/sim/world_def.gd`
- `scripts/gameplay/view/creature_layer.gd`
- `scripts/gameplay/view/player_controls.gd`
- `scripts/gameplay/view/world_screen.gd`
- `scripts/networking/account_bridge_friends.gd`
- `scripts/networking/account_bridge_local.gd`
- `scripts/networking/cloud_account.gd`
- `scripts/networking/game_client.gd`
- `scripts/networking/game_server.gd`
- `scripts/networking/network_manager.gd`
- `scripts/networking/protocol.gd`
- `scripts/networking/session.gd`
- `scripts/networking/snapshot_codec.gd`
- `scripts/ui/hud/ability_bar.gd`
- `scripts/ui/hud/hud.gd`
- `scripts/ui/hud/world_overlay.gd`
- `scripts/ui/hud/world_panels.gd`
- `scripts/ui/pages/creatures_page.gd`
- `scripts/ui/pages/evolution_page.gd`
- `scripts/ui/pages/play_page.gd`
- `scripts/ui/screens/creature_editor.gd`
- `scripts/ui/screens/onboarding.gd`
- `scripts/ui/widgets/creature_display.gd`
- `scripts/ui/widgets/editor_canvas.gd`
- `site/img/editor_en-m.webp`
- `site/img/editor_en.webp`
- `site/img/editor_it-m.webp`
- `site/img/editor_it.webp`
- `site/img/partita.mp4`
- `site/img/partita.webp`
- `site/index.html`
- `site/script.js`
- `tests/cloud_mock.py`
- `tests/growth.gd`
- `tests/kit.gd`
- `tests/play_flow.gd`
- `tests/run_all.py`
- `tests/unit/parity.mjs`
- `tests/unit/unit.gd`
- `tests/visual_creatures.gd`
- `tests/visual_screens.gd`
- `tools/gen_icons.py`
- `tools/loc.py`
- `tools/site_media.gd`
- `tools/site_media.py`
