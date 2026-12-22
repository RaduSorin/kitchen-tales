import { describe, expect, it } from 'vitest'
import { formatLinks, markedLines, markedTools, parseLinks, recipeMarks, withLink, wordsIn, type StepLink } from '../src/lib/cooking'

// The same cases are in ios/KitchenTalesTests/CookModeTests.swift.
const INGREDIENTS = [
  '10 g praf de copt', '300 g făină', '2 cepe mari', '100 g zahăr', '1 plic zahăr vanilat', '1 ou', 'sare și piper',
  '1 legătură mărar', '500 g piept de pui', '100 ml apă', '400 g pește', '2 roșii', 'Pentru sos:',
]

/** Each mark of one step as "text → lines". */
const marked = (step: string, ingredients: string[], links?: StepLink[]) =>
  recipeMarks([step], ingredients, [links])[0].map((m) => [step.slice(m.start, m.end), ...m.lines])

describe('ingredients a step names', () => {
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
    expect(markedLines(recipeMarks([step], INGREDIENTS)[0], INGREDIENTS)).toEqual(expected)
  })
})

describe('marks in the text', () => {
  it('cover the whole name', () => {
    expect(marked('Pune zahărul și coaja de lămâie în bol.', ['100 g zahăr', 'coaja unei lămâi'])).toEqual([['zahărul', '100 g zahăr'], ['coaja de lămâie', 'coaja unei lămâi']])
    expect(marked('Adaugă Praful de copt, gem de prune și zahăr vanilat.', ['10 g praf de copt', 'gem de prune', '100 g zahăr', '1 plic zahăr vanilat']))
      .toEqual([['Praful de copt', '10 g praf de copt'], ['gem de prune', 'gem de prune'], ['zahăr vanilat', '1 plic zahăr vanilat']])
    expect(marked('Unge pes\u0327tele cu ulei.', ['400 g pește', 'ulei'])).toEqual([['pes\u0327tele', '400 g pește'], ['ulei', 'ulei']])
  })

  it('give "toate celelalte ingrediente" what no other step names', () => {
    const ingredients = ['100 g zahăr', '500 g făină', '1 ou', 'Pentru umplutură:', 'gem de prune']
    const steps = ['Pune zahărul în bol.', 'Adaugă toate celelalte ingrediente.', 'Umple cu gem.']
    expect(recipeMarks(steps, ingredients).map((m) => markedLines(m, ingredients))).toEqual([['100 g zahăr'], ['500 g făină', '1 ou'], ['gem de prune']])
    expect(markedLines(recipeMarks(['Amestecă toate ingredientele.', 'Umple cu gem.'], ingredients)[0], ingredients)).toEqual(['100 g zahăr', '500 g făină', '1 ou'])
    expect(marked('Amestecă toate ingredientele uscate.', ingredients)).toEqual([])
  })
})

describe('appliances a step needs', () => {
  it.each<[string, string[]]>([
    ['Selectează funcția Aluat, 5 minute 30 secunde.', ['Thermomix']],
    ['Mărunțește 10 secunde / viteză 10.', ['Thermomix']],
    ['Selectam Aluat /3 min.', ['Thermomix']],
    ['Pune aluatul în bolul Thermomix, apoi coace-l la cuptor.', ['cuptor', 'Thermomix']],
    ['Întinde aluatul pe hârtie de copt.', []],
    ['Bate albușurile cu mixerul, viteza 2.', []],
    ['Scoate tava din cuptor și lasă la răcit.', []],
    ['Încălzește la cuptorul cu microunde.', []],
  ])('%s', (step, tools) => expect(markedTools(recipeMarks([step], INGREDIENTS)[0])).toEqual(tools))

  it('can be corrected by hand', () => {
    const step = 'Coace la cuptor.'
    expect(marked(step, INGREDIENTS, [{ word: 'cuptor', lines: [] }])).toEqual([])
    expect(marked(step, INGREDIENTS, [{ word: 'Coace', lines: ['Thermomix'] }])[0]).toEqual(['Coace', 'Thermomix'])
  })
})

describe('words linked by hand', () => {
  const step = 'Amestecă făina cu zahărul, apoi întinde aluatul.'

  it('win over the ones found, and stay when an amount changes', () => {
    expect(marked(step, INGREDIENTS, [{ word: 'zahărul', lines: ['1 plic zahăr vanilat'] }])).toEqual([['făina', '300 g făină'], ['zahărul', '1 plic zahăr vanilat']])
    expect(marked(step, INGREDIENTS, [{ word: 'zahărul', lines: [] }])).toEqual([['făina', '300 g făină']])
    expect(marked(step, INGREDIENTS, [{ word: 'aluatul', lines: ['1 ou'] }]).at(-1)).toEqual(['aluatul', '1 ou'])
    expect(marked(step, ['350 g făină'], [{ word: 'aluatul', lines: ['300 g făină'] }]).at(-1)).toEqual(['aluatul', '350 g făină'])
    // The linked ingredient is gone: the text decides again.
    expect(marked(step, ['100 g zahăr'], [{ word: 'zahărul', lines: ['2 roșii'] }])).toEqual([['zahărul', '100 g zahăr']])
  })

  it('hold one link a word, and only while the step says it', () => {
    const links = withLink(withLink(undefined, 'aluatul', ['1 ou']), 'Aluatul', [])
    expect(links).toEqual([{ word: 'Aluatul', lines: [] }])
    expect(parseLinks(formatLinks(step, links))).toEqual(links)
    expect(formatLinks('Coace 10 minute.', links)).toBe('')
    expect(formatLinks(step)).toBe('')
    for (const bad of ['', '{oops', '["1 ou"]', '[]']) expect(parseLinks(bad)).toBeUndefined()
  })

  it('come from a selection grown to whole words', () => {
    expect(wordsIn('Pune aluatul la rece', 7, 10)).toEqual({ start: 5, end: 12 })
    expect(wordsIn('Pune aluatul la rece', 4, 5)).toBeUndefined()
    expect(wordsIn('unu\ndoi', 0, 7)).toBeUndefined()
  })
})
