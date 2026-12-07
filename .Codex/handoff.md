# Vijaykshetra handoff · 2026-12-07

## Game summary

Vijaykshetra is an original browser strategy game set in a fictional ancient Indian river valley, inspired by central India around Vidisha and Sanchi in the second century BCE. Its goal is readable fort-building, logistics, and unit orders in a world with sunlit stone, warm earth, and recognizable Indian terrain. Use Sanskrit-inspired place names and original assets.

The first browser scenario, The River Fort, lets players build and supply a fort through three waves. The Last Crossing is a 2.5D mission with a supply convoy, a bridge collapse, an alternate ford, and decisions about timber, grain, water, and porters. Jaladurga 3D is the Godot web take on the crossing. It supports tactical and ground cameras, cursor controls, touch controls, and offline play after the first online load. The campaign atlas has an India-inspired map, fictional locations, and 11 terrain previews.

## State

- Repo: https://github.com/blackhole8080-darkmatter/vijaykshetra
- Campaign atlas: https://blackhole8080-darkmatter.github.io/vijaykshetra/atlas.html
- Jaladurga 3D: https://blackhole8080-darkmatter.github.io/vijaykshetra/play3d/
- Atlas and visible garrison baseline: commit 1f1dacb.
- Step 1 adds an engineer crew and two selectable guard squads to the crossing. Engineers travel to the bridge before repairing it for two timber. A squad at the east ford post speeds up the ford crossing. The unguarded ford still works. Orders use on-screen controls and run during the existing 30 Hz simulation.
- Godot smoke test passed guarded ford, bridge repair, timeout, restart, and both camera modes. Live browser play and device performance require separate verification.

## Main files

- desktop/jaladurga.gd holds the Godot scene, mission, HUD, unit orders and smoke tests.
- atlas.js, atlas.html and atlas.css hold the campaign overview and region previews.
- crossing.js holds the older 2.5D resource and porter mechanics worth reusing as design references.
- play3d/index.pck is the exported Godot mission. The web shell and offline cache are alongside it.

## Upgrade order

1. Playable orders. Covered by the engineer and guard orders in the first upgrade.
2. Resource trade-offs. Give timber a second use at the ford and let coins pay for faster unloading. Test both routes with and without purchases so neither becomes a mandatory upgrade.
3. Campaign progression. Add one playable follow-up and carry a clear crossing outcome forward. Handle older saves, fresh starts, and offline reloads.
4. Tactical readability. Put selection and destination markers in the scene, show route and bridge state, and distinguish unit roles at tactical zoom. Check on a small screen.
5. Performance. Measure a representative scene with moving squads, carts, and buildings on a laptop and phone. Look at frame times and draw calls before choosing optimizations.

## Build and verification

Keep Godot 4.5.1 Compatibility mode for the web build. Run the project headless with -- --smoke-test. Export Web to a staging directory. If the loader and engine match the existing files, copy the new pack, update its byte count in play3d/index.html, and bump the service worker cache version. Verify online startup and a warmed-cache offline reload separately. Keep the 2.5D missions playable as their own scenarios.

Open design questions for later playtests include the timber prices, how much the fort's reserve should punish late orders, and which crossing outcome should affect the next mission.
