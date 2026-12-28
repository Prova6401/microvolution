class_name Protocol
extends RefCounted
## Formato dei messaggi. Binario per i flussi ad alta frequenza, JSON per i messaggi rari.

const VERSION := 11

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
const GEOMETRY := 20   ## il mondo esatto, solo per chi l'ha calcolato diverso

const NO_BASE := 0xFFFF
const Q_SIZE := 9      ## x, y, angolo, velocità, massa, salute, flag, versione blueprint, potenziamenti
const MASS_K := 2000.0 ## massa in scala logaritmica: scarto dello 0,05% da un granello a cento milioni di miliardi
const POS_K := 8.0     ## posizioni in ottavi di unità: precise anche al bordo del mondo più grande

const IN_SPRINT := 1
const IN_ATTACK := 2
const IN_ABILITY := 4  ## bit 2..4: abilità 0..2


## Party formato durante la partita: l'identificativo è casuale, lo sa solo chi c'era.
static func team_id(raw: Variant) -> String:
	var t := str(raw) if raw is String else ""
	return t if t.length() == 13 and t[0] == "t" and t.substr(1).is_valid_hex_number() else ""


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


static func quantize(c: SimCreature, time: float) -> PackedInt32Array:
	return PackedInt32Array([
		roundi(c.motion.pos.x * POS_K), roundi(c.motion.pos.y * POS_K),
		posmod(roundi(c.motion.angle / TAU * 256.0), 256), clampi(roundi(c.motion.vel.length() * 0.35), 0, 255),
		quantize_mass(c.mass), clampi(ceili(c.health / c.stats.max_health(c.mass) * 255.0), 0, 255),
		c.flags(time), c.bp_version, c.boost_bits(time) | c.bio.signs << 8])


static func dequantize_pos(q: PackedInt32Array) -> Vector2:
	return Vector2(q[0], q[1]) / POS_K


static func quantize_mass(mass: float) -> int:
	return clampi(roundi(log(maxf(mass, 0.01) / 0.01) * MASS_K), 0, 65535)


static func dequantize_mass(v: int) -> float:
	return 0.01 * exp(v / MASS_K)


## Semi-larghezza visibile (unità mondo) per una massa di simulazione: telecamera e interest management.
## Ogni stadio riprende esattamente dalla visuale con cui finisce il precedente.
static func view_half(mass: float, stage: int) -> float:
	var st := Catalog.stage(stage)
	return float(st.lens) * clampf(pow(maxf(mass, 1.0) / float(st.start), float(st.widen)), 0.95, float(st.get("zoom", 2.6)))
