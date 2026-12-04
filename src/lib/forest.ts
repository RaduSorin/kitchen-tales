/**
 * The stories background "Pădure de hârtie", shared numbers (the iOS app has the same ones in
 * ios/KitchenTales/Design/PaperForest.swift). Ridge heights are shares of the drawing's height.
 */
export type ForestLayer = { hill: string; tree: string; ridge: number[]; trees: number; treeHeight: number }

// The iOS ridges sit between 52% and 74% of the screen; here they are rescaled to the 26% band
// that starts at 50%, so both apps draw the same hills.
const band = (ys: number[]) => ys.map((y) => (y - 0.5) / 0.26)

export const FOREST_LAYERS: ForestLayer[] = [
  { hill: '#4b3a69', tree: '#57447a', ridge: band([0.56, 0.531, 0.549, 0.523, 0.543, 0.529, 0.554]), trees: 10, treeHeight: 36 },
  { hill: '#372a55', tree: '#2e2348', ridge: band([0.646, 0.614, 0.654, 0.609, 0.64, 0.629]), trees: 7, treeHeight: 32 },
  { hill: '#221a37', tree: '#1d1530', ridge: band([0.729, 0.717, 0.734, 0.72, 0.731]), trees: 7, treeHeight: 28 },
]
export const HOUSE_X = 0.72

/** The ridge height at x (both shares), on the same smooth curve as `ridgePath`. */
export function ridgeY(ridge: number[], x: number) {
  const step = 1 / (ridge.length - 1)
  const i = Math.min(Math.max(Math.floor(x / step), 0), ridge.length - 2)
  const t = Math.min(Math.max((x - i * step) / step, 0), 1)
  return ridge[i] + (ridge[i + 1] - ridge[i]) * t * t * (3 - 2 * t)
}

/** The hill as an SVG path: a smooth ridge, then down to the bottom of the drawing. */
export function ridgePath(ridge: number[], w: number, h: number) {
  const step = w / (ridge.length - 1)
  let d = `M0 ${h}L0 ${ridge[0] * h}`
  for (let i = 1; i < ridge.length; i++) {
    const x0 = (i - 1) * step, x1 = i * step
    d += `C${x0 + step / 2} ${ridge[i - 1] * h} ${x1 - step / 2} ${ridge[i] * h} ${x1} ${ridge[i] * h}`
  }
  return d + `L${w} ${h}Z`
}

/** Seeded random numbers, so the trees stand in the same places every time. */
function seeded(seed: number) {
  let s = seed % 2147483647 || 1
  return () => (s = (s * 16807) % 2147483647) / 2147483647
}

/** The fir trees of one layer as SVG paths, standing on its ridge. Wider screens get more trees. */
export function forestTrees(index: number, w: number, h: number) {
  const layer = FOREST_LAYERS[index]
  const rnd = seeded(0x7ee5 + index * 977)
  const count = Math.round(layer.trees * Math.max(1, w / 400))
  return Array.from({ length: count }, () => {
    const x = rnd() * w
    const th = layer.treeHeight * (0.7 + rnd() * 0.5)
    const base = ridgeY(layer.ridge, x / w) * h + 6 + rnd() * 4
    return `M${x} ${base - th}C${x + th * 0.28} ${base - th * 0.55} ${x + th * 0.34} ${base - th * 0.1} ${x + th * 0.3} ${base}` +
      `L${x - th * 0.3} ${base}C${x - th * 0.34} ${base - th * 0.1} ${x - th * 0.28} ${base - th * 0.55} ${x} ${base - th}Z`
  })
}
