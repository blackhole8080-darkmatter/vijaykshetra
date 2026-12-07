const { newGame, terrain, SIZE, KEEP } = require("./game.js");

const game = newGame();
const blocked = [];
const farms = [];
const wells = [];
game.tiles.forEach((row, y) => row.forEach((tile, x) => {
  const index = y * SIZE + x;
  if (terrain(x, y) === "river" || tile?.kind === "wall") blocked.push(index);
  if (tile?.kind === "farm") farms.push(index);
  if (tile?.kind === "well") wells.push(index);
}));

console.log(JSON.stringify({
  map: { width: SIZE, height: SIZE, keep: KEEP[1] * SIZE + KEEP[0], blocked, farms, wells },
}));
