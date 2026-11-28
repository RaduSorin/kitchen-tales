import { describe, expect, it } from 'vitest'
import { renameRow } from '../src/lib/merge'
import type { ShoppingItem } from '../src/lib/types'

const item = (id: string, text: string, recipeId?: string): ShoppingItem => ({ id, text, checked: false, recipeId })

describe('renaming a shopping row', () => {
  it('changes the words of a single line', () => {
    expect(renameRow([item('a', 'lapre')], ' 1 l lapte ')).toEqual({ update: item('a', '1 l lapte'), remove: [] })
  })
  it('does nothing when the words did not change', () => {
    expect(renameRow([item('a', 'lapte')], 'lapte')).toEqual({ update: undefined, remove: [] })
  })
  it('turns a merged row into one line: the first keeps its recipe, the others go', () => {
    const r = renameRow([item('a', '2 cepe', 'r1'), item('b', '1 ceapă', 'r2')], '4 cepe roșii')
    expect(r.update).toEqual(item('a', '4 cepe roșii', 'r1'))
    expect(r.remove.map((s) => s.id)).toEqual(['b'])
  })
  it('an empty text deletes the row', () => {
    const xs = [item('a', 'sare'), item('b', 'sare după gust')]
    expect(renameRow(xs, '   ')).toEqual({ remove: xs })
  })
})
