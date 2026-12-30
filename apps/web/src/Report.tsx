import { type ChangeEvent, type FormEvent, type ReactNode, useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router'
import { call, loadPhoto, type Me, type Property, type Request, type Tank, type TankProblem } from './api'
import { type Key, useText } from './i18n'
import { saudiMobile } from './phone'
import { MAX_PHOTOS, shrink, toBase64 } from './photos'
import { zoneName } from './Properties'
import { Choices, Field, Page, Problem, useAction } from './ui'

const PROBLEMS: TankProblem[] = ['leak', 'dirty', 'smell', 'cover', 'other']
const STEPS: Key[] = ['step_tank', 'step_you', 'step_problem', 'step_photos']
type Photo = { url: string; blob: Blob }

/** Reporting a problem, one short step at a time. The step is in the address, so the phone's back button works. */
export function ReportSteps({ me, places, tanks, first }: { me: Me; places: Property[]; tanks: Tank[]; first: string | null }) {
  const { t, lang } = useText()
  const go = useNavigate()
  const [query] = useSearchParams()
  const start = tanks.find((k) => k.id === first)
  const tanksAt = (p: string | null) => tanks.filter((k) => k.property_id === p)
  const onlyTank = (p: string | null) => { const here = tanksAt(p); return here.length === 1 ? here[0]!.id : null }

  const [place, setPlace] = useState<string | null>(start?.property_id ?? (places.length === 1 ? places[0]!.id : null))
  const [tank, setTank] = useState<string | null>(start?.id ?? onlyTank(place))
  const [name, setName] = useState(me.name ?? '')
  const [phone, setPhone] = useState(saudiMobile(me.phone) ?? me.phone)
  const [badPhone, setBadPhone] = useState(false)
  const [address, setAddress] = useState('')
  const [problem, setProblem] = useState<TankProblem | null>(null)
  const [note, setNote] = useState('')
  const [photos, setPhotos] = useState<Photo[]>([])
  const [reached, setReached] = useState(1)
  const { busy, error, setError, run } = useAction()

  // After a reload the answers are gone, so an address with a later step opens the first one.
  const step = Math.min(Math.max(1, Math.floor(Number(query.get('step')) || 1)), reached)
  const stepLink = (n: number) => { const q = new URLSearchParams(query); q.set('step', String(n)); return `?${q}` }
  const title = useRef<HTMLHeadingElement>(null)
  const shown = useRef(step)
  useEffect(() => {
    if (shown.current === step) return
    shown.current = step
    window.scrollTo(0, 0)
    title.current?.focus({ preventScroll: true })
  }, [step])
  const open = useRef<Photo[]>([])
  open.current = photos
  useEffect(() => () => open.current.forEach((p) => URL.revokeObjectURL(p.url)), [])

  const property = places.find((p) => p.id === place)
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (step === 2 && !saudiMobile(phone)) return setBadPhone(true)
    if (step < STEPS.length) {
      setError(undefined)
      setReached(Math.max(reached, step + 1))
      return void go(stepLink(step + 1))
    }
    void run(async () => {
      const r = await call<Request>('POST', '/requests', {
        kind: 'problem', property_id: place, tank_ids: [tank], problem, note: note.trim() || null,
        contact_name: name.trim(), contact_phone: phone, address: address.trim() || null,
        photos: await Promise.all(photos.map((p) => toBase64(p.blob))),
      })
      void go(`/requests/${r.id}`, { replace: true })
    })
  }
  return (
    <Page title={t('report_problem')} back={start ? `/tanks/${start.id}` : '/'}>
      <nav aria-label={t('steps')}>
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
      <form key={step} onSubmit={submit}>
        <h2 ref={title} tabIndex={-1}><span className="sr-only">{t('step_of')} {step}: </span>{t(step === 4 ? 'photos_ask' : STEPS[step - 1]!)}</h2>
        {step === 1 && <>
          {places.length > 1 && <Choices legend={t('which_property')} name="property" value={place}
            options={places.map((p) => ({ value: p.id, label: p.name, note: p.district }))} onChange={(p) => { setPlace(p); setTank(onlyTank(p)) }} />}
          {place && <Choices legend={t('which_tank')} name="tank" value={tank} onChange={setTank}
            options={tanksAt(place).map((k) => ({ value: k.id, label: k.name, note: t(k.type) }))} />}
        </>}
        {step === 2 && <>
          <Field label={t('contact_name')} hint={t('contact_hint')}>{(p) => <input {...p} required maxLength={100} autoComplete="name" value={name} onChange={(e) => setName(e.target.value)} />}</Field>
          <Field label={t('contact_phone')}>{(p) => <input {...p} required dir="ltr" type="tel" inputMode="tel" autoComplete="tel" maxLength={30} aria-invalid={badPhone || undefined}
            value={phone} onChange={(e) => { setPhone(e.target.value); setBadPhone(false) }} />}</Field>
          {badPhone && <div className="problem" role="alert"><p>{t('e_invalid_phone')}</p></div>}
          <dl><div><dt>{t('on_map')}</dt><dd>{[property?.name, property?.district, property?.zone && zoneName(property.zone, lang)].filter(Boolean).join(lang === 'ar' ? '، ' : ', ')}</dd></div></dl>
          <Field label={t('address')} hint={t('address_hint')} optional>{(p) => <input {...p} maxLength={200} value={address} onChange={(e) => setAddress(e.target.value)} />}</Field>
          <p className="hint">{t('details_use')}</p>
        </>}
        {step === 3 && <>
          <Choices legend={t('what_problem')} name="problem" value={problem} onChange={setProblem} options={PROBLEMS.map((v) => ({ value: v, label: t(`problem_${v}`) }))} />
          <p className="notice">{t('stay_out')}</p>
          <Field label={t('describe')} hint={t('describe_hint')} optional={problem !== 'other'}>
            {(p) => <textarea {...p} rows={4} maxLength={500} required={problem === 'other'} value={note} onChange={(e) => setNote(e.target.value)} />}</Field>
        </>}
        {step === 4 && <>
          <PhotoPicker photos={photos} onChange={setPhotos} />
          <section className="notice">
            <h2>{t('check_report')}</h2>
            <dl className="check-list">
              <Check step={1} label={t('which_tank')} go={(n) => go(stepLink(n))}>{tanks.find((k) => k.id === tank)?.name}</Check>
              <Check step={2} label={t('contact')} go={(n) => go(stepLink(n))}><bdi>{name}</bdi><br /><bdi dir="ltr">{phone}</bdi>{address.trim() && <><br /><bdi>{address}</bdi></>}</Check>
              <Check step={3} label={t('what_problem')} go={(n) => go(stepLink(n))}>{problem && t(`problem_${problem}`)}{note.trim() && <><br /><span className="written plain">{note}</span></>}</Check>
            </dl>
          </section>
          <Problem error={error} />
        </>}
        <button className="primary" disabled={busy}>{t(step === STEPS.length ? 'send_report' : 'continue')}</button>
        {step > 1 && <button type="button" className="secondary" disabled={busy} onClick={() => go(stepLink(step - 1))}>{t('back')}</button>}
        {step === STEPS.length && <p className="hint">{t('report_next')}</p>}
      </form>
    </Page>
  )
}

function Check({ step, label, go, children }: { step: number; label: string; go: (step: number) => void; children: ReactNode }) {
  const { t } = useText()
  return (
    <div>
      <dt>{label}</dt><dd>{children}</dd>
      <dd><button type="button" className="text-button" onClick={() => go(step)}>{t('edit')}<span className="sr-only">: {label}</span></button></dd>
    </div>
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
      <h2>{t('step_photos')}</h2>
      <Problem error={error} retry={() => setTurn(turn + 1)} />
      <ul className="photos">{urls.map((u, i) => <li key={u}><img src={u} alt={`${t('photo')} ${i + 1}`} /></li>)}</ul>
    </section>
  )
}
