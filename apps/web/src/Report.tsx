import { type ChangeEvent, type FormEvent, useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router'
import { type Band, call, type City, loadPhoto, type Material, type Me, type Property, type Request, type Requester, type Tank, type TankProblem, type TankType } from './api'
import { formatNumber, type Key, useText } from './i18n'
import { saudiMobile } from './phone'
import { MAX_PHOTOS, shrink, toBase64 } from './photos'
import { NOTICE_VERSION } from './SignIn'
import { Field, Loading, Page, Problem, useAction } from './ui'

const PROBLEMS: TankProblem[] = ['leak', 'dirty', 'smell', 'cover', 'other']
const CITIES: City[] = ['dammam', 'khobar', 'dhahran', 'other']
const MATERIALS: Material[] = ['plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown']
const REQUESTERS: Requester[] = ['owner', 'tenant', 'manager']
// The same limits as khazzan.tank_size_bands, which only signed-in customers can read.
const LIMITS: Record<TankType, [number, number]> = { rooftop: [2500, 5000], ground: [5000, 15000] }
const STEPS: Key[] = ['step_basic', 'step_personal', 'step_problem', 'step_photos']
type Photo = { url: string; blob: Blob }
type Saved = { tank: Tank; property: Property }

/** Reporting a problem. Open to everyone: no sign-in, saved property or tank is needed. */
export function ReportPage({ me }: { me: Me | null }) {
  const [query] = useSearchParams()
  const tankId = query.get('tank')
  // undefined: still loading. Someone who starts from a saved tank doesn't describe it again.
  const [saved, setSaved] = useState<Saved | null | undefined>(me && tankId ? undefined : null)
  useEffect(() => {
    if (saved !== undefined) return
    void (async () => {
      try {
        const tank = await call<Tank>('GET', `/tanks/${tankId}`)
        setSaved({ tank, property: await call<Property>('GET', `/properties/${tank.property_id}`) })
      } catch { setSaved(null) }
    })()
  }, [saved, tankId])
  return <><ReportBar me={me} />{saved === undefined ? <Loading /> : <ReportForm me={me} saved={saved} />}</>
}

function ReportBar({ me }: { me: Me | null }) {
  const { t, lang, setLang } = useText()
  const other = lang === 'ar' ? 'en' : 'ar'
  return (
    <nav className="top wide"><Link to="/" className="brand">{t('brand')}</Link>
      {me ? <Link to="/account">{t('account')}</Link>
        : <button type="button" className="text-button" lang={other} onClick={() => setLang(other)}>{t('other_lang')}</button>}</nav>
  )
}

/** One step at a time. The step is in the address, so the phone's back button works. */
function ReportForm({ me, saved }: { me: Me | null; saved: Saved | null }) {
  const { t } = useText()
  const go = useNavigate()
  const [query] = useSearchParams()
  const names = (me?.name ?? '').trim().split(/\s+/)
  const [a, setAnswers] = useState({
    tank_type: saved?.tank.type ?? '' as TankType | '', size_band: saved?.tank.size_band ?? '' as Band | '',
    contact_phone: me ? saudiMobile(me.phone) ?? '' : '',
    first_name: names[0]!.slice(0, 49), last_name: names.slice(1).join(' ').slice(0, 50), contact_email: '', city: '' as City | '',
    district: saved?.property.district ?? '', address: '',
    material: saved?.tank.material ?? '' as Material | '', requester: '' as Requester | '', problem: '' as TankProblem | '', note: '',
  })
  const set = <K extends keyof typeof a>(k: K, v: (typeof a)[K]) => setAnswers((now) => ({ ...now, [k]: v }))
  const [badPhone, setBadPhone] = useState(false)
  const [photos, setPhotos] = useState<Photo[]>([])
  const [reached, setReached] = useState(1)
  const [sent, setSent] = useState<{ request_number: string; id: string | null }>()
  const { busy, error, setError, run } = useAction()

  // After a reload the answers are gone, so an address with a later step opens the first one.
  const step = Math.min(Math.max(1, Math.floor(Number(query.get('step')) || 1)), reached)
  const stepLink = (n: number) => { const q = new URLSearchParams(query); q.set('step', String(n)); return `?${q}` }
  const title = useRef<HTMLHeadingElement>(null)
  const shown = useRef(step)
  useEffect(() => {
    if (shown.current === step && !sent) return
    shown.current = step
    window.scrollTo(0, 0)
    title.current?.focus({ preventScroll: true })
  }, [step, sent])
  const open = useRef<Photo[]>([])
  open.current = photos
  useEffect(() => () => open.current.forEach((p) => URL.revokeObjectURL(p.url)), [])

  const filled = (...keys: (keyof typeof a)[]) => keys.every((k) => a[k].trim())
  const ready = [filled('tank_type', 'size_band', 'contact_phone'), filled('first_name', 'last_name', 'city', 'district', 'address'),
    filled('problem', 'note'), true][step - 1]
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (step === 1 && !saudiMobile(a.contact_phone)) return setBadPhone(true)
    if (step < STEPS.length) {
      setError(undefined)
      setReached(Math.max(reached, step + 1))
      return void go(stepLink(step + 1))
    }
    void run(async () => {
      setSent(await call('POST', '/reports', {
        ...a, contact_email: a.contact_email.trim() || null, material: a.material || 'unknown', requester: a.requester || null,
        photos: await Promise.all(photos.map((p) => toBase64(p.blob))), privacy_version: NOTICE_VERSION, tank_id: saved?.tank.id ?? null,
      }))
      // Going back must not show the form again as if nothing was sent.
      void go('/report', { replace: true })
    })
  }

  const size = (b: Band) => {
    if (!a.tank_type) return t(b)
    const [small, medium] = LIMITS[a.tank_type]
    return `${t(b)} (${b === 'large' ? `${t('over')} ${formatNumber(medium)}` : `${t('up_to')} ${formatNumber(b === 'small' ? small : medium)}`} ${t('litres')})`
  }
  const input = (k: 'first_name' | 'last_name' | 'district' | 'address', max: number, autoComplete: string, hint?: Key) => (
    <Field label={t(k)} required hint={hint && t(hint)}>{(p) => <input {...p} required maxLength={max} autoComplete={autoComplete} value={a[k]} onChange={(e) => set(k, e.target.value)} />}</Field>
  )
  const pick = <K extends 'tank_type' | 'size_band' | 'city' | 'material' | 'requester' | 'problem'>(k: K, label: Key, options: Exclude<(typeof a)[K], ''>[], name: (v: Exclude<(typeof a)[K], ''>) => string, optional = false) => (
    <Field label={t(label)} required={!optional} optional={optional}>{(p) => (
      <select {...p} required={!optional} value={a[k]} onChange={(e) => set(k, e.target.value as (typeof a)[K])}>
        <option value="" disabled={!optional}>{t('choose')}</option>
        {options.map((v) => <option key={v} value={v}>{name(v)}</option>)}
      </select>
    )}</Field>
  )

  if (sent) {
    return (
      <Page title={t('report_title')}>
        <section className="notice">
          <h2 ref={title} tabIndex={-1}>{t('report_sent')}</h2>
          <p>{t('report_sent_hint')}</p>
          <dl className="facts">
            <div><dt>{t('request_number')}</dt><dd><bdi dir="ltr">{sent.request_number}</bdi></dd></div>
            <div><dt>{t('mobile')}</dt><dd><bdi dir="ltr">{saudiMobile(a.contact_phone)}</bdi></dd></div>
          </dl>
        </section>
        <Link className="primary" to={sent.id ? `/requests/${sent.id}` : '/'}>{t(sent.id ? 'see_report' : 'back_home')}</Link>
      </Page>
    )
  }
  return (
    <Page title={t('report_title')} back={saved ? `/tanks/${saved.tank.id}` : me ? '/my-tanks' : '/'} wide>
      <div className="report">
        <nav className="card" aria-labelledby="steps-title">
          <h2 id="steps-title">{t('finish_steps')}</h2>
          <ol className="steps">
            {STEPS.map((s, i) => {
              const n = i + 1
              return (
                <li key={s} className={n < step ? 'done' : undefined}>
                  <button type="button" disabled={n > reached || n === step} aria-current={n === step ? 'step' : undefined} onClick={() => go(stepLink(n))}>
                    <span className="step-number">{n < step ? <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 13l5 5 9-11" /></svg> : n}</span>
                    <span>{t(s)}</span>{n < step && <span className="sr-only"> ({t('step_done')})</span>}
                  </button>
                </li>
              )
            })}
          </ol>
        </nav>
        <form key={step} className="card" onSubmit={submit}>
          <h2 ref={title} tabIndex={-1} className="step-title"><span className="step-number" aria-hidden="true">{step}</span><span><span className="sr-only">{t('step_of')} {step}: </span>{t(STEPS[step - 1]!)}</span></h2>
          {step === 1 && <div className="fields">
            {pick('tank_type', 'tank_type_pick', ['rooftop', 'ground'], (v) => t(v === 'rooftop' ? 'tank_rooftop' : 'tank_ground'))}
            {pick('size_band', 'tank_size_pick', ['small', 'medium', 'large'], size)}
            <Field label={t('mobile')} required>{(p) => <input {...p} required dir="ltr" type="tel" inputMode="tel" autoComplete="tel" maxLength={30} placeholder="05x xxx xxxx" aria-invalid={badPhone || undefined}
              value={a.contact_phone} onChange={(e) => { set('contact_phone', e.target.value); setBadPhone(false) }} />}</Field>
          </div>}
          {badPhone && <div className="problem" role="alert"><p>{t('e_invalid_phone')}</p></div>}
          {step === 2 && <div className="fields">
            {input('first_name', 49, 'given-name')}
            {input('last_name', 50, 'family-name')}
            <Field label={t('email')} optional>{(p) => <input {...p} dir="ltr" type="email" autoComplete="email" maxLength={254} pattern="[^@\s]+@[^@\s]+\.[^@\s]+" value={a.contact_email} onChange={(e) => set('contact_email', e.target.value)} />}</Field>
            {pick('city', 'city', CITIES, (v) => t(v === 'other' ? 'city_other' : v))}
            {input('district', 120, 'address-level3')}
            {input('address', 200, 'street-address', 'address_hint')}
          </div>}
          {step === 3 && <>
            <div className="fields">
              {pick('material', 'tank_material', MATERIALS, (v) => t(v), true)}
              {pick('requester', 'requester', REQUESTERS, (v) => t(`requester_${v}`), true)}
              {pick('problem', 'what_problem', PROBLEMS, (v) => t(`problem_${v}`))}
            </div>
            <Field label={t('describe')} required hint={t('describe_hint')}>
              {(p) => <textarea {...p} rows={4} maxLength={500} required value={a.note} onChange={(e) => set('note', e.target.value)} />}</Field>
            <p className="notice">{t('stay_out')}</p>
          </>}
          {step === 4 && <>
            <PhotoPicker photos={photos} onChange={setPhotos} />
            <p className="hint">{t('details_use')}</p>
            <Problem error={error} />
          </>}
          <button className="primary" disabled={busy || !ready}>{t(step === STEPS.length ? 'send_report' : 'confirm')}</button>
        </form>
      </div>
    </Page>
  )
}

function PhotoPicker({ photos, onChange }: { photos: Photo[]; onChange: (f: (now: Photo[]) => Photo[]) => void }) {
  const { t } = useText()
  const [reading, setReading] = useState(false)
  const [problem, setProblem] = useState<'photo_bad' | 'photo_many'>()
  const add = async (e: ChangeEvent<HTMLInputElement>) => {
    const files = [...e.target.files ?? []]
    e.target.value = '' // So the same photo can be picked again after removing it.
    const room = MAX_PHOTOS - photos.length
    setProblem(files.length > room ? 'photo_many' : undefined)
    setReading(true)
    for (const f of files.slice(0, room)) {
      try {
        const blob = await shrink(f)
        onChange((now) => [...now, { blob, url: URL.createObjectURL(blob) }])
      } catch { setProblem('photo_bad') }
    }
    setReading(false)
  }
  return (
    <div className="group">
      <p>{t('photos_hint')}</p>
      {photos.length > 0 && (
        <ul className="photos">
          {photos.map((p, i) => (
            <li key={p.url}><img src={p.url} alt={`${t('photo')} ${i + 1}`} />
              <button type="button" className="text-button" onClick={() => { URL.revokeObjectURL(p.url); setProblem(undefined); onChange((now) => now.filter((x) => x !== p)) }}>
                {t('remove')}<span className="sr-only"> {t('photo')} {i + 1}</span></button></li>
          ))}
        </ul>
      )}
      {photos.length < MAX_PHOTOS && (
        <label className="secondary file">{t(reading ? 'photo_reading' : 'add_photo')} <span className="optional">({t('optional')})</span>
          <input type="file" accept="image/*" multiple disabled={reading} onChange={add} /></label>
      )}
      {problem && <div className="problem" role="alert"><p>{t(problem)}</p></div>}
    </div>
  )
}

/** Photos already sent. They need the customer's sign-in, so the page fetches them itself. */
export function SentPhotos({ request }: { request: Request }) {
  const { t } = useText()
  const [urls, setUrls] = useState<string[]>([])
  const [error, setError] = useState<unknown>()
  const [turn, setTurn] = useState(0)
  const ids = request.photos.join()
  useEffect(() => {
    if (!ids) return
    let live = true
    let made: string[] = []
    setError(undefined)
    Promise.all(ids.split(',').map((p) => loadPhoto(`/requests/${request.id}/photos/${p}`).then((u) => { made.push(u); return u }))).then(
      (u) => { if (live) setUrls(u); else u.forEach((x) => URL.revokeObjectURL(x)) }, (e) => live && setError(e))
    return () => { live = false; made.forEach((u) => URL.revokeObjectURL(u)); made = [] }
  }, [ids, request.id, turn])
  if (!ids) return null
  return (
    <section className="group">
      <h2>{t('photos')}</h2>
      <Problem error={error} retry={() => setTurn(turn + 1)} />
      <ul className="photos">{urls.map((u, i) => <li key={u}><img src={u} alt={`${t('photo')} ${i + 1}`} /></li>)}</ul>
    </section>
  )
}
