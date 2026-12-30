import { type ChangeEvent, type FormEvent, useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router'
import { type Band, call, loadPhoto, type Material, type Me, type Property, type Request, type Requester, type Tank, type TankProblem, type TankType } from './api'
import { type Key, useText } from './i18n'
import { saudiMobile } from './phone'
import { MAX_PHOTOS, shrink, toBase64 } from './photos'
import { NOTICE_VERSION } from './SignIn'
import { Frame, Head } from './site/Site'
import { PersonFields, PhoneField, Pick, startPerson, StepForm, useSizeLabel, useSteps } from './Steps'
import { Field, Loading, Problem, useAction } from './ui'

const PROBLEMS: TankProblem[] = ['leak', 'dirty', 'smell', 'cover', 'other']
const MATERIALS: Material[] = ['plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown']
const REQUESTERS: Requester[] = ['owner', 'tenant', 'manager']
const STEPS: Key[] = ['step_basic', 'step_personal', 'step_problem', 'step_photos']
const TANK_TYPES: TankType[] = ['rooftop', 'ground']
const BANDS: Band[] = ['small', 'medium', 'large']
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
  return saved === undefined ? <Loading /> : <ReportForm me={me} saved={saved} />
}

function ReportForm({ me, saved }: { me: Me | null; saved: Saved | null }) {
  const { t } = useText()
  const go = useNavigate()
  const size = useSizeLabel()
  const [a, setAnswers] = useState({
    ...startPerson(me, saved?.property.district), tank_type: saved?.tank.type ?? '' as TankType | '', size_band: saved?.tank.size_band ?? '' as Band | '',
    material: saved?.tank.material ?? '' as Material | '', requester: '' as Requester | '', problem: '' as TankProblem | '', note: '',
  })
  const set = <K extends keyof typeof a>(k: K, v: (typeof a)[K]) => setAnswers((now) => ({ ...now, [k]: v }))
  const [badPhone, setBadPhone] = useState(false)
  const [photos, setPhotos] = useState<Photo[]>([])
  const [sent, setSent] = useState<{ request_number: string; id: string | null }>()
  const { busy, error, setError, run } = useAction()
  const at = useSteps(STEPS.length, !!sent)
  const { step } = at
  const open = useRef<Photo[]>([])
  open.current = photos
  useEffect(() => () => open.current.forEach((p) => URL.revokeObjectURL(p.url)), [])

  const filled = (...keys: (keyof typeof a)[]) => keys.every((k) => a[k].trim())
  const ready = [filled('tank_type', 'size_band', 'contact_phone'), filled('first_name', 'last_name', 'city', 'district', 'address'),
    filled('problem', 'note'), true][step - 1]!
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (step === 1 && !saudiMobile(a.contact_phone)) return setBadPhone(true)
    if (!at.last) { setError(undefined); return at.next() }
    void run(async () => {
      setSent(await call('POST', '/reports', {
        ...a, contact_email: a.contact_email.trim() || null, material: a.material || 'unknown', requester: a.requester || null,
        photos: await Promise.all(photos.map((p) => toBase64(p.blob))), privacy_version: NOTICE_VERSION, tank_id: saved?.tank.id ?? null,
      }))
      // Going back must not show the form again as if nothing was sent.
      void go('/report', { replace: true })
    })
  }

  return (
    <Frame title={t('report_title')} me={me}>
      <Head title={t('report_title')} intro={sent ? undefined : t('report_intro')} />
      <div className="wrap request-form">
        {sent ? <>
          <section className="notice">
            <h2 ref={at.title} tabIndex={-1}>{t('report_sent')}</h2>
            <p>{t('report_sent_hint')}</p>
            <dl className="facts">
              <div><dt>{t('request_number')}</dt><dd><bdi dir="ltr">{sent.request_number}</bdi></dd></div>
              <div><dt>{t('mobile')}</dt><dd><bdi dir="ltr">{saudiMobile(a.contact_phone)}</bdi></dd></div>
            </dl>
          </section>
          <Link className="primary" to={sent.id ? `/requests/${sent.id}` : '/'}>{t(sent.id ? 'see_report' : 'back_home')}</Link>
        </> : (
          <StepForm steps={STEPS} at={at} heading="finish_steps" ready={ready} busy={busy} send="send_report" onSubmit={submit}>
            {step === 1 && <div className="fields">
              <Pick label={t('tank_type_pick')} value={a.tank_type} options={TANK_TYPES} name={(v) => t(v === 'rooftop' ? 'tank_rooftop' : 'tank_ground')} onChange={(v) => set('tank_type', v)} />
              <Pick label={t('tank_size_pick')} value={a.size_band} options={BANDS} name={(b) => size(a.tank_type, b)} onChange={(v) => set('size_band', v)} />
              <PhoneField value={a.contact_phone} bad={badPhone} onChange={(v) => { set('contact_phone', v); setBadPhone(false) }} />
            </div>}
            {badPhone && <div className="problem" role="alert"><p>{t('e_invalid_phone')}</p></div>}
            {step === 2 && <PersonFields a={a} set={(k, v) => setAnswers((now) => ({ ...now, [k]: v }))} />}
            {step === 3 && <>
              <div className="fields">
                <Pick label={t('tank_material')} value={a.material} options={MATERIALS} name={(v) => t(v)} onChange={(v) => set('material', v)} optional />
                <Pick label={t('requester')} value={a.requester} options={REQUESTERS} name={(v) => t(`requester_${v}`)} onChange={(v) => set('requester', v)} optional />
                <Pick label={t('what_problem')} value={a.problem} options={PROBLEMS} name={(v) => t(`problem_${v}`)} onChange={(v) => set('problem', v)} />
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
          </StepForm>
        )}
      </div>
    </Frame>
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
