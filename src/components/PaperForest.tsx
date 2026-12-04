import { useEffect, useState } from 'react'
import { FOREST_LAYERS, HOUSE_X, forestTrees, ridgePath, ridgeY } from '../lib/forest'

/** The share of the screen's height the hills are drawn in (from 50% down, see .paper-forest). */
const BAND = 0.26
/** The drawing's own height; its width follows the screen so trees keep their shape. */
const H = 260

/**
 * The stories background "Pădure de hârtie" (same drawing as the iOS app's PaperForest): three
 * layers of cut-paper hills with fir trees and a little house with its window lit, under the
 * cover glow. Below the hills the front layer's plum runs to the bottom of the screen.
 */
export default function PaperForest() {
  const [ratio, setRatio] = useState(aspect)
  useEffect(() => {
    const onResize = () => setRatio(aspect())
    window.addEventListener('resize', onResize)
    return () => window.removeEventListener('resize', onResize)
  }, [])
  const W = Math.round(H * ratio)
  const houseY = ridgeY(FOREST_LAYERS[0].ridge, HOUSE_X) * H + 4
  const hx = HOUSE_X * W
  return (
    <div className="paper-forest" aria-hidden="true">
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none">
        <defs>
          <filter id="pf-shadow" x="-5%" y="-20%" width="110%" height="140%">
            <feDropShadow dx="0" dy="-2" stdDeviation="2.5" floodColor="#000" floodOpacity=".35" />
          </filter>
        </defs>
        {FOREST_LAYERS.map((layer, i) => (
          <g key={i} filter="url(#pf-shadow)">
            <path d={ridgePath(layer.ridge, W, H)} fill={layer.hill} />
            {forestTrees(i, W, H).map((d, j) => <path key={j} d={d} fill={layer.tree} />)}
            {i === 0 && (
              <g>
                <circle cx={hx} cy={houseY - 10} r="22" fill="#e9c46a" opacity=".1" />
                <rect x={hx - 14} y={houseY - 20} width="28" height="20" fill="#5c4884" />
                <path d={`M${hx - 18} ${houseY - 18}L${hx} ${houseY - 34}L${hx + 18} ${houseY - 18}Z`} fill="#3e2f5c" />
                <rect x={hx - 4.5} y={houseY - 15} width="9" height="9" fill="#e9c46a" />
              </g>
            )}
          </g>
        ))}
      </svg>
      <span className="paper-forest-ground" />
    </div>
  )
}

/** Width over height of the band the hills are drawn in. */
function aspect() {
  if (typeof window === 'undefined') return 1.5
  return Math.max(window.innerWidth, 1) / Math.max(window.innerHeight * BAND, 1)
}
