class_name Motion
extends RefCounted
## Integrazione del moto condivisa da server e predizione client. Nessun accesso a stato globale mutabile.

class State:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var angle := 0.0

	func copy_from(o: State) -> void:
		pos = o.pos
		vel = o.vel
		angle = o.angle

	func duplicate() -> State:
		var s := State.new()
		s.copy_from(self)
		return s


static var _accel := Catalog.num("motion/base_accel")
static var _sprint := Catalog.num("motion/sprint_mult")


static func step(st: State, dir: Vector2, sprint: bool, stats: CreatureStats, mass: float, speed_mult: float, world: WorldDef, time: float, dt: float, turning: float = 1.0) -> void:
	var throttle := minf(dir.length(), 1.0)
	# Mole: chi è cresciuto molto in questo mondo nuota forte in linea retta, ma vira e riparte con più fatica. Vale per tutti allo stesso modo.
	var bulk := pow(maxf(mass / world.start_mass, 1.0), -world.inertia)
	var burst := 1.0 + (_sprint - 1.0) * bulk if sprint else 1.0      # lo scatto è dei piccoli
	var forward := Vector2.from_angle(st.angle)
	var desired := Vector2.ZERO
	if throttle > 0.05:
		st.angle = rotate_toward(st.angle, dir.angle(), stats.turn_rate(mass) * speed_mult_turn(speed_mult) * turning * bulk * dt)
		forward = Vector2.from_angle(st.angle)
		var align := clampf(forward.dot(dir / dir.length()) * 0.6 + 0.4, 0.2, 1.0)
		desired = forward * stats.max_speed(mass) * speed_mult * throttle * align * burst
	var rate := _accel * stats.quickness(mass) * bulk * (1.0 if throttle > 0.05 else 0.62)
	st.vel = st.vel.lerp(desired, 1.0 - exp(-rate * dt))
	var drift := world.current_at(st.pos, time) * (1.0 - stats.stability)
	st.pos = world.resolve(st.pos + (st.vel + drift) * dt, stats.radius(mass) * 0.72)


static func speed_mult_turn(speed_mult: float) -> float:
	return clampf(speed_mult + 0.25, 0.3, 1.0)
