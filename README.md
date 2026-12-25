# Vijaykshetra · The River Fort

An original browser strategy prototype. Build a river fort and keep it supplied through three waves.

## Play

Open the [GitHub Pages build](https://blackhole8080-darkmatter.github.io/vijaykshetra/) or open `index.html`.
Choose a building and an empty land tile. Add towers, farms, and wells before starting the siege.
Walls reroute attackers and can also block your keep's supply routes. Rotate the view or lower walls visually to inspect the map.

## Kosika route checks

The game uses an isometric canvas and runs locally in the browser. The independent Kosika workflow checks the exported starting layout and has fixtures for blocked and restored supply routes.

    node export-map.js > map.json
    kosika test fort-check.kos
    kosika run fort-check.kos --workflow check_routes --input map.json

## The Last Crossing

The second mission adds a rotatable 2.5D map, engineer and guard orders, a fort checkpoint, and a convoy with two routes. Open [The Last Crossing](https://blackhole8080-darkmatter.github.io/vijaykshetra/crossing.html) from the mission link in River Fort. You can reopen the bridge with the engineer or switch the convoy to the ford while it is en route.

The Kosika fixtures verify that the ford keeps the fort reachable after the bridge closes, and that closing both crossings isolates the fort.

### Jaladurga economy update

The Last Crossing is now set in a fictional ancient Indian river valley, with central India in the late centuries BCE as the visual reference. Jaladurga is an invented setting. The fort and gameplay are stylized.

Restock the fort with at least 12 water and 10 grain by the end of unloading. Hire porters for three coins to unload faster. Carpenters spend two timber and two turns repairing the bridge, and the ford slows the ox cart. A barricade costs one timber.

## Jaladurga 3D on the web

Open [Jaladurga 3D](https://blackhole8080-darkmatter.github.io/vijaykshetra/play3d/) online and wait for the scene to load before going offline. Use the same browser and link for offline play. The browser can clear downloaded site data.

The web build uses Godot 4.5.1 in single-threaded Compatibility mode. With the matching export templates installed, run:

    godot --headless --path desktop --export-release Web ../play3d/index.html

## The open valley

Open [the valley](https://blackhole8080-darkmatter.github.io/vijaykshetra/valley/) with a keyboard and mouse. Walk, ride a horse, an elephant or a unicorn, fight with a sword or a matchlock, and press Tab to command your company from above. Free three camps, then hold the fort against one last march. From the command view you can also build walls, gates, watchtowers, farms and barracks (keys 1 to 5); raiders come for them, and break walls that shut them out. It uses the same Godot 4.5.1 engine files as `play3d/`, so it adds about 2.5 MB.

Kosika makes the world. The `.kos` programs in [kosika/](kosika/) describe the people's movements, the animals and trees, and the plan of the valley, and check them. To make the files again you need Node, the kosika repository beside this one (or named in `KOSIKA`) and its built engine:

    cd kosika && npm ci
    KOSIKA_NATIVE=/path/to/kosika-native node build.mjs

Check the rules, then export (the byte count in `valley/index.html` must match the new pack):

    godot --headless --path desktop res://valley/valley.tscn -- --self-test
    godot --headless --path desktop --export-release "Valley Web" /tmp/valley/index.html
    cp /tmp/valley/index.pck valley/valley.pck

## Unity development

The Unity 6 starter lives in [unity/](unity/). Open that folder as a project
in Unity Hub, then choose **Vijaykshetra → Create or Open Jaladurga Scene**.
The [Unity handoff](unity/README.md) explains the crossing simulation,
editor setup, and porting work still ahead. The Godot and browser builds
provide the gameplay and art reference during the port.
