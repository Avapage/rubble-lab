extends RefCounted
## Single source of truth for game materials. Game density, not real density.

const TABLE := {
	"glass": {"density": 400.0, "friction": 0.3, "bounce": 0.05, "toughness": 0.15, "bond": 0.4, "color": Color(0.35, 0.72, 0.9, 0.6), "dust": Color(0.8, 0.95, 1.0), "pitch": 1.9},
	"wood": {"density": 500.0, "friction": 0.6, "bounce": 0.15, "toughness": 0.5, "bond": 0.9, "color": Color(0.72, 0.47, 0.25), "dust": Color(0.9, 0.75, 0.5), "pitch": 1.0},
	"brick": {"density": 900.0, "friction": 0.8, "bounce": 0.05, "toughness": 1.0, "bond": 1.2, "color": Color(0.66, 0.27, 0.19), "dust": Color(0.85, 0.55, 0.45), "pitch": 0.8},
	"concrete": {"density": 1200.0, "friction": 0.8, "bounce": 0.05, "toughness": 1.8, "bond": 1.8, "color": Color(0.66, 0.66, 0.64), "dust": Color(0.85, 0.84, 0.8), "pitch": 0.6},
	"steel": {"density": 2000.0, "friction": 0.45, "bounce": 0.1, "toughness": 3.5, "bond": 3.2, "color": Color(0.35, 0.45, 0.58), "dust": Color(0.6, 0.68, 0.78), "pitch": 1.4},
	"barrel": {"density": 300.0, "friction": 0.5, "bounce": 0.2, "toughness": 0.3, "bond": 0.5, "color": Color(0.9, 0.25, 0.18), "dust": Color(1.0, 0.6, 0.25), "pitch": 0.7},
	"rubber": {"density": 350.0, "friction": 0.9, "bounce": 0.55, "toughness": 0.8, "bond": 0.6, "color": Color(0.12, 0.12, 0.14), "dust": Color(0.3, 0.3, 0.32), "pitch": 0.5},
	"plastic": {"density": 300.0, "friction": 0.4, "bounce": 0.25, "toughness": 0.35, "bond": 0.5, "color": Color(0.25, 0.65, 0.75), "dust": Color(0.6, 0.85, 0.9), "pitch": 1.2},
}

static func get_mat(name: String) -> Dictionary:
	return TABLE.get(name, TABLE["wood"])

static func mass_for(name: String, size: Vector3) -> float:
	var volume: float = maxf(size.x * size.y * size.z, 0.001)
	return clampf(volume * float(get_mat(name)["density"]), 2.0, 250.0)

static func integrity_for(name: String, size: Vector3) -> float:
	var volume: float = maxf(size.x * size.y * size.z, 0.001)
	var thickness: float = minf(size.x, minf(size.y, size.z))
	var toughness: float = float(get_mat(name)["toughness"])
	return toughness * (0.4 + thickness) * (0.7 + sqrt(volume) * 2.0) * 100.0
