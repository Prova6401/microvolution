class_name MissionRules
extends RefCounted
## Periodi e rotazione delle missioni. Gemello di missionPeriod/dailyMissions in backend/src/rules.js.

const MAX_STATS := ["max_mass", "best_life_s"]


static func day(unix: float) -> int:
	return int(floor(unix / 86400.0))


static func period(cat: String, unix: float) -> String:
	match cat:
		"daily": return "d%d" % day(unix)
		"weekly": return "w%d" % ((day(unix) + 3) / 7)
	return "all"


static func daily(unix: float) -> PackedStringArray:
	var ids := Catalog.missions.keys().filter(func(id: String) -> bool: return Catalog.missions[id].cat == "daily")
	ids.sort()
	var out := PackedStringArray()
	for i in mini(4, ids.size()):
		out.append(ids[(day(unix) * 3 + i) % ids.size()])
	return out


static func active(unix: float) -> PackedStringArray:
	var today := daily(unix)
	var out := PackedStringArray()
	for id: String in Catalog.missions:
		if Catalog.missions[id].cat != "daily" or today.has(id):
			out.append(id)
	return out


## Secondi al prossimo rinnovo delle missioni di questa categoria.
static func seconds_left(cat: String, unix: float) -> int:
	if cat == "daily":
		return int((day(unix) + 1) * 86400 - unix)
	if cat == "weekly":
		var d := day(unix)
		return int((d + 7 - (d + 3) % 7) * 86400 - unix)
	return -1
