import { describe, expect, it } from 'vitest'
import { formatPicked, ingredientsForStep, parsePicked, shortIngredient, stepLines } from '../src/lib/cooking'

// The same cases are in ios/KitchenTalesTests/CookModeTests.swift.
const INGREDIENTS = [
  '10 g praf de copt', '300 g făină', '2 cepe mari', '100 g zahăr', '1 plic zahăr vanilat', '1 ou', 'sare și piper',
  '1 legătură mărar', '500 g piept de pui', '100 ml apă', '400 g pește', '2 roșii', 'Pentru sos:',
]

describe('ingredientsForStep', () => {
  it.each<[string, string[]]>([
    ['Se răstoarnă compoziția într-o tavă în care s-a pus hârtie de copt.', []],
    ['Blatul copt se lasă la răcit. Se coace la cuptor.', []],
    ['Se cerne făina și se amestecă cu praful de copt.', ['10 g praf de copt', '300 g făină']],
    ['Toacă ceapa și apasă butonul.', ['2 cepe mari']],
    ['Amestecă zahărul cu oul.', ['100 g zahăr', '1 ou']],
    ['Adaugă zahărul vanilat și piperul.', ['1 plic zahăr vanilat', 'sare și piper']],
    ['Pui totul peste mărar până nu mai e roșie.', ['1 legătură mărar']],
    ['Rumenește puiul în puțină apă.', ['500 g piept de pui', '100 ml apă']],
    ['Adaugă peștele și roșiile.', ['400 g pește', '2 roșii']],
  ])('%s', (step, expected) => {
    expect(ingredientsForStep(step, INGREDIENTS)).toEqual(expected)
  })
})

describe('ingredients picked by hand', () => {
  const step = 'Amestecă făina cu zahărul.'

  it('come instead of the ones found, and stay when an amount changes', () => {
    expect(stepLines(step, INGREDIENTS)).toEqual(['300 g făină', '100 g zahăr'])
    expect(stepLines(step, INGREDIENTS, ['1 ou'])).toEqual(['1 ou'])
    expect(stepLines(step, INGREDIENTS, [])).toEqual([])
    expect(stepLines(step, ['350 g făină', '100 g zahăr'], ['300 g făină', '2 roșii'])).toEqual(['350 g făină'])
  })

  it('are saved only when they differ from the text', () => {
    expect(formatPicked(step, INGREDIENTS)).toBe('')
    expect(formatPicked(step, INGREDIENTS, ['300 g făină', '100 g zahăr'])).toBe('')
    expect(parsePicked(formatPicked(step, INGREDIENTS, ['1 ou']))).toEqual(['1 ou'])
    expect(parsePicked(formatPicked(step, INGREDIENTS, []))).toEqual([])
    expect(parsePicked('')).toBeUndefined()
    expect(parsePicked('{oops')).toBeUndefined()
  })
})

it.each([
  ['10 g praf de copt', 'praf de copt'], ['un praf de sare', 'sare'], ['1 plic zahăr vanilat (8 g)', 'zahăr vanilat'],
  ['2 cepe mari, tocate', 'cepe mari'], ['3 căței de usturoi', 'usturoi'], ['sare și piper după gust', 'sare și piper'], ['1 ou', 'ou'],
])('shortIngredient %s', (line, name) => expect(shortIngredient(line)).toBe(name))
