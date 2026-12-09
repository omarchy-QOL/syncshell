import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const model = vm.createContext({});
vm.runInContext(readFileSync(new URL(
  "../hosts/illogical-impulse/models/PanelModel.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\n/, ""), model);

const gap = 8, padding = 8;
// IllogicalPanel passes twice the transparent room each window keeps around its card.
const overlap = 12;
const main = { width: 400, height: 600 };
const side = (width, height) => ({ width, height, offset: 0, visible: true });
const bar = { x: 1800, y: 0, width: 40, height: 40 };

test("the side card touches the main pane on its right", () => {
  const g = model.geometry(1920, 1080, { x: 100, y: 0, width: 40, height: 40 }, main, side(360, 400), "top", gap, padding, overlap);
  assert.equal(g.stacked, false);
  assert.equal(g.side.x, g.main.x + g.main.width - overlap);
});

test("without room on the right the side card touches the main pane on its left", () => {
  const g = model.geometry(1920, 1080, bar, main, side(360, 400), "top", gap, padding, overlap);
  assert.equal(g.stacked, false);
  assert.equal(g.side.x + g.side.width - overlap, g.main.x);
});

test("stacked panes touch, below a top bar and above a bottom bar", () => {
  const narrow = { x: 0, y: 0, width: 40, height: 40 };
  const top = model.geometry(500, 1080, narrow, main, side(360, 400), "top", gap, padding, overlap);
  assert.equal(top.stacked, true);
  assert.equal(top.side.y, top.main.y + top.main.height - overlap);
  assert.ok(top.side.y + top.side.height <= 1080 - padding);
  const bottom = model.geometry(500, 1080, { x: 0, y: 1040, width: 40, height: 40 }, main, side(360, 400), "bottom", gap, padding, overlap);
  assert.equal(bottom.stacked, true);
  assert.equal(bottom.side.y + bottom.side.height - overlap, bottom.main.y);
  assert.ok(bottom.side.y >= padding);
});

test("without an overlap the windows themselves touch", () => {
  const g = model.geometry(1920, 1080, { x: 100, y: 0, width: 40, height: 40 }, main, side(360, 400), "top", gap, padding);
  assert.equal(g.side.x, g.main.x + g.main.width);
});

test("the bar gap stays", () => {
  const g = model.geometry(1920, 1080, { x: 100, y: 0, width: 40, height: 40 }, main, side(360, 400), "top", gap, padding, overlap);
  assert.equal(g.main.y, 40 + gap);
});
