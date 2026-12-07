# Vijaykshetra · Unity starter

Vijaykshetra is an original fort-building and logistics strategy game set in a fictional ancient Indian valley inspired by Vidisha and Sanchi around the second century BCE. Build a fort, keep its water and grain flowing, and direct crews and formations across terrain that changes your choices. Aim for a readable full-map tactical view, sunlit architecture, an optional ground camera, and single-player browser play with an eventual offline option.

## Open in Unity

1. Unzip the folder and add it as a project in Unity Hub. The project is configured for the Unity 6.0 editor line.
2. Open it, then choose **Vijaykshetra → Create or Open Jaladurga Scene**.
3. Press Play. Dispatch the cart, repair the bridge after it collapses, or take the slower ford. Restart to compare routes. The preview uses placeholder geometry.

## For the AI developer

- The source of truth for the existing mission, atlas and visual direction is https://github.com/blackhole8080-darkmatter/vijaykshetra. Read desktop/jaladurga.gd and .Codex/handoff.md first.
- Assets/Scripts/Crossing.cs is engine-independent C#. It advances in integer steps at 30 Hz and owns the cart, water timer, bridge, repair, route and outcome.
- Assets/Scripts/CrossingPreview.cs draws the graybox and offers temporary mission controls. The editor menu saves an editable scene at Assets/Jaladurga.unity.
- First bring across the selectable engineers and guard squads, then match the original cameras and art. After that, build the resource trade-offs and atlas progression. Keep UI and art independent of mission state.
- Verify editor import and Play Mode, then build and test in a browser. Offline support requires its own caching work and a real offline replay test. This package is a port starter, with editor and browser execution still unverified.
