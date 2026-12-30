import { type FormEvent, Fragment, useCallback, useEffect, useMemo, useState } from 'react'
import { Link, Navigate, Route, Routes, useLocation, useNavigate, useParams, useSearchParams } from 'react-router'
import { type Band, callTeam, type Lang, type Material, type PropertyType, type Request, type TankType } from './api'
import { formatDate, formatNumber, formatTime, LangContext, savedLang, saveLang, tankCount, useText } from './i18n'
import { requestTitle } from './Requests'
import { Field, Loading, Page, Problem, Remove, useAction, useLoad } from './ui'

type View = 'new' | 'confirmed' | 'closed'
type Status = Request['status']
type Row = Pick<Request, 'id' | 'request_number' | 'kind' | 'status' | 'problem' | 'preferred_on' | 'time_of_day' | 'created_at'>
  & { customer_name: string | null; district: string; tank_count: number }
type Listed = { counts: Record<View, number>; items: Row[] }
type Detail = Omit<Request, 'tanks' | 'property_id' | 'property_name'> & {
  /** Null when the report came from someone who wasn't signed in. */
  customer: { name: string | null; phone: string; language: Lang } | null
  property: { name: string; type: PropertyType; district: string; latitude: number; longitude: number; access_notes: string | null } | null
  tanks: { id: string; tank_number: string; name: string; type: TankType; size_band: Band; litres: number | null
    material: Material; location_note: string | null; last_cleaned_on: string | null }[]
}
const VIEWS: View[] = ['new', 'confirmed', 'closed']
const PAGE = 50
const viewOf = (s: Status): View => (s === 'new' || s === 'confirmed' ? s : 'closed')

