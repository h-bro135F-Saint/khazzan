import { type FormEvent, useState } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router'
import { call, type Property, type Request, type Tank, type TankType, type TimeOfDay } from './api'
import { formatDate, type Key, today, useText } from './i18n'
import { SentPhotos } from './Report'
import { saudiMobile } from './phone'
import { Choices, Field, Loading, Page, Problem, Remove, useAction, useLoad } from './ui'

export const TIMES: TimeOfDay[] = ['morning', 'afternoon', 'evening']
const isOpen = (r: Request) => r.status === 'new' || r.status === 'confirmed'
/** The tanks of a request sent without saved ones. */
const tankTypes = (r: Request): TankType[] => [...(r.tank_type ? [r.tank_type] : []), ...(r.ground_size_band ? ['ground' as const] : [])]
export const requestTitle = (r: Pick<Request, 'kind' | 'problem'>): Key => (r.kind === 'cleaning' ? 'cleaning_request' : `problem_${r.problem!}`)

export function daysFromToday(n: number) {
  const d = new Date(today() + 'T00:00:00Z')
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

/** The two things a customer comes to do. */
export function Actions({ tank }: { tank?: string }) {
  const { t } = useText()
  const q = tank ? `?tank=${tank}` : ''
  return (
    <div className="actions">
      <Link className="primary" to={`/requests/new${q}`}>{t('ask_cleaning')}</Link>
      <Link className="secondary" to={`/report${q}`}>{t('report_problem')}</Link>
    </div>
  )
}

export function RequestList({ items }: { items: Request[] }) {
  const { t, lang } = useText()
  const names = new Intl.ListFormat(lang)
  return (
    <ul className="list">
      {items.map((r) => (
        <li key={r.id}>
          <Link to={`/requests/${r.id}`} className="list-link">
            <span className="list-row"><span className="list-title">{t(requestTitle(r))}</span><span className={'status ' + r.status}>{t(`status_${r.status}`)}</span></span>
            <span>{r.tanks.length ? names.format(r.tanks.map((k) => k.name)) : names.format(tankTypes(r).map((k) => t(k === 'rooftop' ? 'tank_rooftop' : 'tank_ground')))}</span>
            {r.preferred_on && <span className="muted">{formatDate(lang, r.preferred_on)}</span>}
          </Link>
        </li>
      ))}
    </ul>
  )
}

export function RequestsPage() {
  const { t } = useText()
  const { data, error, reload } = useLoad<{ items: Request[] }>('/requests?limit=100')
  if (!data) return <Loading error={error} retry={reload} />
  return (
    <Page title={t('requests')} back="/my-tanks">
      {data.items.length ? <RequestList items={data.items} /> : <p>{t('no_requests')}</p>}
    </Page>
  )
}

export function RequestPage() {
  const { id } = useParams()
  const { t, lang } = useText()
  const { data: r, error, reload, setData } = useLoad<Request>(`/requests/${id}`)
  if (!r) return <Loading error={error} retry={reload} />
  return (
    <Page title={t(requestTitle(r))} back="/my-tanks">
      <div className="notice">
        <h2>{t(`status_${r.status}`)}</h2>
        <p>{t(`status_${r.status}_hint`)}</p>
      </div>
      <dl className="facts">
        <div><dt>{t('request_number')}</dt><dd><bdi dir="ltr">{r.request_number}</bdi></dd></div>
        <div><dt>{t(r.property_id ? 'property' : 'district')}</dt><dd>{r.property_name}</dd></div>
        <div><dt>{t('tanks')}</dt>{r.tanks.map((k) => <dd key={k.id}>{k.name}</dd>)}
          {!r.tanks.length && tankTypes(r).map((k) => <dd key={k}>{t(k === 'rooftop' ? 'tank_rooftop' : 'tank_ground')}</dd>)}</div>
        {r.preferred_on && <div><dt>{t('preferred_time')}</dt><dd>{formatDate(lang, r.preferred_on)}</dd><dd>{t(r.time_of_day!)}</dd></div>}
        {r.contact_phone && <div><dt>{t('contact')}</dt>{r.contact_name && <dd>{r.contact_name}</dd>}<dd><bdi dir="ltr">{saudiMobile(r.contact_phone) ?? r.contact_phone}</bdi></dd></div>}
        {r.address && <div><dt>{t('address')}</dt><dd>{r.address}</dd></div>}
        {r.kind === 'cleaning' && <div><dt>{t('disinfection')}</dt><dd>{t(r.disinfection ? 'yes' : 'no')}</dd></div>}
      </dl>
      {r.note && <div><h2>{t('note')}</h2><p className="written">{r.note}</p></div>}
      <SentPhotos request={r} />
      {isOpen(r) && <Remove label={t('cancel_request')} ask={t('cancel_request_ask')} confirm={t('cancel_request')}
        onRemove={async () => setData(await call<Request>('POST', `/requests/${r.id}/cancel`))} />}
    </Page>
  )
}

export function RequestForm() {
  const { t } = useText()
  const [query] = useSearchParams()
  const properties = useLoad<{ items: Property[] }>('/properties?limit=100')
  const tanks = useLoad<{ items: Tank[] }>('/tanks?limit=100')
  if (!properties.data || !tanks.data) {
    return <Loading error={properties.error ?? tanks.error} retry={() => { properties.reload(); tanks.reload() }} />
  }
  const all = properties.data.items
  const places = all.filter((p) => tanks.data!.items.some((k) => k.property_id === p.id))
  if (!places.length) {
    return (
      <Page title={t('ask_cleaning')} back="/my-tanks">
        <p>{t('need_tank_first')}</p>
        <Link className="primary" to={all.length ? `/properties/${all[0]!.id}/tanks/new` : '/properties/new'}>{t(all.length ? 'add_tank' : 'add_property')}</Link>
        <Link className="secondary" to="/book">{t('book_open')}</Link>
      </Page>
    )
  }
  return <CleaningForm places={places} tanks={tanks.data.items} first={query.get('tank')} />
}

function CleaningForm({ places, tanks, first }: { places: Property[]; tanks: Tank[]; first: string | null }) {
  const { t } = useText()
  const go = useNavigate()
  const start = tanks.find((k) => k.id === first)
  const tanksAt = (p: string | null) => tanks.filter((k) => k.property_id === p)
  const only = (list: Tank[]) => (list.length === 1 ? list.map((k) => k.id) : [])
  const [place, setPlace] = useState<string | null>(start?.property_id ?? (places.length === 1 ? places[0]!.id : null))
  const [chosen, setChosen] = useState<string[]>(start ? [start.id] : only(tanksAt(place)))
  const [date, setDate] = useState('')
  const [time, setTime] = useState<TimeOfDay | null>(null)
  const [disinfection, setDisinfection] = useState(false)
  const [note, setNote] = useState('')
  const [needTank, setNeedTank] = useState(false)
  const { busy, error, run } = useAction()
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (!chosen.length) return setNeedTank(true)
    void run(async () => {
      const r = await call<Request>('POST', '/requests', {
        kind: 'cleaning', property_id: place, tank_ids: chosen, note: note.trim() || null, preferred_on: date, time_of_day: time, disinfection,
      })
      void go(`/requests/${r.id}`, { replace: true })
    })
  }
  return (
    <Page title={t('ask_cleaning')} back={start ? `/tanks/${start.id}` : '/my-tanks'}>
      <form onSubmit={submit}>
        {places.length > 1 && <Choices legend={t('which_property')} name="property" value={place}
          options={places.map((p) => ({ value: p.id, label: p.name, note: p.district }))} onChange={(p) => { setPlace(p); setChosen(only(tanksAt(p))) }} />}
        {place && (
          <fieldset>
            <legend>{t('which_tanks')}</legend>
            {tanksAt(place).map((k) => (
              <label key={k.id} className="check"><input type="checkbox" checked={chosen.includes(k.id)}
                onChange={(e) => { setNeedTank(false); setChosen(e.target.checked ? [...chosen, k.id] : chosen.filter((x) => x !== k.id)) }} />
                <span>{k.name} <span className="muted">({t(k.type)})</span></span></label>
            ))}
            {needTank && <div className="problem" role="alert"><p>{t('choose_tank')}</p></div>}
          </fieldset>
        )}
        <Field label={t('preferred_day')}>{(p) => <input {...p} type="date" required min={daysFromToday(1)} max={daysFromToday(90)} value={date} onChange={(e) => setDate(e.target.value)} />}</Field>
        <Choices legend={t('preferred_time')} name="time" value={time} onChange={setTime} options={TIMES.map((v) => ({ value: v, label: t(v) }))} />
        <label className="check"><input type="checkbox" checked={disinfection} onChange={(e) => setDisinfection(e.target.checked)} /><span>{t('with_disinfection')}</span></label>
        <Field label={t('note')} hint={t('note_hint')} optional>{(p) => <textarea {...p} rows={3} maxLength={500} value={note} onChange={(e) => setNote(e.target.value)} />}</Field>
        <Problem error={error} />
        <button className="primary" disabled={busy}>{t('send_request')}</button>
        <p className="hint">{t('request_not_booking')}</p>
      </form>
    </Page>
  )
}
