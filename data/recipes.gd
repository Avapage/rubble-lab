extends RefCounted
## Structure recipes as data. A new structure is a new entry, never a new script.
## Each recipe names its designed weak point.

const NAMES := ["Glass Cards", "Crates and Barrels", "Brick Wall", "Tower", "Bridge", "Everyday Objects", "House", "Car Prop"]

static func _p(list: Array, pos: Vector3, size: Vector3, mat: String, rot_y: float = 0.0, tags: Array = []) -> void:
	list.append({"p": pos, "s": size, "m": mat, "r": rot_y, "t": tags})

static func get_recipe(index: int) -> Array:
	match index:
		0: return _glass_cards()
		1: return _crates()
		2: return _wall()
		3: return _tower()
		4: return _bridge()
		5: return _objects()
		6: return _house()
		7: return _car()
	return _glass_cards()

static func _glass_cards() -> Array:
	# Weak point: any pane. First structure, huge shatter, teaches aiming.
	var l: Array = []
	for level in 3:
		var y: float = 0.55 + level * 1.15
		var count: int = 3 - level
		for i in count:
			var x: float = (i - (count - 1) / 2.0) * 1.5
			_p(l, Vector3(x - 0.45, y, 0), Vector3(0.06, 1.1, 0.9), "glass")
			_p(l, Vector3(x + 0.45, y, 0), Vector3(0.06, 1.1, 0.9), "glass")
			_p(l, Vector3(x, y + 0.58, 0), Vector3(1.4, 0.08, 1.0), "wood")
	_p(l, Vector3(2.6, 0.35, 0.8), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l

static func _crates() -> Array:
	# Weak point: the middle barrel. Chain ripples through the stack.
	var l: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for layer in 4:
		var n: int = 4 - (layer / 2)
		for ix in n:
			for iz in 2:
				var x: float = (ix - (n - 1) / 2.0) * 0.66
				var z: float = (iz - 0.5) * 0.66
				_p(l, Vector3(x, 0.33 + layer * 0.66, z), Vector3(0.62, 0.62, 0.62), "wood", rng.randf_range(-0.04, 0.04))
	_p(l, Vector3(0, 0.35, 1.15), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel", "weak"])
	_p(l, Vector3(-1.4, 0.35, 1.15), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	_p(l, Vector3(1.4, 0.35, 1.15), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l

static func _wall() -> Array:
	# Weak point: pre-cracked brick near the base, marked weak.
	var l: Array = []
	for row in 6:
		var offset: float = 0.26 if row % 2 == 1 else 0.0
		for col in 10:
			var x: float = (col - 4.5) * 0.52 + offset
			var tags: Array = ["weak"] if row == 0 and col == 5 else []
			_p(l, Vector3(x, 0.14 + row * 0.27, 0), Vector3(0.5, 0.25, 0.28), "brick", 0, tags)
	_p(l, Vector3(0, 1.72, 0), Vector3(5.4, 0.18, 0.5), "concrete")
	for i in 5:
		_p(l, Vector3(-2.0 + i * 1.0, 2.12, 0), Vector3(0.7, 0.6, 0.06), "glass")
	return l

static func _tower() -> Array:
	# Weak point: ground floor columns. Remove two and it tips, not drops.
	var l: Array = []
	for floor_i in 8:
		var y: float = floor_i * 1.05
		for sx in [-1.1, 1.1]:
			for sz in [-1.1, 1.1]:
				_p(l, Vector3(sx, y + 0.5, sz), Vector3(0.32, 1.0, 0.32), "concrete")
		_p(l, Vector3(0, y + 1.05, 0), Vector3(2.9, 0.16, 2.9), "wood" if floor_i % 2 == 0 else "concrete")
		if floor_i < 7:
			_p(l, Vector3(0, y + 0.55, 1.25), Vector3(2.2, 0.9, 0.05), "glass")
			_p(l, Vector3(0, y + 0.55, -1.25), Vector3(2.2, 0.9, 0.05), "glass")
		if floor_i == 2:
			_p(l, Vector3(0.6, y + 1.5, 0.4), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
			_p(l, Vector3(-0.6, y + 1.5, -0.4), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l

static func _bridge() -> Array:
	# Weak point: pre-cracked left pier. Steel deck holds by tension links.
	var l: Array = []
	for px in [-3.4, 3.4]:
		for seg in 3:
			var tags: Array = ["weak"] if px < 0 and seg == 0 else []
			_p(l, Vector3(px, 0.5 + seg * 1.0, 0), Vector3(0.8, 1.0, 1.8), "concrete", 0, tags)
	for i in 7:
		var x: float = -3.6 + i * 1.2
		_p(l, Vector3(x, 3.15, 0), Vector3(1.18, 0.22, 2.0), "steel")
		_p(l, Vector3(x, 3.75, 0.95), Vector3(1.18, 0.08, 0.08), "steel")
		_p(l, Vector3(x, 3.75, -0.95), Vector3(1.18, 0.08, 0.08), "steel")
		if i % 2 == 0:
			_p(l, Vector3(x, 3.45, 0.95), Vector3(0.08, 0.6, 0.08), "steel")
			_p(l, Vector3(x, 3.45, -0.95), Vector3(0.08, 0.6, 0.08), "steel")
	_p(l, Vector3(0, 3.65, 0), Vector3(0.62, 0.62, 0.62), "wood")
	_p(l, Vector3(1.2, 3.6, 0.3), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l

static func _objects() -> Array:
	# Weak point: table legs. Small things are fun too.
	var l: Array = []
	# Table with bottles
	for sx in [-0.8, 0.8]:
		for sz in [-0.4, 0.4]:
			_p(l, Vector3(sx - 1.6, 0.4, sz), Vector3(0.09, 0.8, 0.09), "wood")
	_p(l, Vector3(-1.6, 0.85, 0), Vector3(1.9, 0.1, 1.0), "wood")
	for i in 4:
		_p(l, Vector3(-2.2 + i * 0.4, 1.1, 0.15), Vector3(0.16, 0.42, 0.16), "glass")
	# Chair
	for sx in [-0.25, 0.25]:
		for sz in [-0.25, 0.25]:
			_p(l, Vector3(sx + 0.4, 0.25, sz), Vector3(0.07, 0.5, 0.07), "wood")
	_p(l, Vector3(0.4, 0.53, 0), Vector3(0.62, 0.08, 0.62), "plastic")
	_p(l, Vector3(0.4, 0.95, -0.28), Vector3(0.62, 0.8, 0.07), "plastic")
	# Shelf with boxes and a television
	for sx in [-0.7, 0.7]:
		_p(l, Vector3(sx + 2.2, 0.9, 0), Vector3(0.09, 1.8, 0.5), "steel")
	for lvl in 3:
		_p(l, Vector3(2.2, 0.25 + lvl * 0.65, 0), Vector3(1.5, 0.08, 0.55), "wood")
		_p(l, Vector3(1.85, 0.55 + lvl * 0.65, 0), Vector3(0.45, 0.45, 0.45), "wood")
		_p(l, Vector3(2.55, 0.5 + lvl * 0.65, 0), Vector3(0.3, 0.35, 0.3), "glass")
	_p(l, Vector3(2.2, 2.25, 0), Vector3(1.1, 0.65, 0.08), "plastic", 0, ["target"])
	return l

static func _house() -> Array:
	# Weak point: garage barrels. Contract showcase.
	var l: Array = []
	# Back and side walls from brick segments with window gaps
	for row in 4:
		var y: float = 0.35 + row * 0.7
		for i in 6:
			var x: float = -2.5 + i * 1.0
			if row == 1 and (i == 1 or i == 4):
				_p(l, Vector3(x, y, -1.8), Vector3(0.9, 0.65, 0.06), "glass")
			else:
				_p(l, Vector3(x, y, -1.8), Vector3(0.95, 0.65, 0.25), "brick")
			if row == 1 and i == 2:
				_p(l, Vector3(x, y, 1.8), Vector3(0.9, 0.65, 0.06), "glass")
			elif not (row < 3 and i == 3):
				_p(l, Vector3(x, y, 1.8), Vector3(0.95, 0.65, 0.25), "brick")
		for i in 4:
			var z: float = -1.35 + i * 0.9
			_p(l, Vector3(-3.0, y, z), Vector3(0.25, 0.65, 0.85), "brick")
			_p(l, Vector3(3.0, y, z), Vector3(0.25, 0.65, 0.85), "brick")
	# Roof slabs, slight slope faked by stepped heights
	for i in 5:
		_p(l, Vector3(0, 3.0 + (2 - abs(i - 2)) * 0.22, -1.6 + i * 0.8), Vector3(6.6, 0.14, 0.85), "wood")
	# Furniture and garage barrels
	_p(l, Vector3(-1.5, 0.45, 0), Vector3(1.6, 0.9, 0.8), "plastic")
	_p(l, Vector3(1.2, 0.4, -0.8), Vector3(1.2, 0.8, 0.7), "wood")
	_p(l, Vector3(2.3, 0.35, 1.0), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel", "weak"])
	_p(l, Vector3(1.7, 0.35, 1.0), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l

static func _car() -> Array:
	# Weak point: wheels and glass. Destructible prop, not a vehicle simulator.
	var l: Array = []
	_p(l, Vector3(0, 0.55, 0), Vector3(3.6, 0.55, 1.6), "steel")
	_p(l, Vector3(-0.15, 1.15, 0), Vector3(1.9, 0.65, 1.45), "glass")
	_p(l, Vector3(-0.15, 1.52, 0), Vector3(2.0, 0.1, 1.5), "steel")
	_p(l, Vector3(1.85, 0.6, 0), Vector3(0.15, 0.5, 1.5), "plastic")
	_p(l, Vector3(-1.85, 0.6, 0), Vector3(0.15, 0.5, 1.5), "plastic")
	for sx in [-1.25, 1.25]:
		for sz in [-0.85, 0.85]:
			_p(l, Vector3(sx, 0.38, sz), Vector3(0.72, 0.72, 0.3), "rubber", 0, ["wheel"])
	_p(l, Vector3(0.3, 0.95, 0.82), Vector3(1.0, 0.55, 0.06), "steel", 0, ["door"])
	_p(l, Vector3(0.3, 0.95, -0.82), Vector3(1.0, 0.55, 0.06), "steel", 0, ["door"])
	_p(l, Vector3(2.6, 0.35, 0.9), Vector3(0.5, 0.7, 0.5), "barrel", 0, ["barrel"])
	return l
