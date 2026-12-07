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
