// Helpers for the step-by-step cooking mode.
import { isHeading, parseQuantity } from './scale'

const norm = (s: string) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase()

const WORD_NUMBERS: Record<string, number> = {
  o: 1, un: 1, una: 1, doua: 2, doi: 2, trei: 3, patru: 4, cinci: 5, sase: 6, sapte: 7, opt: 8, noua: 9, zece: 10,
  cincisprezece: 15, douazeci: 20, treizeci: 30, patruzeci: 40,
}
const UNIT_SECONDS: [RegExp, number][] = [
  [/^(?:ore|ora|h)$/, 3600],
  [/^(?:minute|minut|min)$/, 60],
  [/^(?:secunde|secunda|sec|s)$/, 1],
]

// "10 minute", "5-7 min", "o oră", "1 oră și 30 de minute", "2,5 ore", "jumătate de oră"
const DURATION = /(\d+(?:[.,]\d+)?|[a-z]+)(?:\s*(?:-|–|sau)\s*(\d+(?:[.,]\d+)?))?\s*(?:de\s+)?(ore|ora|h|minute|minut|min|secunde|secunda|sec)\b/g

/** Total seconds of the durations mentioned in a step, or 0 if none. Ranges use the upper bound. */
export function detectDuration(text: string): number {
  const t = norm(text)
  if (/jumatate de ora/.test(t)) return 1800
  let total = 0
  for (const m of t.matchAll(DURATION)) {
    const raw = m[2] ?? m[1]
    const n = /\d/.test(raw) ? parseFloat(raw.replace(',', '.')) : WORD_NUMBERS[raw]
    if (!n) continue
    const unit = UNIT_SECONDS.find(([re]) => re.test(m[3]))?.[1] ?? 60
    total += n * unit
  }
  return Math.round(total)
}

// ---- which ingredients a step is about ----

/** Amounts, containers and sizes: never what an ingredient is called. */
const STOP = new Set(('de cu si la din pentru sau al ale in mare mari mic mica mici mediu medie medii proaspat proaspata proaspete tocat tocata tocate ' +
  'ras rasa copt copti coapta coapte dupa gust buc bucati bucata g gr kg ml l lg lgt lingura linguri lingurita lingurite cana cani pahar pahare ' +
  'praf varf mana catel catei felie felii pachet plic plicuri legatura legaturi buchet conserva conserve cutie borcan litru litri ' +
  'fir fire frunza frunze foaie foie cub cuburi cubulete rondele radacina suc zeama esenta extract aprox circa cca').split(' '))

/** Cuts and shapes: the step may name them or what they are made of ("piept de pui": pieptul, puiul). */
const PIECES = new Set(['piept', 'pulp', 'file', 'fileur', 'muschi', 'cotlet', 'carn', 'fulg'])

// One key for all the forms of words whose endings do not simply come off.
const FORMS: [RegExp, string][] = [
  [/^ou(l|lui|a|ale|alor)?$/, 'ou'], [/^(mar|marul|mere|merele|merelor)$/, 'mar'], [/^(para|pere|perele|perelor)$/, 'para'],
  [/^(ardei|ulei|usturoi)(i|ul|ului|le|lor|uri)?$/, '$1'], [/^verz(e|ei|ele)$/, 'varz'], [/^vinete(le|i)?$/, 'vanat'],
  [/^dovlece(l|lul|i|ii|ilor)$/, 'dovlecel'],
]
const ENDINGS = ['urilor', 'urile', 'ului', 'elor', 'ilor', 'uri', 'lor', 'ul', 'le', 'ua', 'ea', 'a', 'e', 'i', 'o', 'u']

/** All forms of a noun land on one key: "ceapă", "cepe" and "cepele" on "cep". */
function wordKey(w: string) {
  const form = FORMS.find(([re]) => re.test(w))
  if (form) return w.replace(form[0], form[1])
  for (let cut = true; cut;) {
    const e = ENDINGS.find((x) => w.endsWith(x) && w.length - x.length >= 3)
    cut = !!e
    if (e) w = w.slice(0, -e.length)
  }
  // "apă" and "ape" are too short for the rule above.
  if (w.length === 3 && /[ae]$/.test(w)) w = w.slice(0, -1)
  return w.replace(/ea/g, 'e').replace(/oa/g, 'o')
}

type Token = { word: string; start: number; end: number }

/** Text without diacritics and capitals, with where each of its characters sits in the original. */
function plainText(text: string) {
  const at: number[] = []
  let plain = '', i = 0
  for (const ch of text) {
    const n = norm(ch)
    for (let k = 0; k < n.length; k++) at.push(i)
    plain += n
    i += ch.length
  }
  at.push(text.length)
  return { plain, at }
}

