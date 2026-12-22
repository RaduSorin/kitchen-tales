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

/**
 * The words that can name an ingredient, as keys. "Praf de copt" counts as one word, so the "copt"
 * of "hârtie de copt" is not baking powder. In a step, "peste" is not
 * "pește", "pui" (you put) is not a chicken and "nu mai e roșie" is not a tomato.
 */
function nameKeys(text: string, isStep: boolean) {
  const plain = norm(text.replace(/pe[șş]te/gi, 'pestele'))
    .replace(/\bpraf(ul|ului|uri)? de copt\b/g, 'prafdecopt')
    .replace(/\b(hartie|hartia|hartiei|foaie|foaia|tava|tavi) de copt\b/g, ' ')
  const words = plain.split(/[^a-z]+/).filter(Boolean)
  const otherMeaning = (w: string, before = '') =>
    w === 'peste' || (w === 'pui' && !/^(de|cu)$/.test(before)) || (w === 'rosie' && before !== 'o')
  return words
    .filter((w, i) => w.length >= 2 && !STOP.has(w) && !(isStep && otherMeaning(w, words[i - 1])))
    .map(wordKey)
}

type Name = { heads: string[]; detail?: string }

/** What an ingredient line is called: "1 plic zahăr vanilat" → zahăr, with the detail vanilat. */
function ingredientNames(line: string): Name[] {
  if (isHeading(line)) return []
  const amount = parseQuantity(line)
  const text = (amount?.rest ?? line).replace(/\(.*?\)/g, ' ')
  // "sare și piper", "sare, piper" name two things; after an amount the rest only describes ("2 cepe, tăiate").
  const parts = amount ? text.split(',')[0].split(/\ssau\s/i) : text.split(/,|\/|\s(?:și|şi|si|sau)\s/i)
  return parts.map((p) => nameKeys(p, false)).filter((k) => k.length).map(([head, next]) =>
    PIECES.has(head) && next ? { heads: [head, next] } : { heads: [head], detail: next })
}

/** Ingredient lines that a step mentions, in any form of the word ("ceapa" finds "2 cepe mari"). */
export function ingredientsForStep(step: string, ingredients: string[]) {
  const words = nameKeys(step, true)
  const names = ingredients.map(ingredientNames)
  const found = new Set<number>()
  words.forEach((w, at) => {
    const lines = names.flatMap((xs, line) => xs.filter((n) => n.heads.includes(w)).map((n) => ({ line, detail: n.detail })))
    // With both "zahăr" and "zahăr vanilat" on the list, each mention goes to the one it names.
    const exact = lines.filter((x) => x.detail && x.detail === words[at + 1])
    const bare = lines.filter((x) => !x.detail)
    for (const x of exact.length ? exact : bare.length ? bare : lines) found.add(x.line)
  })
  return ingredients.filter((_, i) => found.has(i))
}

/** What a line is called, without its amount: the key that survives "300 g făină" → "350 g făină". */
const lineName = (line: string) => nameKeys((parseQuantity(line)?.rest ?? line).replace(/\(.*?\)/g, ' '), false).join(' ')

/** The lines picked by hand for a step that the recipe still has, also when their amount changed since. */
function pickedLines(picked: string[], ingredients: string[]) {
  const moved = new Set(picked.filter((x) => !ingredients.includes(x)).map(lineName).filter(Boolean))
  return ingredients.filter((line) => picked.includes(line) || moved.has(lineName(line)))
}

/** A step's ingredients: the ones picked in the editor, else the ones its text mentions. */
export const stepLines = (step: string, ingredients: string[], picked?: string[]) =>
  picked ? pickedLines(picked, ingredients) : ingredientsForStep(step, ingredients)

/** One entry of Recipe.stepIngredients: '' = found from the text, else a JSON list of lines. */
export function parsePicked(entry?: string): string[] | undefined {
  if (!entry) return undefined
  try {
    const xs: unknown = JSON.parse(entry)
    return Array.isArray(xs) ? xs.filter((x): x is string => typeof x === 'string') : undefined
  } catch { return undefined }
}

/** The entry to save; '' when the pick is what the text gives anyway. */
export function formatPicked(step: string, ingredients: string[], picked?: string[]) {
  if (!picked) return ''
  const lines = pickedLines(picked, ingredients)
  return lines.join('\n') === ingredientsForStep(step, ingredients).join('\n') ? '' : JSON.stringify(lines)
}

const UNIT_WORDS = new Set(('g gr kg ml l lg lgt litru litri lingura linguri lingurita lingurite cana cani pahar pahare catel catei felie felii ' +
  'buc bucata bucati plic plicuri pachet pachete legatura legaturi conserva conserve fir fire varf').split(' '))

/** The short name on a label: "10 g praf de copt" → "praf de copt", "2 cepe mari, tocate" → "cepe mari". */
export function shortIngredient(line: string) {
  const amount = parseQuantity(line)
  let words = (amount?.rest ?? line).replace(/\(.*?\)/g, ' ').replace(/\s+după gust\s*$/i, '').trim().split(/\s+/)
  if (amount) {
    words = words.join(' ').split(',')[0].split(' ')
    const first = norm(words[0] ?? '').replace(/\.$/, '')
    // "praf de sare" is an amount of salt, "praf de copt" is a thing.
    const isUnit = UNIT_WORDS.has(first) || (first === 'praf' && norm(words[words.length - 1]) !== 'copt')
    if (isUnit && words.length > 1) words = words.slice(words[1] === 'de' && words.length > 2 ? 2 : 1)
  }
  return words.join(' ') || line.trim()
}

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
