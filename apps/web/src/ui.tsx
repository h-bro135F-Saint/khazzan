import { type ReactNode, useCallback, useEffect, useId, useState } from 'react'
import { Link } from 'react-router'
import { ApiError, call, type TankType } from './api'
import { type Key, texts, useText } from './i18n'

export function errorKey(e: unknown): Key {
  const k = 'e_' + (e instanceof ApiError ? e.code : 'try_again')
  return k in texts.en ? (k as Key) : 'e_try_again'
}

export function useLoad<T>(path: string, get: typeof call = call) {
  const [data, setData] = useState<T>()
  const [error, setError] = useState<unknown>()
  const load = useCallback(() => {
    let live = true
    setError(undefined)
    get<T>('GET', path).then((d) => live && setData(d), (e) => live && setError(e))
    return () => { live = false }
  }, [path, get])
  useEffect(load, [load])
  return { data, error, reload: load, setData }
}

/** Runs one save at a time and keeps its error. */
export function useAction() {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>()
  const run = async (f: () => Promise<unknown>) => {
    if (busy) return
    setBusy(true); setError(undefined)
    try { await f() } catch (e) { setError(e) } finally { setBusy(false) }
  }
  return { busy, error, setError, run }
}

export function Problem({ error, retry }: { error: unknown; retry?: () => void }) {
  const { t } = useText()
  if (!error) return null
  return (
    <div className="problem" role="alert">
      <p>{t(errorKey(error))}</p>
      {retry && <button type="button" className="text-button" onClick={retry}>{t('retry')}</button>}
    </div>
  )
}

export function Page({ title, back, wide, children }: { title: string; back?: string; wide?: boolean; children: ReactNode }) {
  const { t } = useText()
  useEffect(() => { document.title = `${title} | ${t('brand')}` }, [title, t])
  return (
    <main className={wide ? 'wide' : undefined}>
      <header className="page-head">
        {back && (
          <Link to={back} className="back" aria-label={t('back')}>
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7" /></svg>
          </Link>
        )}
        <h1>{title}</h1>
      </header>
      {children}
    </main>
  )
}

export function Loading({ error, retry }: { error?: unknown; retry?: () => void }) {
  const { t } = useText()
  return <main>{error ? <Problem error={error} retry={retry} /> : <p role="status" className="muted">{t('loading')}</p>}</main>
}

export function Field({ label, hint, optional, required, children }: {
  label: string; hint?: string; required?: boolean; optional?: boolean; children: (p: { id: string; 'aria-describedby'?: string }) => ReactNode
}) {
  const id = useId()
  const { t } = useText()
  return (
    <div className="field">
      <label htmlFor={id}>{label}{optional && <span className="optional"> ({t('optional')})</span>}{required && <span className="star" aria-hidden="true"> *</span>}</label>
      {children({ id, 'aria-describedby': hint ? id + 'h' : undefined })}
      {hint && <p className="hint" id={id + 'h'}>{hint}</p>}
    </div>
  )
}

export function Choices<T extends string>({ legend, name, value, options, onChange }: {
  legend: string; name: string; value: T | null; onChange: (v: T) => void
  options: { value: T; label: string; note?: string }[]
}) {
  return (
    <fieldset className="choices">
      <legend>{legend}</legend>
      <div className="choice-grid" data-count={options.length}>
        {options.map((o) => (
          <label key={o.value}>
            <input type="radio" name={name} required checked={value === o.value} onChange={() => onChange(o.value)} />
            <span className="choice-label">{o.label}</span>
            {o.note && <span className="choice-note">{o.note}</span>}
          </label>
        ))}
      </div>
    </fieldset>
  )
}

/** Two-step removal, or another step that can't be undone, on the page rather than in a browser pop-up. */
export function Remove({ label, ask, confirm, stay, tone = 'danger', onRemove }: {
  label: string; ask: string; confirm?: string; stay?: string; tone?: 'danger' | 'primary'; onRemove: () => Promise<unknown>
}) {
  const { t } = useText()
  const [open, setOpen] = useState(false)
  const { busy, error, run } = useAction()
  if (!open) return <button type="button" className={tone === 'primary' ? 'secondary' : 'text-button danger'} onClick={() => setOpen(true)}>{label}</button>
  return (
    <div className="remove" role="group" aria-label={label}>
      <p>{ask}</p>
      <Problem error={error} />
      <div className="row">
        <button type="button" className="secondary" autoFocus onClick={() => setOpen(false)}>{stay ?? t('keep')}</button>
        <button type="button" className={tone === 'primary' ? 'primary' : 'primary danger-fill'} disabled={busy} onClick={() => run(onRemove)}>{confirm ?? t('remove')}</button>
      </div>
    </div>
  )
}

/** A roof tank stands above ground; a ground tank sits under a hatch. */
export function TankPicture({ type }: { type: TankType }) {
  return type === 'rooftop' ? (
    <svg className="tank-picture" viewBox="0 0 200 186" aria-hidden="true">
      <rect x="20" y="172" width="160" height="10" fill="#0B3240" />
      <path d="M32 42q68-34 136 0v130H32z" fill="#fff" stroke="#0B3240" strokeWidth="5" />
      <rect x="80" y="12" width="40" height="14" rx="4" fill="#0B3240" />
      <path d="M32 74h136M32 106h136M32 138h136" stroke="#0B3240" strokeWidth="4" />
      <path d="M168 158h20v22" fill="none" stroke="#0B3240" strokeWidth="7" />
    </svg>
  ) : (
    <svg className="tank-picture" viewBox="0 0 200 186" aria-hidden="true">
      <path d="M0 44h200v142H0z" fill="#D9C7A6" />
      <path d="M22 62h156v106H22z" fill="#fff" stroke="#0B3240" strokeWidth="5" />
      <path d="M25 104q19-9 38 0t38 0 38 0 37 0v61H25z" fill="#5EB3D3" />
      <path d="M0 44h200" stroke="#0B3240" strokeWidth="5" />
      <path d="M78 44v18h44V44" fill="#fff" stroke="#0B3240" strokeWidth="5" />
      <rect x="70" y="30" width="60" height="14" rx="4" fill="#0B3240" />
    </svg>
  )
}
