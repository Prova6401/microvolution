extends Node
## Inseguimenti: chi è più grande raggiunge chi scappa? Per ogni mondo e rapporto di massa, su 12 fughe da posizioni diverse:
## quante finiscono in un contatto entro 25 secondi, dopo quanto, e quanta energia resta a chi insegue.
## «dritto» scappa in linea retta; «scarti» gira di lato quando l'altro è vicino, come fa chi gioca. Args: caratteri di chi insegue (o -), caratteri di chi scappa (o -), mondo. Ambiente: STRIDE e INERTIA per provare altri valori.

const TRIES := 12
const LIMIT := 25.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var hunter_genes := PackedStringArray() if a.is_empty() or a[0] == "-" else a[0].split(",", false)
	var prey_genes := PackedStringArray() if a.size() < 2 or a[1] == "-" else a[1].split(",", false)
	print("insegue: %s   scappa: %s" % [hunter_genes, prey_genes])
	for stage in Catalog.stages.size():
		if a.size() > 2 and int(a[2]) != stage:
			continue
		var def := Catalog.stage(stage)      # per provare altri valori senza toccare i dati
		if OS.has_environment("STRIDE"):
			def.stride = float(OS.get_environment("STRIDE"))
		if OS.has_environment("INERTIA"):
			def.inertia = float(OS.get_environment("INERTIA"))
		var sim := SimWorld.new({"seed": 11, "stage": stage, "bots": 0, "fauna": 0, "food": 0, "events": false})
		var line := "mondo %d" % stage
		for ratio: float in [1.5, 3.0, 8.0, 20.0]:
			line += "  | ×%s" % Progression.short(ratio)
			for weave: bool in [false, true]:
				var hits := 0
				var sum := 0.0
				var left := 0.0
				for k in TRIES:
					var r := _chase(sim, ratio, weave, k, hunter_genes, prey_genes)
					hits += int(r[0] < LIMIT)
					sum += r[0] if r[0] < LIMIT else 0.0
					left += r[1]
				line += "  %s %d/%d%s en %d%%" % ["scarti" if weave else "dritto", hits, TRIES, " %.0fs" % (sum / hits) if hits else "", roundi(100.0 * left / TRIES)]
		print(line)
	get_tree().quit()


func _chase(sim: SimWorld, ratio: float, weave: bool, k: int, hg: PackedStringArray, pg: PackedStringArray) -> Array:
	var stage := sim.world.stage
	var start := float(sim.rules.start) * 1.5
	var make := func(diet: String, m: float, genes: PackedStringArray, id: String) -> SimCreature:
		var bp := Blueprint.recast(Blueprint.default_creature("P", diet), stage)
		var c := sim.add_player(id, "P", Blueprint.sanitize(bp), 30, "", m, {}, genes)
		c.protect_until = 0.0
		c.energy = c.stats.max_energy()
		return c
	var prey: SimCreature = make.call("herb", start, pg, "a")
	var hunter: SimCreature = make.call("carn", start * ratio, hg, "b")
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + k
	var at := sim.random_open_pos(hunter.radius() * 4.0)
	var way := Vector2.from_angle(rng.randf() * TAU)
	var gap := hunter.radius() + prey.radius() + sim.world.view_half(prey.mass) * 0.45      # lo vede arrivare a metà del suo campo visivo
	prey.motion.pos = at
	hunter.motion.pos = at - way * gap
	hunter.motion.angle = way.angle()
	prey.motion.angle = way.angle() + 0.6
	var side := 1.0
	var until := -1
	for i in int(LIMIT * 20.0):
		var to := prey.pos() - hunter.pos()
		var d := to.length() - hunter.radius() - prey.radius()
		if d <= hunter.radius() * 0.15:
			_clear(sim)
			return [i * 0.05, hunter.energy / hunter.stats.max_energy()]
		var dir := to.normalized()
		if weave:      # scarta all'ultimo momento e tiene la virata finché l'altro non è passato
			if i > until and d < maxf(hunter.radius() * 2.4, 90.0):
				side = 1.0 if hunter.motion.vel.cross(prey.motion.vel) >= 0.0 else -1.0
				until = i + 16
			if i <= until:
				dir = hunter.motion.vel.normalized().rotated(side * 1.6)
		for pair: Array in [[prey, dir], [hunter, to.normalized()]]:
			var c: SimCreature = pair[0]
			c.dir = TestKit.around_rocks(sim, c, pair[1])
			c.want_sprint = c.energy > 3.0 and (c != hunter or d < sim.world.view_half(hunter.mass) * 0.8)
			sim.step_motion(c, c.dir, c.want_sprint, 0.05)
		sim.tick(0.05)
		sim.out.clear()
	var e := hunter.energy / hunter.stats.max_energy()
	_clear(sim)
	return [INF, e]


func _clear(sim: SimWorld) -> void:
	for id: int in sim.creatures.keys():
		sim.remove_creature(id)
	sim.out.clear()