// "Praf de copt" is one word, so the "copt" of "hârtie de copt" is not baking powder.
const TOKEN = /\bpraf(?:ul|ului|uri)? de copt\b|\b(?:hartie|hartia|hartiei|foaie|foaia|tava|tavi) de copt\b|[a-z]+/g

function tokens(text: string): Token[] {
  const { plain, at } = plainText(text)
  return [...plain.matchAll(TOKEN)].flatMap((m) => {
    const start = at[m.index], end = at[m.index + m[0].length]
    let word = m[0]
    if (word.endsWith(' de copt')) {
      if (!word.startsWith('praf')) return []
      word = 'prafdecopt'
    } else if (word === 'peste' && /^pe[șş]te$/i.test(text.slice(start, end).normalize('NFC'))) word = 'pestele'
    return [{ word, start, end }]
  })
}

/** In a step, "peste" is not "pește", "pui" (you put) is not a chicken and "nu mai e roșie" is not a tomato. */
const otherMeaning = (w: string, before = '') =>
  w === 'peste' || (w === 'pui' && !/^(de|cu)$/.test(before)) || (w === 'rosie' && before !== 'o')

const canName = (w: string) => w.length >= 2 && !STOP.has(w)

/** The words of an ingredient line that can name it, as keys. */
const nameKeys = (text: string) => tokens(text).filter((t) => canName(t.word)).map((t) => wordKey(t.word))

type Name = { heads: string[]; detail?: string }

/** What an ingredient line is called: "1 plic zahăr vanilat" → zahăr, with the detail vanilat. */
function ingredientNames(line: string): Name[] {
  if (isHeading(line)) return []
  const amount = parseQuantity(line)
  const text = (amount?.rest ?? line).replace(/\(.*?\)/g, ' ')
  // "sare și piper", "sare, piper" name two things; after an amount the rest only describes ("2 cepe, tăiate").
  const parts = amount ? text.split(',')[0].split(/\ssau\s/i) : text.split(/,|\/|\s(?:și|şi|si|sau)\s/i)
  return parts.map((p) => nameKeys(p)).filter((k) => k.length).map(([head, next]) =>
    PIECES.has(head) && next ? { heads: [head, next] } : { heads: [head], detail: next })
}

/**
 * A word (or a few) of a step tied by hand to ingredient lines or appliances; no lines: it stands for nothing.
 * It holds wherever the step says the word, so it survives editing the rest of the text.
 */
export type StepLink = { word: string; lines: string[] }
/** A piece of a step's text that stands for these ingredient lines. */
export type StepMark = { start: number; end: number; lines: string[] }

/** Small words inside a name: "coaja de lămâie" is one mark when the line is "coaja unei lămâi". */
const JOINERS = new Set(['de', 'cu', 'din', 'la', 'unei', 'unui'])

/** The ingredients a step names by word. */
function namedMarks(step: string, ingredients: string[], names: Name[][], keys: Set<string>[]): StepMark[] {
  const all = tokens(step)
  const words = all.flatMap((t, i) => canName(t.word) && !otherMeaning(t.word, all[i - 1]?.word) ? [{ i, key: wordKey(t.word) }] : [])
  const marks: StepMark[] = []
  let covered = -1
  words.forEach(({ i, key }, at) => {
    if (i <= covered) return
    const hits = names.flatMap((xs, line) => xs.filter((n) => n.heads.includes(key)).map((n) => ({ line, detail: n.detail })))
    // With both "zahăr" and "zahăr vanilat" on the list, each mention goes to the one it names.
    const exact = hits.filter((x) => x.detail && x.detail === words[at + 1]?.key)
    const bare = hits.filter((x) => !x.detail)
    const found = new Set((exact.length ? exact : bare.length ? bare : hits).map((x) => x.line))
    if (!found.size) return
    // The mark takes in the rest of the name, when it follows without a comma.
    let last = i
    for (let k = i + 1; k < all.length && /^\s+$/.test(step.slice(all[k - 1].end, all[k].start)); k++) {
      const next = wordKey(all[k].word)
      if ([...found].some((line) => keys[line].has(next))) last = k
      else if (!JOINERS.has(all[k].word)) break
    }
    covered = last
    marks.push({ start: all[i].start, end: all[last].end, lines: ingredients.filter((_, k) => found.has(k)) })
  })
  return marks
}

// "Toate celelalte ingrediente": what no step names; "toate ingredientele": also what earlier steps name.
const REST = /\b(?:toate\s+)?(?:restul|celelalte)\s+(?:de\s+)?ingredient(?:e|ele|elor)\b|\bingredientele\s+ramase\b/g
const EVERY = /\btoate\s+ingredientele\b(?!\s+(?:pentru|din|de|uscate|lichide|umede|solide)\b)/g

