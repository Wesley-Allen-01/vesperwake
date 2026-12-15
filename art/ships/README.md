# VESPERWAKE ship art

All ship geometry and shaders are original procedural code (GDScript + Godot
shading language). No external models, textures, or fonts; no attribution needed.

| File | Contents |
| --- | --- |
| `../models.gd` | Entry point: `make_ship(kind)`, `animate_ship(ship, throttle, evolved, time)` |
| `mesh_kit.gd` | Loft/lathe/tube/blade mesh builders with auto-oriented winding |
| `materials.gd` | Cached shaders: ceramic hull, gold canopy, turbine, plume, bio, evo fin, core, tracery, MFD, glass |
| `player_ship.gd` | "Vesper" ivory swallow interceptor (10 u), articulated blades, unfolding alien fins |
| `enemy_ship.gd` | "Cuttle" biomechanical cuttlefish (8 u), vertex-animated arms and fin skirt |
| `boss_ship.gd` | "Reliquary" living cathedral (55 u), beating heart, stained-glass vanes |
| `cockpit.gd` | Camera-space cockpit: canopy bow, struts, glare shield, three MFDs |

Integration notes
- Nose -Z, up +Y. Meshes/materials are built once per kind and shared; per-ship
  variation uses `instance uniform`s (Forward+ only).
- Optional ship meta: `hurt` (0..1, enemy/boss flash), `unfurl` (0..1, boss reveal;
  otherwise it unfurls over 8 s from its first animate call).
- Cockpit and plumes/glows do not cast shadows. Each player, boss and cockpit
  carries one small OmniLight3D (no shadows).
- Emission is tuned for ACES tonemapping with glow on and a ~1.6 energy warm sun.

Measured on the M2 (Godot 4.8, Metal Forward+): template build player 33 ms,
enemy 13 ms, boss 20 ms, cockpit 10 ms; each further instance ~0.2-0.7 ms.
Triangles: player 28k, enemy 9.5k, boss 21k, cockpit 9k. Frame-time cost in
dense combat is not yet measured.
