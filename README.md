# RUBBLE LAB

Miniature demolition sandbox for Android. Aim, break the weak point, watch the
collapse, rebuild instantly. Sandbox has no timers and no fail state. Contracts
are optional. Builder blueprints share as text codes.

## Build environment, pinned

- Godot 4.8 stable, GDScript only, no C#. Do not upgrade mid-phase.
- Renderer: Mobile. Physics: Jolt, 60 Hz, gravity 14 for miniature feel.
- Target: Android arm64-v8a. Xiaomi 14 is the ceiling, Snapdragon 7-series
  class is the floor. Quality tiers and dynamic resolution cover the gap.
- No permissions, no accounts, no ads, no data collection. Works offline.

## Run and test

Open the project in Godot 4.8 and run. Desktop keys: 1/2/3 tools, R reset,
Space slow motion, Tab stress view, F perf overlay, mouse wheel zoom,
mouse drag emulates touch.

Headless self-test:

    godot --headless --path . -- --self-test

It verifies the damage model, save corruption recovery, blueprint roundtrip,
and live collapses for wall, crates and tower. Exit code 0 means pass.

## Export

Phase 0 rule: export is proven before gameplay grows. Debug APK first, then
signed release APK. Uninstall the debug build before installing the release
build, Android rejects a signature change on the same package name.
The release keystore lives outside this repository, backed up in two places
that are not the phone. Never commit it, and check export_presets.cfg for
plaintext passwords before any commit.
