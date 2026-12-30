# DECISIONS

One line each: choice, reason, date. Do not re-open without asking.

- Miniature diorama, flat colour, not photorealism: identity and Mobile renderer budget (2026-12-30).
- Sandbox first, contracts optional, no fail state in Sandbox (2026-12-30).
- Drag to aim with trajectory, tap for quick shots, explicit Destroy/Orbit/Build modes (2026-12-30).
- Points are score, core fun is never grind-locked (2026-12-30).
- Car is a rigid-body prop, not VehicleBody3D (2026-12-30).
- Fire is visual only in v1, no spread simulation (2026-12-30).
- Gravity 14 for miniature feel (2026-12-30).
- Export proven at Phase 0 before gameplay grows (2026-12-30).
- Safe area and DPI handled at runtime from DisplayServer, 24 dp minimum side margin (2026-12-30, Gemini Phase 0 suggestion adopted).
- Runtime diagnostic readout in perf overlay: build type, renderer, physics engine, DPI, safe rect (2026-12-30, Gemini suggestion adopted).
- Structures rotate at spawn so the front faces the cannon (2026-12-30, found by self-test).
- Procedural audio, no audio files: zero licence risk, tiny APK (2026-12-30).
- Visual direction option 1, high-craft realistic diorama (Gemini guide adopted 2026-12-30): golden-hour sun, tight shadows, sky gradient with fog, ACES, procedural PBR grain and normal maps, beveled block mesh, framed reflective glass, site props and fogged skyline, lighter HUD. Not gritty industrial realism.
