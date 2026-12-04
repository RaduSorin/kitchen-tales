import { describe, expect, it } from 'vitest'
import { FOREST_LAYERS, forestTrees, ridgePath, ridgeY } from './forest'

describe('paper forest', () => {
  it('keeps every ridge inside the drawing, far hills higher', () => {
    for (const layer of FOREST_LAYERS) {
      for (const y of layer.ridge) {
        expect(y).toBeGreaterThan(0)
        expect(y).toBeLessThan(1)
      }
    }
    const avg = FOREST_LAYERS.map((l) => l.ridge.reduce((a, b) => a + b, 0) / l.ridge.length)
    expect([...avg].sort((a, b) => a - b)).toEqual(avg)
  })
  it('follows the ridge points at both ends', () => {
    const r = FOREST_LAYERS[1].ridge
    expect(ridgeY(r, 0)).toBeCloseTo(r[0])
    expect(ridgeY(r, 1)).toBeCloseTo(r[r.length - 1])
  })
  it('draws the same trees every time, more on wide screens', () => {
    expect(forestTrees(0, 400, 260)).toEqual(forestTrees(0, 400, 260))
    expect(forestTrees(0, 1200, 260).length).toBeGreaterThan(forestTrees(0, 400, 260).length)
    expect(ridgePath(FOREST_LAYERS[2].ridge, 400, 260)).toMatch(/^M0 260L0 .*Z$/)
  })
})
