# TUNING

Every feel number, where it lives, and what it does. Tune on the phone.

| Value | Where | Current | Effect |
| --- | --- | --- | --- |
| Gravity | project.godot | 14.0 | Miniature fall speed, real 9.8 feels floaty |
| Damage coefficient | scripts/damage.gd | 0.13 | Direct cannon hit breaks one brick, cracks neighbours |
| Splash damage | scripts/main.gd | 0.5 of hit | Neighbour crack radius through link graph |
| Blast base damage | scripts/damage.gd | 340 | Bomb clears about a third of the crate stack |
| Blast radius | scripts/main.gd | 4.2 m | Bomb and barrel chain reach |
| Cannon ball | scripts/main.gd | 60 kg, 13 to 30 m/s | Drag power range |
| Wrecking ball | scripts/main.gd | 420 kg, 6 m chain | Damage multiplier 4.5 on overlap |
| Support budget | scripts/main.gd | cost 2.0 | Sideways 1.25, hanging 2.6, divided by bond |
| Delayed failure | scripts/main.gd | 0.1 to 0.35 s | Tower leans and groans before it goes |
| Hit-stop | scripts/main.gd | 55 ms | Heavy impacts only |
| Auto slow motion | scripts/main.gd | 0.35 for 0.8 s | Triggers past 45 percent destroyed |
| Camera | scripts/main.gd | dist 13 to 24 by height | Structure always framed |
| Body cap | scripts/main.gd | 150 awake | Oldest resting debris removed with dust |