/** Where a step says the word, in any capitals and with or without diacritics. */
function placesOf(word: string, step: string) {
  const { plain, at } = plainText(step)
  const w = norm(word)
  const places: { start: number; end: number }[] = []
  const letter = /[a-z0-9]/
  for (let k = w ? plain.indexOf(w) : -1; k >= 0; k = plain.indexOf(w, k + w.length)) {
    if (letter.test(plain[k - 1] ?? '') || letter.test(plain[k + w.length] ?? '')) continue
    places.push({ start: at[k], end: at[k + w.length] })
  }
  return places
}

/** What a line is called, without its amount: the key that survives "300 g făină" → "350 g făină". */
const lineName = (line: string) => nameKeys((parseQuantity(line)?.rest ?? line).replace(/\(.*?\)/g, ' ')).join(' ')

/** The linked lines that the recipe still has, also when their amount changed since. */
function currentLines(linked: string[], ingredients: string[]) {
  const moved = new Set(linked.filter((x) => !ingredients.includes(x)).map(lineName).filter(Boolean))
  return ingredients.filter((line) => linked.includes(line) || moved.has(lineName(line)))
}

const overlaps = (a: { start: number; end: number }, b: { start: number; end: number }) => a.start < b.end && b.start < a.end

/** The marks of every step: words linked by hand first, then the ingredients found in the text. */
export function recipeMarks(steps: string[], ingredients: string[], links: (StepLink[] | undefined)[] = []): StepMark[][] {
  const names = ingredients.map(ingredientNames)
  const keys = ingredients.map((x) => new Set(isHeading(x) ? [] : nameKeys(x)))
  const byHand = steps.map((step, i) => {
    const marks: StepMark[] = []
    // The newest link wins where two overlap.
    for (const link of [...(links[i] ?? [])].reverse()) {
      const lines = currentLines(link.lines, [...ingredients, ...STEP_TOOLS])
      // Its ingredient left the recipe: back to what the text says.
      if (link.lines.length && !lines.length) continue
      for (const p of placesOf(link.word, step)) if (!marks.some((m) => overlaps(m, p))) marks.push({ ...p, lines })
    }
    return marks
  })
  const free = (i: number, found: StepMark[]) => found.filter((m) => !byHand[i].some((x) => overlaps(x, m)))
  const named = steps.map((step, i) => [...byHand[i], ...free(i, namedMarks(step, ingredients, names, keys))])
  return steps.map((step, i) => {
    const { plain, at } = plainText(step)
    const whole = (re: RegExp, others: StepMark[][]) => {
      const taken = new Set(others.flat().flatMap((m) => m.lines))
      const lines = ingredients.filter((x) => !isHeading(x) && !taken.has(x))
      return lines.length ? [...plain.matchAll(re)].map((m) => ({ start: at[m.index], end: at[m.index + m[0].length], lines })) : []
    }
    const tools = free(i, toolMarks(step)).filter((m) => !named[i].some((x) => overlaps(x, m)))
    const groups = free(i, [...whole(REST, named), ...whole(EVERY, named.slice(i + 1))])
    return [...named[i], ...tools, ...groups].filter((m) => m.lines.length).sort((a, b) => a.start - b.start)
  })
}

/** Appliances a step can need: linked like an ingredient, by these names. */
export const STEP_TOOLS = ['cuptor', 'Thermomix']

// "Selectează funcția Aluat", "10 sec./viteză 10" and "Varoma" are only said of a Thermomix.
const THERMOMIX = /\bthermomix\w*|\btm ?[567]\b|\bvaroma\b|\b(?:functi[ae]|modul|programul|butonul)\s+(?:de\s+)?aluat\b|\bselect\w*\s+aluat\b|\baluat\s*\/\s*\d+/g
const SPEED = /\bvitez[ae]\s+\d+(?:[.,]\d+)?/g
const OVEN = /\bcuptor(?:ul|ului)?\b(?!\s+cu\s+microunde)/g

/** The appliances a step's words stand for. */
function toolMarks(step: string): StepMark[] {
  const { plain, at } = plainText(step)
  const marks = (re: RegExp, tool: string, skip?: RegExp) => [...plain.matchAll(re)]
    .filter((m) => !skip?.test(plain.slice(0, m.index)))
    .map((m) => ({ start: at[m.index], end: at[m.index + m[0].length], lines: [tool] }))
  // A hand mixer has numbered speeds too.
  const speed = /\bmixer/.test(plain) ? [] : marks(SPEED, 'Thermomix')
  // "Scoate din cuptor" no longer needs it.
  return [...marks(THERMOMIX, 'Thermomix'), ...speed, ...marks(OVEN, 'cuptor', /\bdin\s+$/)]
}

