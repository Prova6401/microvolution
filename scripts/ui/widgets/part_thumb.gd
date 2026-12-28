class_name PartThumb
extends RefCounted
## Miniature di parti, pattern e materiali ottenute dallo stesso motore procedurale delle creature.

static func part(id: String, colors: Dictionary, box: Vector2 = Vector2(92, 66)) -> CreatureDisplay:
	var def := Catalog.part(id)
	var bp := Blueprint.default_creature("x")
	var t: float = {"head": 0.03, "tail": 1.0}.get(def.zone, 0.45)
	var s := 0.0
	var sym := Blueprint.SYM_NONE
	if def.zone == "edge" or (def.zone == "any" and def.layer < 0):
		s = 1.0
		sym = Blueprint.SYM_BILATERAL
	elif def.category == "eye":
		t = 0.3
	bp.parts = [Blueprint.new_part(id, t, s, sym)]
	bp.body.nodes = [{"g": 0.0, "w": 13.0, "y": 0.0, "a": 0.0}, {"g": 15.0, "w": 17.0, "y": 0.0, "a": 0.0}, {"g": 15.0, "w": 12.0, "y": 0.0, "a": 0.0}]
	bp.colors = colors.duplicate()
	bp.colors.p = "#2b6f80"
	bp.colors.s = "#123d4d"
	bp.colors.t = "#3d8a99"
	bp.pattern.id = "none"
	var d := CreatureDisplay.make(bp, box, false)
	d.facing = -0.35
	d.fill = 0.92
	return d


static func skin(bp: Dictionary, pattern: String, material_id: String, box: Vector2 = Vector2(92, 60)) -> CreatureDisplay:
	var c := bp.duplicate(true)
	c.parts = []
	c.body.nodes = [{"g": 0.0, "w": 24.0, "y": 0.0, "a": 0.0}, {"g": 30.0, "w": 27.0, "y": 0.0, "a": 0.0}, {"g": 30.0, "w": 24.0, "y": 0.0, "a": 0.0}]
	Blueprint.dress(c, pattern)
	if pattern != "none" and float(c.pattern.intensity) < 0.4:
		c.pattern.intensity = 0.8
	c.material.id = material_id
	var d := CreatureDisplay.make(c, box, false)
	d.fill = 0.95
	return d
