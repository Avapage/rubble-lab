extends RefCounted
## Pure impact scoring. No scene access, unit testable.
## Damage uses normal closing speed, reduced mass and contact area, so
## glancing hits are weak and thin pieces are fragile.

static func impact_damage(mass_a: float, mass_b: float, vel_a: Vector3, vel_b: Vector3, normal: Vector3, area: float, toughness: float) -> float:
	var n: Vector3 = normal.normalized()
	if n.length() < 0.5:
		n = Vector3.UP
	var vn: float = absf((vel_a - vel_b).dot(n))
	if vn < 1.2:
		return 0.0
	var mu: float = (mass_a * mass_b) / maxf(mass_a + mass_b, 0.01)
	var energy: float = 0.5 * mu * vn * vn
	var stress: float = energy / maxf(area, 0.02)
	return pow(stress, 0.65) * 0.13 / maxf(toughness, 0.05)

static func blast_damage(distance: float, radius: float, exposed_area: float, blocked: bool) -> float:
	if distance > radius:
		return 0.0
	var falloff: float = pow(1.0 - distance / radius, 2.0)
	var cover: float = 0.15 if blocked else 1.0
	return 340.0 * falloff * clampf(exposed_area, 0.2, 2.0) * cover

static func blast_delta_v(distance: float, radius: float, mass: float, blocked: bool) -> float:
	if distance > radius:
		return 0.0
	var falloff: float = pow(1.0 - distance / radius, 2.0)
	var cover: float = 0.15 if blocked else 1.0
	var cap: float = clampf(900.0 / maxf(mass, 1.0), 2.0, 12.0)
	return cap * falloff * cover
