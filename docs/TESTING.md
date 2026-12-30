# TESTING

## Automated, headless

Run: godot --headless --path . -- --self-test

Covers damage model sanity, glancing-hit weakness, atomic save roundtrip,
corrupt-save recovery from backup, blueprint encode/decode roundtrip, and
live physics collapses: cannon versus brick wall, explosion versus crates
and barrels, wrecking ball versus tower, replay enter/scrub/exit restore.

Latest result is recorded in the release notes for each build.

## On the Xiaomi 14, fill in per build

- Date, build type shown in perf overlay (DEBUG or RELEASE):
- Renderer and physics engine shown in perf overlay:
- First break within 10 seconds of launch: pass or fail
- Gesture abuse for 2 minutes, misfires counted:
- 15 minute session, frame time at minute 1 and minute 15:
- Buttons clear of punch-hole, corners and back gesture:
- Save survives force-close and reopen:
- Debug build uninstalled before release build installed:
- Keystore backed up in two off-phone places (never write passwords here):
- Project zip restored to a new folder and run:
