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
- **Tocco:** area minima 48; su touch tutto è ingrandito del 25%.
- **Pulsanti:** uno solo `primary` per finestra. Un'azione impossibile si spegne e dice perché.
- **Finestre:** `SceneManager.modal`, `confirm`, `toast`. Esc e il tasto Indietro di Android chiudono la più recente.
- **Accessibilità:** movimento ridotto (anche per l'ondata della metamorfosi), colori alternativi per daltonismo, tasti e comandi touch personalizzabili, controller.
