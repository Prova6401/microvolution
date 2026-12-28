# Interfaccia "Aquatic Glass"

Pannelli di vetro scuro sull'acqua, bordo chiaro sottile, un solo colore d'azione. Tutto passa da `scripts/ui/ui.gd`; i componenti sono in `scripts/ui/widgets/`.

| Ruolo | Colore |
|---|---|
| Testo, secondario, tenue | `#eafcff`, `#9cc6d2`, `#6f9dac` |
| Azione | `#5ff2dc` |
| Livelli ed esperienza | `#6cb8ff` |
| DNA | `#8df5a6` |
| Avviso, pericolo | `#ffc56b`, `#ff7f8a` |

- **Spazi:** 4, 8, 12, 16, 24, 32, 48. **Raggi:** 12, 18, 26, capsula.
- **Testo:** 54 display, 32 titolo, 22 sezione, 17 corpo, 15 piccolo, 13 didascalia; ridimensionabile dalle impostazioni.
- **Tocco:** area minima 54 (`UI.TOUCH`). L'altezza dello schermo in unità segue i punti fisici del telefono, quindi un tasto ha la stessa grandezza su ogni modello. `UI.safe` tiene fuori tacca e barra di sistema; `UI.inset` la applica.
- **Durante la partita niente riquadri.** I comandi sono `HudBubble`: una bolla d'acqua con colore, icona e livello del liquido. Il liquido dice sempre "quanto": energia nello scatto, ricarica nelle abilità, tempo nei potenziamenti, vita nei compagni, punteggio o tempo negli eventi. Un numero compare solo se serve aspettare.
- **Colori delle bolle:** corallo morso, blu scatto, uno per ogni abilità (`HudBubble.COLORS`); rosso quando manca energia o vita.
- **Con le dita:** in alto a sinistra ritratto, vita e classifica; in alto a destra pausa e mappa; a destra in basso solo i comandi. Con il mouse le stesse bolle stanno in basso al centro.
- **Genoma:** `GeneView` disegna caratteri, effetti e totali ovunque (scelta, pagina, editor). Verde per i pregi, rosso per i difetti, azzurro e giallo per quelli che valgono solo in certe condizioni, sempre con un'icona e la parola: il colore non basta mai da solo. Il disegno di ogni carattere è in `assets/icons/ui/gene_*.svg` (`tools/gene_icons.py`).
- **Segni del momento:** `GeneRow` vicino alla vita, solo quando dicono qualcosa: accesi quando il carattere funziona, spenti spariscono dopo sei secondi.
- **Pulsanti:** uno solo `primary` per finestra. Un'azione impossibile si spegne e dice perché.
- **Finestre:** `SceneManager.modal`, `confirm`, `toast`. Esc e il tasto Indietro di Android chiudono la più recente.
- **Accessibilità:** movimento ridotto (anche per l'ondata della metamorfosi), colori alternativi per daltonismo, tasti e comandi touch personalizzabili, controller.
