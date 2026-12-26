# Regole del gioco

## Ciclo
Mangiare, crescere, combattere o fuggire, entrare in una Camera Evolutiva, modificare la creatura, ripartire. Il DNA e il livello restano tra una partita e l'altra; la massa si perde morendo.

## Stadi (`data/stages.json`)
| | Goccia | Mare |
|---|---|---|
| Raggio della mappa | 5.200 | 14.000 |
| Massa iniziale mostrata | 10 | 500 |
| Massa mostrata / simulata | 1 | 25 |
| Camere Evolutive | 5 | 14 |
| Ambienti | Acque luminose, Foresta di alghe, Barriera corallina, Distesa di sedimenti, Bocche idrotermali, Abisso | Prateria di posidonia, Bosco di laminarie, Laguna di sabbia, Giardino di gorgonie, Mare aperto, Scarpata profonda |

**Metamorfosi:** a massa 300 la creatura si gonfia per 3,2 secondi, intoccabile, poi passa in mare. Riceve 150 DNA, 500 XP e 6 secondi di protezione. DNA, statistiche e missioni della partita proseguono. Chi muore in mare rinasce in mare. Raggiunto una volta, il mare si può scegliere come partenza.

**In mare** si ingoia con un solo contatto chi pesa almeno 2,5 volte meno. Cibo, branchi e fauna seguono i giocatori, perché la mappa è troppo grande per riempirla tutta.

## Livelli di crescita (massa mostrata)
Micro 0, Piccolo 25, Sviluppato 80, Dominante 160, Gigante 300, Marino 500, Nuotatore 1.250, Imponente 3.000, Titano 6.000, Leviatano 10.000.

## Creatura
Corpo da 3 a 10 segmenti, fino a 48 parti (80 disponibili, 12 marine), colori, motivi, materiali. Le parti cambiano le statistiche con rendimenti decrescenti; la complessità massima cresce con il livello del giocatore. Diete: erbivora, onnivora, carnivora. Sei specializzazioni.

## Obiettivi
43 missioni (introduzione, giornaliere, settimanali, permanenti, di ambiente, di squadra, di evoluzione) e 13 obiettivi, in `data/missions.json` e `data/achievements.json`.

## Modalità
"Gioca": partita aperta contro bot e chi sta giocando (fino a 8 persone), da soli se manca la rete. "Amici": in squadra (5) o rivali (8) con un codice. Sandbox senza ricompense dalla pagina Creature, tutorial al primo avvio. Il server dedicato esiste ed è provato in locale, non pubblicato.