export default function TeamApp() {
  const [lang, setLangState] = useState<Lang>(savedLang)
  const setLang = useCallback((l: Lang) => { saveLang(l); setLangState(l) }, [])
  const language = useMemo(() => ({ lang, setLang }), [lang, setLang])
  useEffect(() => { document.documentElement.lang = lang; document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr' }, [lang])
  return (
    <LangContext value={language}>
      <TeamBar />
      <Routes>
        <Route index element={<TeamRequests />} />
        <Route path="requests/:id" element={<TeamRequest />} />
        <Route path="sign-in" element={<TeamSignIn />} />
        <Route path="*" element={<Navigate to="/team" replace />} />
      </Routes>
    </LangContext>
  )
}

function TeamBar() {
  const { t, lang, setLang } = useText()
  const other = lang === 'ar' ? 'en' : 'ar'
  return (
    <nav className="top">
      <Link to="/team" className="brand">{t('team_brand')}</Link>
      <button type="button" className="text-button" lang={other} onClick={() => setLang(other)}>{t('other_lang')}</button>
    </nav>
  )
}

/** Loads for the team, and sends anyone signed out to the sign-in page. */
function useTeamLoad<T>(path: string) {
  const got = useLoad<T>(path, callTeam)
  const go = useNavigate()
  const out = isSignedOut(got.error)
  useEffect(() => { if (out) void go('/team/sign-in', { replace: true }) }, [out, go])
  return got
}
const isSignedOut = (e: unknown) => e instanceof Error && e.message === 'signed_out'

function TeamSignIn() {
  const { t } = useText()
  const go = useNavigate()
  const { hash } = useLocation()
  // The secret sits after #, so it is never sent to a server log.
  const [invite] = useState(() => new URLSearchParams(hash.slice(1)).get('invite'))
  const [name, setName] = useState('')
  const [password, setPassword] = useState('')
  const [again, setAgain] = useState('')
  const [differ, setDiffer] = useState(false)
  const { busy, error, run } = useAction()
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (invite && password !== again) return setDiffer(true)
    void run(async () => {
      await (invite ? callTeam('POST', '/accept', { invite, password }) : callTeam('POST', '/sign-in', { name, password }))
      void go('/team', { replace: true })
    })
  }
  return (
    <Page title={t(invite ? 'team_choose_password' : 'team_sign_in')}>
      <form key={invite ? 'invite' : 'sign-in'} onSubmit={submit}>
        {!invite && <Field label={t('team_name')}>{(p) => <input {...p} dir="ltr" autoComplete="username" autoCapitalize="none" maxLength={40} required value={name} onChange={(e) => setName(e.target.value)} />}</Field>}
        <Field label={t('password')} hint={invite ? t('password_hint') : undefined}>
          {(p) => <input {...p} dir="ltr" type="password" autoComplete={invite ? 'new-password' : 'current-password'} minLength={invite ? 12 : undefined} maxLength={200} required
            value={password} onChange={(e) => { setPassword(e.target.value); setDiffer(false) }} />}</Field>
        {invite && <Field label={t('password_again')}>
          {(p) => <input {...p} dir="ltr" type="password" autoComplete="new-password" maxLength={200} required value={again} onChange={(e) => { setAgain(e.target.value); setDiffer(false) }} />}</Field>}
        {differ && <div className="problem" role="alert"><p>{t('passwords_differ')}</p></div>}
        <Problem error={error} />
        <button className="primary" disabled={busy}>{t(invite ? 'save_password' : 'check_code')}</button>
      </form>
    </Page>
  )
}

function TeamRequests() {
  const { t, lang } = useText()
  const go = useNavigate()
  const [query] = useSearchParams()
  const view = VIEWS.find((v) => v === query.get('view')) ?? 'new'
  const start = Math.max(0, Math.floor(Number(query.get('from')) || 0))
  const { data, error, reload } = useTeamLoad<Listed>(`/requests?view=${view}&limit=${PAGE}&offset=${start}`)
  const { busy, error: outError, run } = useAction()
  return (
    <Page title={t('team_requests')}>
      <nav className="tabs" aria-label={t('team_requests')}>
        {VIEWS.map((v) => (
          <Link key={v} to={`/team?view=${v}`} aria-current={v === view ? 'page' : undefined}>
            {t(`view_${v}`)}{data && <span className="count">{formatNumber(data.counts[v])}</span>}
          </Link>
        ))}
      </nav>
      {!data ? <Waiting error={error} retry={reload} /> : <>
        {data.items.length ? (
          <ul className="list">
            {data.items.map((r) => (
              <li key={r.id}>
                <Link to={`/team/requests/${r.id}`} className="list-link">
                  <span className="list-row"><span className="list-title">{t(requestTitle(r))}</span>
                    {view === 'closed' ? <span className={'status ' + r.status}>{t(`status_${r.status}`)}</span>
                      : <bdi dir="ltr" className="muted">{r.request_number}</bdi>}</span>
                  <span><Parts of={[r.customer_name, r.district, tankCount(lang, r.tank_count)]} /></span>
                  {r.preferred_on && <span>{t('wants')} <Parts of={[formatDate(lang, r.preferred_on), t(r.time_of_day!)]} /></span>}
                  <span className="muted">{t('sent')} {formatTime(lang, r.created_at)}</span>
                </Link>
              </li>
            ))}
          </ul>
        ) : <p>{t(`none_${view}`)}</p>}
        {(start > 0 || data.counts[view] > start + PAGE) && (
          <div className="row">
            {start > 0 && <Link className="secondary" to={`/team?view=${view}&from=${Math.max(0, start - PAGE)}`}>{t('previous')}</Link>}
            {data.counts[view] > start + PAGE && <Link className="secondary" to={`/team?view=${view}&from=${start + PAGE}`}>{t('next')}</Link>}
          </div>
        )}
        <button type="button" className="secondary" onClick={reload}>{t('refresh')}</button>
      </>}
      <Problem error={outError} />
      <button type="button" className="text-button" disabled={busy}
        onClick={() => run(async () => { await callTeam('POST', '/sign-out'); void go('/team/sign-in', { replace: true }) })}>{t('sign_out')}</button>
    </Page>
  )
}

/** A list in one line. Each part keeps its own direction, so Arabic names read right in English. */
function Parts({ of }: { of: (string | null)[] }) {
  const { lang } = useText()
  return of.filter(Boolean).map((s, i) => <Fragment key={i}>{i > 0 && (lang === 'ar' ? '، ' : ', ')}<bdi>{s}</bdi></Fragment>)
}

function Waiting({ error, retry }: { error: unknown; retry: () => void }) {
  const { t } = useText()
  return error && !isSignedOut(error) ? <Problem error={error} retry={retry} /> : <p role="status" className="muted">{t('loading')}</p>
}

function TeamRequest() {
  const { id } = useParams()
  const { t, lang } = useText()
  const { data: r, error, reload, setData } = useTeamLoad<Detail>(`/requests/${id}`)
  const step = useAction()
  const go = useNavigate()
  if (!r) return isSignedOut(error) ? null : <Loading error={error} retry={reload} />

  const move = async (to: Status) => {
    try { setData(await callTeam<Detail>('POST', `/requests/${r.id}/status`, { seen: r.status, to })) } catch (e) {
      if (isSignedOut(e)) return void go('/team/sign-in', { replace: true })
      // Someone was faster: show what is true now, and say so.
      if (e instanceof Error && e.message === 'request_changed') setData(await callTeam<Detail>('GET', `/requests/${r.id}`))
      throw e
    }
  }
  const { customer, property } = r
  // The person named in the report comes first. The account's own details are the fallback.
  const contact = { name: r.contact_name ?? customer?.name, phone: r.contact_phone ?? customer?.phone }
  return (
    <Page title={t(requestTitle(r))} back={`/team?view=${viewOf(r.status)}`}>
      <p className="list-row"><bdi dir="ltr">{r.request_number}</bdi><span className={'status ' + r.status}>{t(`status_${r.status}`)}</span></p>
      <Problem error={step.error} />
      <section className="notice">
        <h2>{contact.name ?? t('customer')}</h2>
        <a className="primary" href={`tel:${contact.phone}`}>{t('call')} <bdi dir="ltr">{contact.phone}</bdi></a>
        {customer && contact.phone !== customer.phone && <p>{t('customer')}: <bdi>{customer.name}</bdi> <a href={`tel:${customer.phone}`}><bdi dir="ltr">{customer.phone}</bdi></a></p>}
        {r.contact_email && <a className="text-link" href={`mailto:${r.contact_email}`}><bdi dir="ltr">{r.contact_email}</bdi></a>}
        <p>{customer ? `${t('speaks')} ${t(customer.language === 'ar' ? 'arabic' : 'english')}` : t('not_checked')}</p>
      </section>
      <dl className="facts">
        {r.preferred_on && <div><dt>{t('wants')}</dt><dd>{formatDate(lang, r.preferred_on)}</dd><dd>{t(r.time_of_day!)}</dd></div>}
        {r.kind === 'cleaning' && <div><dt>{t('disinfection')}</dt><dd>{t(r.disinfection ? 'yes' : 'no')}</dd></div>}
        {r.requester && <div><dt>{t('requester')}</dt><dd>{t(`requester_${r.requester}`)}</dd></div>}
        <div><dt>{t('sent')}</dt><dd>{formatTime(lang, r.created_at)}</dd></div>
      </dl>
      {r.note && <div><h2>{t('note')}</h2><p className="written">{r.note}</p></div>}
      {r.photos.length > 0 && <section className="group">
        <h2>{t('photos')}</h2>
        <ul className="photos">{r.photos.map((p, i) => {
          const src = `/api/v1/team/requests/${r.id}/photos/${p}`
          return <li key={p}><a href={src} target="_blank" rel="noreferrer"><img src={src} alt={`${t('photo')} ${i + 1}`} /></a></li>
        })}</ul>
      </section>}
      <section>
        <h2>{t(property ? 'property' : 'address')}</h2>
        <p><Parts of={property ? [property.name, t(property.type), property.district] : [r.city && t(r.city === 'other' ? 'city_other' : r.city), r.district]} /></p>
        {r.address && <p className="written">{t('address')}: <bdi>{r.address}</bdi></p>}
        {property?.access_notes && <p className="written">{t('access_notes')}: <bdi>{property.access_notes}</bdi></p>}
        {property && <a className="text-link" target="_blank" rel="noreferrer" href={`https://www.google.com/maps/search/?api=1&query=${property.latitude},${property.longitude}`}>{t('open_map')}</a>}
      </section>
      <section>
        <h2>{t('tanks')}</h2>
        <ul className="list">
          {!r.tanks.length && r.tank_type && <li className="team-tank"><span className="list-title">{t(r.tank_type === 'rooftop' ? 'tank_rooftop' : 'tank_ground')}</span>
            <span><Parts of={[r.size_band && t(r.size_band), t(!r.material || r.material === 'unknown' ? 'material_unknown' : r.material)]} /></span></li>}
          {r.ground_size_band && <li className="team-tank"><span className="list-title">{t('tank_ground')}</span>
            <span><Parts of={[t(r.ground_size_band), t('material_unknown')]} /></span></li>}
          {r.tanks.map((k) => (
            <li key={k.id} className="team-tank">
              <span className="list-row"><span className="list-title">{k.name}</span><bdi dir="ltr" className="muted">{k.tank_number}</bdi></span>
              <span><Parts of={[t(k.type), k.litres ? `${formatNumber(k.litres)} ${t('litres')}` : t(k.size_band), t(k.material === 'unknown' ? 'material_unknown' : k.material)]} /></span>
              {k.location_note && <span>{k.location_note}</span>}
              <span className="muted">{t('last_cleaned')}: {k.last_cleaned_on ? formatDate(lang, k.last_cleaned_on) : t('not_recorded')}</span>
            </li>
          ))}
        </ul>
      </section>
      {viewOf(r.status) !== 'closed' && (
        <section className="group" key={r.status}>
          {r.status === 'new' ? <>
            <button type="button" className="primary" disabled={step.busy} onClick={() => step.run(() => move('confirmed'))}>{t('mark_confirmed')}</button>
            <p className="hint">{t('mark_confirmed_hint')}</p>
          </> : <button type="button" className="secondary" disabled={step.busy} onClick={() => step.run(() => move('new'))}>{t('back_to_new')}</button>}
          <Remove label={t('mark_done')} ask={t('mark_done_ask')} confirm={t('mark_done')} stay={t('back')} tone="primary" onRemove={() => step.run(() => move('done'))} />
          <Remove label={t('cancel_request')} ask={t('team_cancel_ask')} confirm={t('cancel_request')} onRemove={() => step.run(() => move('cancelled'))} />
        </section>
      )}
    </Page>
  )
}
