import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { STEP_TOOLS, standsForMany, withLink, wordsIn, type StepLink, type StepMark } from '../lib/cooking'
import { fitHeight } from '../lib/fitHeight'
import PopMenu, { MENU_ICON, MenuRow } from './PopMenu'

type Range = { start: number; end: number }

/**
 * A step's text in the editor, with its ingredients marked right in it. Tap a mark to choose
 * another ingredient; select any other word to link it. The marks are drawn on a copy of the
 * text that lies exactly over the text box.
 */
export default function StepText({ id, n, text, marks, links, ingredients, onFocus, onText, onLinks }: {
  id: string; n: number; text: string; marks: StepMark[]; links?: StepLink[]; ingredients: string[]
  onFocus: () => void; onText: (text: string) => void; onLinks: (links: StepLink[]) => void
}) {
  const area = useRef<HTMLTextAreaElement>(null)
  const anchor = useRef<HTMLSpanElement>(null)
  /** The words a selection offers to link. */
  const [picked, setPicked] = useState<Range>()
  /** The words whose ingredient list is open. */
  const [menu, setMenu] = useState<Range>()
  const [pos, setPos] = useState({ left: 0, top: 0 })
  const closeMenu = useCallback(() => { setMenu(undefined); setPicked(undefined) }, [])
  const at = menu ?? picked

  const marksNow = useRef(marks)
  useEffect(() => { marksNow.current = marks })
  useEffect(() => {
    const check = () => {
      const el = area.current
      if (!el || document.activeElement !== el) return
      const { selectionStart: from, selectionEnd: to } = el
      // A selection, or the cursor put inside a mark while typing in the step.
      const words = from < to ? wordsIn(el.value, from, to) : marksNow.current.find((m) => m.start < from && from < m.end)
      setPicked((cur) => (cur?.start === words?.start && cur?.end === words?.end ? cur : words && { start: words.start, end: words.end }))
    }
    document.addEventListener('selectionchange', check)
    return () => document.removeEventListener('selectionchange', check)
  }, [])

  // Under the words, but never past the right edge of the step.
  useLayoutEffect(() => {
    const el = anchor.current, box = area.current
    if (!at || !el || !box) return
    const width = menu ? 272 : 210
    setPos({ left: Math.max(0, Math.min(el.offsetLeft, box.offsetWidth - width)), top: el.offsetTop + el.offsetHeight + 6 })
  }, [at?.start, at?.end, menu, text]) // eslint-disable-line react-hooks/exhaustive-deps

  const link = (r: Range, lines: string[]) => onLinks(withLink(links, text.slice(r.start, r.end), lines))
  const linked = menu ? marks.find((m) => m.start === menu.start && m.end === menu.end)?.lines ?? [] : []
  const choices = [...ingredients, ...STEP_TOOLS]
  const many = !!menu && standsForMany(text.slice(menu.start, menu.end))
  const choose = (line: string) => {
    if (!menu) return
    if (many) { link(menu, choices.filter((x) => (x === line) !== linked.includes(x))); return }
    link(menu, [line])
    closeMenu()
  }

  // The copy: plain text cut at the marks and at the words the menu belongs to.
  const pieces: React.ReactNode[] = []
  const spans = [...marks.map((m) => ({ start: m.start, end: m.end, mark: true })), ...(at && !marks.some((m) => m.start === at.start && m.end === at.end) ? [{ ...at, mark: false }] : [])]
    .sort((a, b) => a.start - b.start)
  let done = 0
  for (const s of spans) {
    if (s.start < done) continue
    const word = text.slice(s.start, s.end)
    const open = () => setMenu({ start: s.start, end: s.end })
    pieces.push(text.slice(done, s.start), (
      <span key={s.start} ref={at?.start === s.start ? anchor : undefined} className={s.mark ? 'ed-mark' : undefined}
        {...(s.mark ? {
          role: 'button', tabIndex: 0, 'aria-label': `${word}: alege ingredientul`, onClick: open,
          onKeyDown: (e: React.KeyboardEvent) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open() } },
        } : {})}>{word}</span>
    ))
    done = s.end
  }
  pieces.push(text.slice(done))

  return (
    <div className="ed-text">
      <textarea id={id} aria-label={`Pasul ${n}`} rows={1} value={text} placeholder="Ce faci la acest pas?"
        ref={(el) => { area.current = el; fitHeight(el) }} onFocus={onFocus}
        onBlur={() => { if (!menu) setPicked(undefined) }}
        onChange={(e) => { closeMenu(); onText(e.target.value) }} />
      <div className="ed-marks">{pieces}</div>
      {picked && !menu && (
        // Kept from taking the focus, so the selection stays while it is tapped.
        <button type="button" className="ed-link" style={pos} onPointerDown={(e) => e.preventDefault()} onMouseDown={(e) => e.preventDefault()}
          onClick={(e) => { e.stopPropagation(); setMenu(picked) }}>{marks.some((m) => m.start === picked.start && m.end === picked.end) ? 'Schimbă ingredientul' : 'Leagă ingredient'}</button>
      )}
      {menu && (
        <div className="ed-link-menu" style={pos} onClick={(e) => e.stopPropagation()}>
          <PopMenu label={`Ingredientul pentru ${text.slice(menu.start, menu.end)}`} onClose={closeMenu}>
            {choices.map((x, k) => (
              <MenuRow key={k} icon={linked.includes(x) ? MENU_ICON.check : undefined} onClick={() => choose(x)}>{x.charAt(0).toUpperCase() + x.slice(1)}</MenuRow>
            ))}
            {linked.length > 0 && <MenuRow danger onClick={() => { link(menu, []); closeMenu() }}>{linked.some((x) => STEP_TOOLS.includes(x)) ? 'Nu e nevoie' : 'Nu e ingredient'}</MenuRow>}
          </PopMenu>
        </div>
      )}
    </div>
  )
}
