import { type FormEvent, useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { call, type Property, type PropertyType, type Request, type Tank, type Zone } from './api'
import { Install } from './Install'
import { formatDate, tankCount, today, useText } from './i18n'
import { isPostalCode, type Point, parseLocation } from './location'
import { MapPicker } from './MapPicker'
import { Actions, RequestList } from './Requests'
import { Choices, Field, Loading, Page, Problem, Remove, TankPicture, useAction, useLoad } from './ui'

export const zoneName = (z: Zone, lang: string) => (lang === 'ar' ? z.name_ar : z.name_en)

export function PropertyList() {
  const { t, lang } = useText()
  const { data, error, reload } = useLoad<{ items: Property[] }>('/properties?limit=100')
  const requests = useLoad<{ items: Request[] }>('/requests?limit=3')
  if (!data) return <Loading error={error} retry={reload} />
  if (!data.items.length) {
    return (
      <Page title={t('no_properties')}>
        <p>{t('no_properties_hint')}</p>
        <div className="empty"><TankPicture type="rooftop" /><TankPicture type="ground" /></div>
        <Link className="primary" to="/properties/new">{t('add_property')}</Link>
        <Install />
      </Page>
    )
  }
  return (
    <Page title={t('home_title')}>
      <Actions />
      <Problem error={requests.error} retry={requests.reload} />
      {!!requests.data?.items.length && <section className="group">
        <h2>{t('requests')}</h2>
        <RequestList items={requests.data.items} />
        <Link to="/requests" className="text-link">{t('all_requests')}</Link>
      </section>}
      <h2>{t('properties')}</h2>
      <ul className="list">
        {data.items.map((p) => (
          <li key={p.id}>
            <Link to={`/properties/${p.id}`} className="list-link">
              <span className="list-title">{p.name}</span>
              <span>{t(p.type)}{lang === 'ar' ? '، ' : ', '}{p.district}</span>
              <span className="muted">{tankCount(lang, p.tank_count)}</span>
            </Link>
          </li>
        ))}
      </ul>
      <Link className="secondary" to="/properties/new">{t('add_property')}</Link>
      <Install />
    </Page>
  )
}

export function Due({ tank }: { tank: Tank }) {
  const { t, lang } = useText()
  if (!tank.reminder_on) return <span className="muted">{t('no_reminder')}</span>
  const late = tank.reminder_on <= today()
  return <span className={late ? 'due late' : 'due'}>{formatDate(lang, tank.reminder_on)}{late && ' '}{late && <strong>{t('overdue')}</strong>}</span>
}

export function PropertyPage() {
  const { id } = useParams()
  const { t, lang } = useText()
  const go = useNavigate()
  const property = useLoad<Property>(`/properties/${id}`)
  const tanks = useLoad<{ items: Tank[] }>(`/tanks?property_id=${id}&limit=100`)
  if (!property.data || !tanks.data) {
    return <Loading error={property.error ?? tanks.error} retry={() => { property.reload(); tanks.reload() }} />
  }
  const p = property.data
  return (
    <Page title={p.name} back="/my-tanks">
      <p>{t(p.type)}{lang === 'ar' ? '، ' : ', '}{p.district}{p.zone && <><br />{t('in_area')} {zoneName(p.zone, lang)}</>}</p>
      {p.access_notes && <p className="muted">{p.access_notes}</p>}
      <h2>{t('tanks')}</h2>
      {tanks.data.items.length === 0 ? <p>{t('no_tanks')}</p> : (
        <ul className="tanks">
          {tanks.data.items.map((k) => (
            <li key={k.id}>
              <Link to={`/tanks/${k.id}`} className={'tank ' + k.type}>
                <TankPicture type={k.type} />
                <span className="tank-text">
                  <span className="list-title">{k.name}</span>
                  <span>{t(k.type)}{lang === 'ar' ? '، ' : ', '}{t(k.size_band)}</span>
                  <span>{t('next_cleaning')}: <Due tank={k} /></span>
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
      <Link className="primary" to={`/properties/${p.id}/tanks/new`}>{t('add_tank')}</Link>
      <Link className="secondary" to={`/properties/${p.id}/edit`}>{t('edit_property')}</Link>
      <Remove label={t('remove_property')} ask={t('remove_property_ask')}
        onRemove={async () => { await call('DELETE', `/properties/${p.id}`); void go('/my-tanks', { replace: true }) }} />
    </Page>
  )
}

const TYPES: PropertyType[] = ['villa', 'apartment', 'building', 'other']
type Coverage = { available: boolean; zone: Zone | null }

export function PropertyForm() {
  const { id } = useParams()
  const existing = useLoad<Property>(id ? `/properties/${id}` : '/me')
  if (id && !existing.data) return <Loading error={existing.error} retry={existing.reload} />
  return <PropertyFields key={id ?? 'new'} initial={id ? existing.data : undefined} />
}

function PropertyFields({ initial }: { initial?: Property }) {
  const { t, lang } = useText()
  const go = useNavigate()
  const [name, setName] = useState(initial?.name ?? '')
  const [type, setType] = useState<PropertyType | null>(initial?.type ?? null)
  const [district, setDistrict] = useState(initial?.district ?? '')
  const [notes, setNotes] = useState(initial?.access_notes ?? '')
  const [place, setPlace] = useState(initial ? `${initial.latitude}, ${initial.longitude}` : '')
  const [placeError, setPlaceError] = useState<'location_bad' | 'location_postal' | 'location_denied' | 'location_need'>()
  const [coverage, setCoverage] = useState<Coverage>()
  const [joined, setJoined] = useState(false)
  const save = useAction()
  const area = useAction()
  const point = parseLocation(place)
  const { latitude, longitude } = point ?? {}

  useEffect(() => {
    setCoverage(undefined); setJoined(false)
    if (latitude === undefined || longitude === undefined) return
    let live = true
    const timer = setTimeout(() => {
      void area.run(async () => {
        const c = await call<Coverage>('GET', `/zones/check?latitude=${latitude}&longitude=${longitude}`)
        if (live) setCoverage(c)
      })
    }, 300)
    return () => { live = false; clearTimeout(timer) }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [latitude, longitude])

  const locate = () => {
    setPlaceError(undefined)
    if (!navigator.geolocation) return setPlaceError('location_denied')
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => setPlace(`${coords.latitude.toFixed(6)}, ${coords.longitude.toFixed(6)}`),
      () => setPlaceError('location_denied'), { enableHighAccuracy: true, timeout: 15000 },
    )
  }
  const badPlace = () => (isPostalCode(place) ? 'location_postal' : 'location_bad')
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (!point) return setPlaceError(place.trim() ? badPlace() : 'location_need')
    void save.run(async () => {
      const body = { name, type, district, ...(point as Point), access_notes: notes.trim() || null }
      const p = initial ? await call<Property>('PATCH', `/properties/${initial.id}`, body) : await call<Property>('POST', '/properties', body)
      void go(`/properties/${p.id}`, { replace: true })
    })
  }
  return (
    <Page title={t(initial ? 'edit_property' : 'add_property')} back={initial ? `/properties/${initial.id}` : '/my-tanks'}>
      <form onSubmit={submit}>
        <Field label={t('property_name')} hint={t('property_name_hint')}>{(p) => <input {...p} required maxLength={80} value={name} onChange={(e) => setName(e.target.value)} />}</Field>
        <Choices legend={t('property_type')} name="type" value={type} onChange={setType} options={TYPES.map((v) => ({ value: v, label: t(v) }))} />
        <fieldset>
          <legend>{t('location')}</legend>
          <button type="button" className="secondary" onClick={locate}>{t('use_location')}</button>
          <p>{t('map_hint')}</p>
          <MapPicker point={point} onPick={(p) => { setPlace(`${p.latitude}, ${p.longitude}`); setPlaceError(undefined) }} />
          <details>
            <summary>{t('location_link')}</summary>
            <Field label={t('location_paste')}>{(p) => <input {...p} dir="ltr" value={place} onChange={(e) => { setPlace(e.target.value); setPlaceError(undefined) }}
              onBlur={() => place.trim() && !point && setPlaceError(badPlace())} />}</Field>
          </details>
          {placeError && <div className="problem" role="alert"><p>{t(placeError)}</p></div>}
          <div aria-live="polite">
            {area.busy && <p className="muted">{t('checking')}</p>}
            <Problem error={area.error} />
            {coverage?.zone && <p className="good">{t('in_area')} {zoneName(coverage.zone, lang)}</p>}
            {coverage && !coverage.available && (
              <div className="notice">
                <h2>{joined ? t('joined') : t('not_yet')}</h2>
                <p>{t(joined ? 'joined_hint' : 'not_yet_hint')}</p>
                {!joined && <button type="button" className="primary" disabled={area.busy} onClick={() => area.run(async () => {
                  await call('POST', '/waiting-list', { ...point, city: null }); setJoined(true)
                })}>{t('join_list')}</button>}
              </div>
            )}
          </div>
        </fieldset>
        <Field label={t('district')}>{(p) => <input {...p} required maxLength={120} value={district} onChange={(e) => setDistrict(e.target.value)} />}</Field>
        <Field label={t('access_notes')} hint={t('access_hint')} optional>{(p) => <textarea {...p} rows={3} maxLength={500} value={notes} onChange={(e) => setNotes(e.target.value)} />}</Field>
        <Problem error={save.error} />
        <button className="primary" disabled={save.busy || coverage?.available === false}>{t('save')}</button>
      </form>
    </Page>
  )
}
