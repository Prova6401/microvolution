class_name Protocol
extends RefCounted
## Formato dei messaggi. Binario per i flussi ad alta frequenza, JSON per i messaggi rari.

const VERSION := 3

# client -> server
const HELLO := 1
const INPUT := 2
const REQ := 3
const PING := 4
# server -> client
const WELCOME := 10
const SNAP := 11
const INFO := 12
const FOOD := 13
const EVENT := 14
const PONG := 15
const BOARD := 17
const REJECT := 18
const PARTY := 19

const NO_BASE := 0xFFFF
const Q_SIZE := 8      ## x, y, angolo, velocità, massa, salute, flag, versione blueprint

const IN_SPRINT := 1
const IN_ATTACK := 2
const IN_ABILITY := 4  ## bit 2..4: abilità 0..2


static func pack_json(type: int, data: Variant) -> PackedByteArray:
	var raw := JSON.stringify(data).to_utf8_buffer()
	var out := PackedByteArray([type, 0])
	if raw.size() > 400:
		out[1] = 1
		out.resize(6)
		out.encode_u32(2, raw.size())
		out.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	else:
		out.append_array(raw)
	return out


## Restituisce null se il contenuto non è valido o supera i limiti.
static func unpack_json(data: PackedByteArray, max_size: int = 262144) -> Variant:
	if data.size() < 2:
		return null
	var raw: PackedByteArray
	if data[1] == 1:
		if data.size() < 7:
			return null
		var size := data.decode_u32(2)
		if size > max_size:
			return null
		raw = data.slice(6).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	else:
		raw = data.slice(2)
	if raw.is_empty() or raw.size() > max_size:
		return null
	var json := JSON.new()
	return json.data if json.parse(raw.get_string_from_utf8()) == OK else null


static func quantize(c: SimCreature, world_radius: float, time: float) -> PackedInt32Array:
	var k := 65535.0 / (world_radius * 2.0)
	return PackedInt32Array([
		clampi(roundi((c.motion.pos.x + world_radius) * k), 0, 65535), clampi(roundi((c.motion.pos.y + world_radius) * k), 0, 65535),
		posmod(roundi(c.motion.angle / TAU * 256.0), 256), clampi(roundi(c.motion.vel.length() * 0.35), 0, 255),
		clampi(roundi(sqrt(c.mass) * 900.0), 0, 65535), clampi(ceili(c.health / c.stats.max_health(c.mass) * 255.0), 0, 255),
		c.flags(time), c.bp_version])


static func dequantize_pos(q: PackedInt32Array, world_radius: float) -> Vector2:
	var k := world_radius * 2.0 / 65535.0
	return Vector2(q[0] * k - world_radius, q[1] * k - world_radius)


static func dequantize_mass(v: int) -> float:
	var r := v / 900.0
	return r * r


## Semi-larghezza visibile (unità mondo) in funzione della massa: usata da telecamera e interest management.
static func view_half(mass: float, view_scale: float = 1.0) -> float:
	return Catalog.num("net/view_base") * clampf(pow(maxf(mass, 1.0) / 10.0, 0.2), 0.95, 2.3) * 0.82 * view_scale
