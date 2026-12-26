class_name TestKit
extends RefCounted
## Aiuti comuni alle prove con finestra.

## Rende il profilo di prova un veterano e gli dà un corpo adatto allo stadio. Restituisce "" oppure l'errore.
static func veteran(stage: int, build: String = "hunter", seed_value: int = 77) -> String:
	var d := AccountManager.local.d
	d.xp = 400000
	d.stats["max_mass"] = 200000.0
	d.stats["world"] = 4.0
	d.owned = Catalog.parts.keys()
	AccountManager.refresh()
	var bp := CreatureGenerator.random(seed_value + stage, 40, build, {}, stage)
	bp.name = "Primordia"
	var res: Dictionary = await AccountManager.save_creature(bp, true)
	return str(res.get("error", ""))