/** The ingredient lines a step needs, in the recipe's order. */
export const markedLines = (marks: StepMark[], ingredients: string[]) =>
  ingredients.filter((x) => marks.some((m) => m.lines.includes(x)))

/** The appliances a step needs. */
export const markedTools = (marks: StepMark[]) => STEP_TOOLS.filter((x) => marks.some((m) => m.lines.includes(x)))

/** Ties a word of a step to these lines, in place of what it was tied to. */
export const withLink = (links: StepLink[] | undefined, word: string, lines: string[]): StepLink[] =>
  [...(links ?? []).filter((x) => norm(x.word) !== norm(word)), { word, lines }]

/** One entry of Recipe.stepIngredients: '' = all found from the text, else a JSON list of links. */
export function parseLinks(entry?: string): StepLink[] | undefined {
  if (!entry) return undefined
  try {
    const xs: unknown = JSON.parse(entry)
    if (!Array.isArray(xs)) return undefined
    const links = xs.filter((x): x is StepLink => typeof x?.word === 'string' && Array.isArray(x.lines) && x.lines.every((l: unknown) => typeof l === 'string'))
    return links.length ? links : undefined
  } catch { return undefined }
}

/** The entry to save: only the links whose word the step still says. */
export function formatLinks(step: string, links?: StepLink[]) {
  const kept = (links ?? []).filter((x) => placesOf(x.word, step).length)
  return kept.length ? JSON.stringify(kept.map(({ word, lines }) => ({ word, lines }))) : ''
}

/** The whole words a selection touches, or nothing when it isn't a short piece of one line. */
export function wordsIn(text: string, start: number, end: number) {
  const word = /[\p{L}\p{M}\p{N}]/u
  while (start < end && !word.test(text[start])) start++
  while (end > start && !word.test(text[end - 1])) end--
  if (start === end) return undefined
  while (start > 0 && word.test(text[start - 1])) start--
  while (end < text.length && word.test(text[end])) end++
  return end - start > 60 || text.slice(start, end).includes('\n') ? undefined : { start, end }
}

/** A phrase like "toate celelalte ingrediente" can stand for several lines; a plain word stands for one. */
export const standsForMany = (word: string) => /ingredient/.test(norm(word))

export function formatClock(sec: number) {
  const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60
  const pad = (n: number) => String(n).padStart(2, '0')
  return h ? `${h}:${pad(m)}:${pad(s)}` : `${m}:${pad(s)}`
}

// ---- step timers ----

/**
 * A step's timer. While it runs, only its end time is kept and the seconds left are worked out
 * from the clock, so it stays right after the phone was locked or the app was in the background
 * (iOS pauses the page then). `push`: a notification is scheduled for the end. `title`: the
 * recipe's, for the alarm shown outside cooking mode.
 */
export type CookTimer = { total: number; left: number; endsAt?: number; push?: boolean; title?: string }

// Timers survive leaving cook mode (to look at the recipe) and reloading, per recipe.
export const TIMERS_PREFIX = 'kt-cook-timers-'
export function loadTimers(id: string): Record<number, CookTimer> {
  try { return JSON.parse(localStorage.getItem(TIMERS_PREFIX + id) ?? '{}') } catch { return {} }
}
export function saveTimers(id: string, timers: Record<number, CookTimer>) {
  try {
    if (Object.keys(timers).length) localStorage.setItem(TIMERS_PREFIX + id, JSON.stringify(timers))
    else localStorage.removeItem(TIMERS_PREFIX + id)
  } catch { /* storage unavailable */ }
}

// Remembers the step you stopped at, per recipe, on this device.
const progressKey = (id: string) => `kt-cook-${id}`
const LAST_COOK = 'kt-last-cook'
export function getProgress(id: string): number | undefined {
  try { const v = localStorage.getItem(progressKey(id)); return v == null ? undefined : +v } catch { return undefined }
}
export function setProgress(id: string, step: number | undefined) {
  try {
    if (step == null) localStorage.removeItem(progressKey(id))
    else { localStorage.setItem(progressKey(id), String(step)); localStorage.setItem(LAST_COOK, id) }
  } catch { /* storage unavailable */ }
}
/** The recipe last cooked step by step on this device, if it isn't finished yet. */
export function getLastCook() {
  try {
    const id = localStorage.getItem(LAST_COOK) ?? undefined
    const step = id ? getProgress(id) : undefined
    return id && step != null ? { id, step } : undefined
  } catch { return undefined }
}
