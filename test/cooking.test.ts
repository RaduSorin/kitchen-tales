import { describe, expect, it } from 'vitest'
import { ingredientsForStep } from '../src/lib/cooking'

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
