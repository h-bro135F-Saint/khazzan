import { useEffect, useState } from 'react'
import { useText } from './i18n'

type InstallEvent = Event & { prompt: () => Promise<unknown> }
let offer: InstallEvent | null = null
let changed = () => {}
// Chrome sends this once, often before the page that shows the button is open.
window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); offer = e as InstallEvent; changed() })
window.addEventListener('appinstalled', () => { offer = null; changed() })

const installed = () => matchMedia('(display-mode: standalone)').matches || (navigator as { standalone?: boolean }).standalone === true
const isApple = () => /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.userAgent.includes('Macintosh') && navigator.maxTouchPoints > 1)

/** Adds Khazzan to the phone's home screen, where the phone allows it. */
export function Install() {
  const { t } = useText()
  const [, redraw] = useState(0)
  useEffect(() => { changed = () => redraw((n) => n + 1); return () => { changed = () => {} } }, [])
  if (installed() || (!offer && !isApple())) return null
  return (
    <section className="notice">
      <h2>{t('install_title')}</h2>
      {offer
        ? <button type="button" className="secondary" onClick={() => { const o = offer!; offer = null; void o.prompt(); redraw((n) => n + 1) }}>{t('install')}</button>
        : <p>{t('install_apple')}</p>}
    </section>
  )
}
