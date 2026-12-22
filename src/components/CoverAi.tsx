/** "Desenează coperta cu AI", for a story without a cover picture (amplify/functions/story-cover). */
export default function CoverAi({ busy, disabled, onDraw }: { busy: boolean; disabled?: boolean; onDraw: () => void }) {
  if (busy) return <p className="importing" role="status"><span className="spinner" /> Desenez coperta… durează cam un minut.</p>
  return (
    <button type="button" className="fin-chip" disabled={disabled} onClick={onDraw}>
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8zM19 16v4M17 18h4" /></svg>
      Desenează coperta cu AI
    </button>
  )
}
