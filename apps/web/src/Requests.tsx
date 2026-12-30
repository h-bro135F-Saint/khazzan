import { type FormEvent, useState } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router'
import { call, type Property, type Request, type Tank, type TankProblem, type TimeOfDay } from './api'
import { formatDate, type Key, today, useText } from './i18n'
import { Choices, Field, Loading, Page, Problem, Remove, useAction, useLoad } from './ui'

const TIMES: TimeOfDay[] = ['morning', 'afternoon', 'evening']
const PROBLEMS: TankProblem[] = ['leak', 'dirty', 'smell', 'cover', 'other']
const isOpen = (r: Request) => r.status === 'new' || r.status === 'confirmed'
export const requestTitle = (r: Pick<Request, 'kind' | 'problem'>): Key => (r.kind === 'cleaning' ? 'cleaning_request' : `problem_${r.problem!}`)

function daysFromToday(n: number) {
  const d = new Date(today() + 'T00:00:00Z')
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

/** The two things a customer comes to do. */
export function Actions({ tank }: { tank?: string }) {
  const { t } = useText()
  const q = tank ? `&tank=${tank}` : ''
  return (
    <div className="actions">
      <Link className="primary" to={`/requests/new?kind=cleaning${q}`}>{t('ask_cleaning')}</Link>
      <Link className="secondary" to={`/requests/new?kind=problem${q}`}>{t('report_problem')}</Link>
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
            <span>{names.format(r.tanks.map((k) => k.name))}</span>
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
    <Page title={t('requests')} back="/">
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
    <Page title={t(requestTitle(r))} back="/">
      <div className="notice">
        <h2>{t(`status_${r.status}`)}</h2>
        <p>{t(`status_${r.status}_hint`)}</p>
      </div>
      <dl className="facts">
        <div><dt>{t('request_number')}</dt><dd><bdi dir="ltr">{r.request_number}</bdi></dd></div>
        <div><dt>{t('property')}</dt><dd>{r.property_name}</dd></div>
        <div><dt>{t('tanks')}</dt>{r.tanks.map((k) => <dd key={k.id}>{k.name}</dd>)}</div>
        {r.preferred_on && <div><dt>{t('preferred_time')}</dt><dd>{formatDate(lang, r.preferred_on)}</dd><dd>{t(r.time_of_day!)}</dd></div>}
        {r.kind === 'cleaning' && <div><dt>{t('disinfection')}</dt><dd>{t(r.disinfection ? 'yes' : 'no')}</dd></div>}
      </dl>
      {r.note && <div><h2>{t('note')}</h2><p className="written">{r.note}</p></div>}
      {isOpen(r) && <Remove label={t('cancel_request')} ask={t('cancel_request_ask')} confirm={t('cancel_request')}
        onRemove={async () => setData(await call<Request>('POST', `/requests/${r.id}/cancel`))} />}
    </Page>
  )
}

export function RequestForm() {
  const [query] = useSearchParams()
  const kind = query.get('kind') === 'problem' ? 'problem' : 'cleaning'
  const properties = useLoad<{ items: Property[] }>('/properties?limit=100')
  const tanks = useLoad<{ items: Tank[] }>('/tanks?limit=100')
  if (!properties.data || !tanks.data) {
    return <Loading error={properties.error ?? tanks.error} retry={() => { properties.reload(); tanks.reload() }} />
  }
  return <RequestFields key={kind} kind={kind} properties={properties.data.items} tanks={tanks.data.items} first={query.get('tank')} />
}

function RequestFields({ kind, properties, tanks, first }: {
  kind: 'cleaning' | 'problem'; properties: Property[]; tanks: Tank[]; first: string | null
}) {
  const { t } = useText()
  const go = useNavigate()
  const places = properties.filter((p) => tanks.some((k) => k.property_id === p.id))
  const start = tanks.find((k) => k.id === first)
  const tanksAt = (p: string | null) => tanks.filter((k) => k.property_id === p)
  const only = (list: Tank[]) => (list.length === 1 ? list.map((k) => k.id) : [])
  const [place, setPlace] = useState<string | null>(start?.property_id ?? (places.length === 1 ? places[0]!.id : null))
  const [chosen, setChosen] = useState<string[]>(start ? [start.id] : only(tanksAt(place)))
  const [date, setDate] = useState('')
  const [time, setTime] = useState<TimeOfDay | null>(null)
  const [disinfection, setDisinfection] = useState(false)
  const [problem, setProblem] = useState<TankProblem | null>(null)
  const [note, setNote] = useState('')
  const [needTank, setNeedTank] = useState(false)
  const { busy, error, run } = useAction()
  const cleaning = kind === 'cleaning'
  const heading = t(cleaning ? 'ask_cleaning' : 'report_problem')
  const back = start ? `/tanks/${start.id}` : '/'

  if (!places.length) {
    return (
      <Page title={heading} back="/">
        <p>{t('need_tank_first')}</p>
        <Link className="primary" to={properties.length ? `/properties/${properties[0]!.id}/tanks/new` : '/properties/new'}>{t(properties.length ? 'add_tank' : 'add_property')}</Link>
      </Page>
    )
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (!chosen.length) return setNeedTank(true)
    void run(async () => {
      const r = await call<Request>('POST', '/requests', {
        kind, property_id: place, tank_ids: chosen, note: note.trim() || null,
        ...(cleaning ? { preferred_on: date, time_of_day: time, disinfection } : { problem }),
      })
      void go(`/requests/${r.id}`, { replace: true })
    })
  }
  return (
    <Page title={heading} back={back}>
      <form onSubmit={submit}>
        {places.length > 1 && <Choices legend={t('which_property')} name="property" value={place}
          options={places.map((p) => ({ value: p.id, label: p.name, note: p.district }))} onChange={(p) => { setPlace(p); setChosen(only(tanksAt(p))) }} />}
        {place && (cleaning ? (
          <fieldset>
            <legend>{t('which_tanks')}</legend>
            {tanksAt(place).map((k) => (
              <label key={k.id} className="check"><input type="checkbox" checked={chosen.includes(k.id)}
                onChange={(e) => { setNeedTank(false); setChosen(e.target.checked ? [...chosen, k.id] : chosen.filter((x) => x !== k.id)) }} />
                <span>{k.name} <span className="muted">({t(k.type)})</span></span></label>
            ))}
            {needTank && <div className="problem" role="alert"><p>{t('choose_tank')}</p></div>}
          </fieldset>
        ) : (
          <Choices legend={t('which_tank')} name="tank" value={chosen[0] ?? null} onChange={(k) => setChosen([k])}
            options={tanksAt(place).map((k) => ({ value: k.id, label: k.name, note: t(k.type) }))} />
        ))}
        {cleaning ? <>
          <Field label={t('preferred_day')}>{(p) => <input {...p} type="date" required min={daysFromToday(1)} max={daysFromToday(90)} value={date} onChange={(e) => setDate(e.target.value)} />}</Field>
          <Choices legend={t('preferred_time')} name="time" value={time} onChange={setTime} options={TIMES.map((v) => ({ value: v, label: t(v) }))} />
          <label className="check"><input type="checkbox" checked={disinfection} onChange={(e) => setDisinfection(e.target.checked)} /><span>{t('with_disinfection')}</span></label>
        </> : <>
          <Choices legend={t('what_problem')} name="problem" value={problem} onChange={setProblem} options={PROBLEMS.map((v) => ({ value: v, label: t(`problem_${v}`) }))} />
          <p className="notice">{t('stay_out')}</p>
        </>}
        <Field label={t(cleaning ? 'note' : 'describe')} hint={t(cleaning ? 'note_hint' : 'describe_hint')} optional={problem !== 'other'}>
          {(p) => <textarea {...p} rows={3} maxLength={500} required={problem === 'other'} value={note} onChange={(e) => setNote(e.target.value)} />}</Field>
        <Problem error={error} />
        <button className="primary" disabled={busy}>{t(cleaning ? 'send_request' : 'send_report')}</button>
        <p className="hint">{t(cleaning ? 'request_not_booking' : 'report_next')}</p>
      </form>
    </Page>
  )
}
