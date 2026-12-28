class_name SnapshotCodec
extends RefCounted
## Codifica delta degli snapshot rispetto all'ultimo confermato dal client.


## self_state: vedi GameServer._self_state. visible/base: Dictionary id -> stato quantizzato.
static func encode(seq: int, base_seq: int, time: float, ack: int, self_state: Array, visible: Dictionary, base: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(Protocol.SNAP)
	b.put_u16(seq)
	b.put_u16(base_seq)
	b.put_float(time)
	b.put_u16(ack)
	b.put_u8(1 if self_state.size() > 0 else 0)
	if self_state.size() > 0:
		b.put_u16(self_state[0])
		for i in range(1, 11):
			b.put_float(self_state[i])
		b.put_u16(self_state[11])
		for cd: float in self_state[12]:
			b.put_u8(clampi(ceili(cd * 10.0), 0, 255))
	var gone: Array[int] = []
	for id: int in base:
		if not visible.has(id):
			gone.append(id)
	b.put_u16(gone.size())
	for id in gone:
		b.put_u16(id)
	var count_at := b.get_position()
	b.put_u16(0)
	var n := 0
	for id: int in visible:
		var q: PackedInt32Array = visible[id]
		var o: Variant = base.get(id)
		var mask := 0
		if o == null:
			mask = 63 | (128 if q[8] != 0 else 0)
		else:
			if q[0] != o[0] or q[1] != o[1]: mask |= 1
			if q[2] != o[2] or q[3] != o[3]: mask |= 2
			if q[4] != o[4]: mask |= 4
			if q[5] != o[5]: mask |= 8
			if q[6] != o[6]: mask |= 16
			if q[7] != o[7]: mask |= 32
			if q[8] != o[8]: mask |= 128
		if mask == 0:
			continue
		# Posizione: scarto dalla base in 2 byte per asse; per intero solo se nuova o balzata lontano.
		var step := Vector2i.ZERO
		if mask & 1:
			if o != null:
				step = Vector2i(q[0] - o[0], q[1] - o[1])
			if o == null or absi(step.x) > 32000 or absi(step.y) > 32000:
				mask |= 64
		n += 1
		b.put_u16(id)
		b.put_u8(mask)
		if mask & 64:
			b.put_32(q[0])
			b.put_32(q[1])
		elif mask & 1:
			b.put_16(step.x)
			b.put_16(step.y)
		if mask & 2:
			b.put_u8(q[2])
			b.put_u8(q[3])
		if mask & 4: b.put_u16(q[4])
		if mask & 8: b.put_u8(q[5])
		if mask & 16: b.put_u8(q[6])
		if mask & 32: b.put_u8(q[7])
		if mask & 128: b.put_u16(q[8])
	b.seek(count_at)
	b.put_u16(n)
	return b.data_array


## history: seq -> Dictionary id -> stato. Restituisce {} se la base non è disponibile.
static func decode(data: PackedByteArray, history: Dictionary) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u8()
	var out := {"seq": b.get_u16(), "base": b.get_u16(), "time": b.get_float(), "ack": b.get_u16(), "self": []}
	if b.get_u8() == 1:
		var s := [b.get_u16()]
		for i in 10:
			s.append(b.get_float())
		s.append(b.get_u16())
		s.append([b.get_u8() * 0.1, b.get_u8() * 0.1, b.get_u8() * 0.1, b.get_u8() * 0.1])
		out.self = s
	var state := {}
	if out.base != Protocol.NO_BASE:
		if not history.has(out.base):
			return {}
		state = (history[out.base] as Dictionary).duplicate()
	for i in b.get_u16():
		state.erase(b.get_u16())
	for i in b.get_u16():
		var id := b.get_u16()
		var mask := b.get_u8()
		var q: PackedInt32Array
		if state.has(id):
			q = (state[id] as PackedInt32Array).duplicate()
		else:
			q.resize(Protocol.Q_SIZE)
		if mask & 64:
			q[0] = b.get_32()
			q[1] = b.get_32()
		elif mask & 1:
			q[0] += b.get_16()
			q[1] += b.get_16()
		if mask & 2:
			q[2] = b.get_u8()
			q[3] = b.get_u8()
		if mask & 4: q[4] = b.get_u16()
		if mask & 8: q[5] = b.get_u8()
		if mask & 16: q[6] = b.get_u8()
		if mask & 32: q[7] = b.get_u8()
		if mask & 128: q[8] = b.get_u16()
		state[id] = q
	out["state"] = state
	return out
