# Living-World & 4-Biome Narrative Filler 3D Models (CC BY 4.0)

All 12 `.glb` models in this folder are original low-poly stylized Western dark-fantasy 3D assets created by the development team in Blender for **《长夜守望者 · THE LONG WATCH》** (2026 OSGJ) and released under **CC BY 4.0**:

| Asset | Purpose |
| --- | --- |
| `npc_friendly.glb` | 5 friendly quest-giving NPCs along valley roads (cloak tinted per character in Godot) |
| `watch_raven.glb` | 4 non-hostile Watch Ravens that take flight to reveal hidden caches |
| `valley_stag.glb` | 3 non-hostile Pale Valley Stags calmed by extinguishing lantern (`F`) & slow approach |
| `lantern_wisp.glb` | 3 Lantern Wisp Swarms attracted by lit lantern (`F`) to ignite dark roadside shrines |
| `frost_crystal_cluster.glb` | 4 daytime sword-breakable frost clusters & apprentice quest barriers |
| `vine_supply_crate.glb` | 2 daytime sword-breakable overgrown supply crates |
| `river_reef_platform.glb` | 4 jumpable 3-step river reef & ruin climb platforms |
| `giant_chain_anchor.glb` | Biome 0 open-space narrative filler (massive broken iron mooring anchors from the Giants' War) |
| `moss_thorn_outcrop.glb` | Biome 0/1 meadow moss rock & thorn clusters |
| `sandstone_quarry_arch.glb` | Biome 1 open-space sandstone quarry arches |
| `canal_village_ruin.glb` | Biome 2 open-space collapsed canal dwelling walls |
| `frost_cairn_chevaux.glb` | Biome 3 open-space watchman cairns & frost timber chevaux-de-frise |

The eleven wayside and wildlife models can be rebuilt with [the Blender source](../../../../tools/valley/sculpt_living.py). Stone and timber reuse the valley’s [existing scans](../../../../scripts/valley/look/ASSET_SOURCES.md) and [weathered planks](../../../../scripts/valley/crossings/ASSET_SOURCES.md). The arch, ruined house, outcrop, cairn and reef include simplified static contact meshes. The reef cache and the raven’s wings have separate pivots for gameplay.
