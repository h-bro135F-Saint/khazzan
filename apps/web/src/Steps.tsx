import { type FormEvent, type ReactNode, useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router'
import type { Band, City, Me, TankType } from './api'
import { formatNumber, type Key, useText } from './i18n'
import { saudiMobile } from './phone'
import { Field } from './ui'

// The same limits as khazzan.tank_size_bands, which only signed-in customers can read.
const LIMITS: Record<TankType, [number, number]> = { rooftop: [2500, 5000], ground: [5000, 15000] }
const CITIES: City[] = ['dammam', 'khobar', 'dhahran', 'other']

export function useSizeLabel() {
  const { t } = useText()
  return (type: TankType | '', b: Band) => {
    if (!type) return t(b)
    const [small, medium] = LIMITS[type]
    return `${t(b)} (${b === 'large' ? `${t('over')} ${formatNumber(medium)}` : `${t('up_to')} ${formatNumber(b === 'small' ? small : medium)}`} ${t('litres')})`
  }
}

/** One step at a time. The step is in the address, so the phone's back button works. */
export function useSteps(total: number, sent: boolean) {
  const go = useNavigate()
  const [query] = useSearchParams()
  const [reached, setReached] = useState(1)
  // After a reload the answers are gone, so an address with a later step opens the first one.
  const step = Math.min(Math.max(1, Math.floor(Number(query.get('step')) || 1)), reached)
  const open = (n: number) => { const q = new URLSearchParams(query); q.set('step', String(n)); void go(`?${q}`) }
  const title = useRef<HTMLHeadingElement>(null)
  const shown = useRef(step)
  useEffect(() => {
    if (shown.current === step && !sent) return
    shown.current = step
    // On a phone the page's heading is tall, so a new step opens at the list of steps.
    const form = title.current?.closest('.report')
    if (form) form.scrollIntoView(); else window.scrollTo(0, 0)
    title.current?.focus({ preventScroll: true })
  }, [step, sent])
  return { step, reached, open, title, last: step === total, next: () => { setReached(Math.max(reached, step + 1)); open(step + 1) } }
}

export function StepForm({ steps, at, heading, ready, busy, send, onSubmit, children }: {
  steps: Key[]; at: ReturnType<typeof useSteps>; heading: Key; ready: boolean; busy: boolean; send: Key
  onSubmit: (e: FormEvent) => void; children: ReactNode
}) {
  const { t } = useText()
  const { step, reached, open, title } = at
  return (
    <div className="report">
      <nav className="card" aria-labelledby="steps-title">
        <h2 id="steps-title">{t(heading)}</h2>
        <ol className="steps">
          {steps.map((s, i) => {
            const n = i + 1
            return (
              <li key={s} className={n < step ? 'done' : undefined}>
                <button type="button" disabled={n > reached || n === step} aria-current={n === step ? 'step' : undefined} onClick={() => open(n)}>
                  <span className="step-number">{n < step ? <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 13l5 5 9-11" /></svg> : n}</span>
                  <span>{t(s)}</span>{n < step && <span className="sr-only"> ({t('step_done')})</span>}
                </button>
              </li>
            )
          })}
        </ol>
      </nav>
      <form key={step} className="card" onSubmit={onSubmit}>
        <h2 ref={title} tabIndex={-1} className="step-title"><span className="step-number" aria-hidden="true">{step}</span><span><span className="sr-only">{t('step_of')} {step}: </span>{t(steps[step - 1]!)}</span></h2>
        {children}
        <button className="primary" disabled={busy || !ready}>{t(at.last ? send : 'confirm')}</button>
      </form>
    </div>
  )
}

export function Pick<T extends string>({ label, value, options, name, onChange, optional = false }: {
  label: string; value: T | ''; options: T[]; name: (v: T) => string; onChange: (v: T | '') => void; optional?: boolean
}) {
  const { t } = useText()
  return (
    <Field label={label} required={!optional} optional={optional}>{(p) => (
      <select {...p} required={!optional} value={value} onChange={(e) => onChange(e.target.value as T | '')}>
        <option value="" disabled={!optional}>{t('choose')}</option>
        {options.map((v) => <option key={v} value={v}>{name(v)}</option>)}
      </select>
    )}</Field>
  )
}

export type Person = { contact_phone: string; first_name: string; last_name: string; contact_email: string; city: City | ''; district: string; address: string }
export function startPerson(me: Me | null, district = ''): Person {
  const names = (me?.name ?? '').trim().split(/\s+/)
  return {
    contact_phone: me ? saudiMobile(me.phone) ?? '' : '', first_name: names[0]!.slice(0, 49), last_name: names.slice(1).join(' ').slice(0, 50),
    contact_email: '', city: '', district, address: '',
  }
}

export function PhoneField({ value, bad, onChange }: { value: string; bad: boolean; onChange: (v: string) => void }) {
  const { t } = useText()
  return (
    <Field label={t('mobile')} required>{(p) => <input {...p} required dir="ltr" type="tel" inputMode="tel" autoComplete="tel" maxLength={30} placeholder="05x xxx xxxx" aria-invalid={bad || undefined}
      value={value} onChange={(e) => onChange(e.target.value)} />}</Field>
  )
}

/** Name, email and address. `children` goes after the names. */
export function PersonFields({ a, set, children }: { a: Person; set: (k: keyof Person, v: string) => void; children?: ReactNode }) {
  const { t } = useText()
  const input = (k: 'first_name' | 'last_name' | 'district' | 'address', max: number, autoComplete: string, hint?: Key) => (
    <Field label={t(k)} required hint={hint && t(hint)}>{(p) => <input {...p} required maxLength={max} autoComplete={autoComplete} value={a[k]} onChange={(e) => set(k, e.target.value)} />}</Field>
  )
  return (
    <div className="fields">
      {input('first_name', 49, 'given-name')}
      {input('last_name', 50, 'family-name')}
      {children}
      <Field label={t('email')} optional>{(p) => <input {...p} dir="ltr" type="email" autoComplete="email" maxLength={254} pattern="[^@\s]+@[^@\s]+\.[^@\s]+" value={a.contact_email} onChange={(e) => set('contact_email', e.target.value)} />}</Field>
      <Pick label={t('city')} value={a.city} options={CITIES} name={(v) => t(v === 'other' ? 'city_other' : v)} onChange={(v) => set('city', v)} />
      {input('district', 120, 'address-level3')}
      {input('address', 200, 'street-address', 'address_hint')}
    </div>
  )
}
