class_name CreatureStats
extends RefCounted
## Statistiche derivate da un blueprint. Moltiplicatori indipendenti dalla massa + funzioni di scala.

var speed := 1.0
var accel := 1.0
var agility := 1.0
var stability := 0.0
var health := 1.0
var energy := 1.0
var regen := 1.0
var upkeep := 1.0
var damage := 1.0
var defense := 0.0
var reflect := 0.0
var vision := 1.0
var dark_vision := 0.0
var fov := 0.0
var sense := 0.0
var resist := 0.0
var support := 0.0
var reach := 0.0
var slow := 0.0
var drain := 0.0
var diet := {"plant": 0.0, "meat": 0.0, "detritus": 0.0, "mineral": 0.0}
var filter_radius := 1.0
var light_energy := 0.0
var light_mass := 0.0
var vent_energy := 0.0
var vent_mass := 0.0
var aura_heal := 0.0
var complexity := 0
var abilities := PackedStringArray()
var sector_defense := PackedFloat32Array()   ## 8 settori attorno al corpo (0 = fronte)
var sector_reflect := PackedFloat32Array()
var weapons: Array[Dictionary] = []          ## {pos, dir, dmg, reach} in spazio corpo
var area := 1.0
var hit_centers := PackedVector2Array()
var hit_radii := PackedFloat32Array()
var bound := 1.0
var mouth_offset := Vector2.ZERO


# Le leggi di potenza della massa vengono chieste decine di volte per tick con lo stesso valore:
# si ricalcolano solo quando la massa (o l'area) cambia.
var _for_mass := -1.0
var _for_area := -1.0
var _radius := 0.0
var _scale := 0.0


func radius(mass: float) -> float:
	if mass != _for_mass or area != _for_area:
		_refresh(mass)
	return _radius


func _refresh(mass: float) -> void:
	var m: Dictionary = Catalog.balance.mass
	# Oltre size_limit il corpo riempirebbe lo schermo: i punti continuano, la taglia si ferma qui.
	_radius = float(m.radius_base) * pow(clampf(mass, 1.0, float(m.size_limit)) / float(m.radius_mass), float(m.radius_exponent))
	_scale = sqrt(PI * _radius * _radius / area)
	_for_mass = mass
	_for_area = area


## Scala visiva: l'area del corpo dipende solo dalla massa, mai dalla forma disegnata.
func body_scale(mass: float) -> float:
	if mass != _for_mass or area != _for_area:
		_refresh(mass)
	return _scale


## Massa che conta per forza, salute e agilità: oltre una soglia cresce molto più piano dei punti,
## così un duello tra giganti dura quanto uno tra pesci normali e nessuno diventa una statua.
static func heft(mass: float) -> float:
	var m: Dictionary = Catalog.balance.mass
	var from := float(m.heft_from)
	return mass if mass <= from else from * pow(mass / from, float(m.heft_exponent))


func max_speed(mass: float) -> float:
	var m: Dictionary = Catalog.balance.motion
	return float(m.base_speed) * speed / pow(maxf(heft(mass), 1.0) / 10.0, float(m.speed_mass_exponent))


func turn_rate(mass: float) -> float:
	var m: Dictionary = Catalog.balance.motion
	return float(m.base_turn) * agility / pow(maxf(heft(mass), 1.0) / 10.0, float(m.turn_mass_exponent))


func max_health(mass: float) -> float:
	var v: Dictionary = Catalog.balance.vitals
	return (float(v.health_base) + float(v.health_mass) * pow(heft(mass), float(v.health_mass_exponent))) * health


func max_energy() -> float:
	return float(Catalog.balance.vitals.energy_base) * energy


func upkeep_per_s(mass: float) -> float:
	var v: Dictionary = Catalog.balance.vitals
	return (float(v.upkeep_base) + float(v.upkeep_mass) * pow(heft(mass), float(v.upkeep_mass_exponent))) * upkeep


func attack_power(mass: float) -> float:
	return damage * pow(maxf(heft(mass), 1.0) / 10.0, float(Catalog.balance.combat.damage_mass_exponent))


func perception(light: float = 1.0) -> float:
	var dark := clampf(1.0 - light, 0.0, 1.0)
	return 430.0 * vision * lerpf(1.0, clampf(0.55 + dark_vision, 0.35, 1.15), dark) + 260.0 * sense
