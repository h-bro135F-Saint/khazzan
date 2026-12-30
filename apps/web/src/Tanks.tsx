import { type FormEvent, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { type Band, call, type Material, type SizeBand, type Tank, type TankType } from './api'
import { formatDate, formatNumber, today, useText } from './i18n'
import { Due } from './Properties'
import { Actions } from './Requests'
import { Choices, Field, Loading, Page, Problem, Remove, TankPicture, useAction, useLoad } from './ui'

const MATERIALS: Material[] = ['plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown']

export function TankPage() {
  const { id } = useParams()
  const { t, lang } = useText()
  const go = useNavigate()
  const { data: k, error, reload, setData } = useLoad<Tank>(`/tanks/${id}`)
  const [editing, setEditing] = useState(false)
  const [when, setWhen] = useState('')
  const save = useAction()
  if (!k) return <Loading error={error} retry={reload} />
  const setReminder = (e: FormEvent) => {
    e.preventDefault()
    void save.run(async () => { setData(await call<Tank>('PUT', `/tanks/${k.id}/reminder`, { reminder_on: when || null })); setEditing(false) })
  }
  return (
    <Page title={k.name} back={`/properties/${k.property_id}`}>
      <div className={'tank-hero ' + k.type}>
        <TankPicture type={k.type} />
        <dl className="tag">
          <div><dt>{t('last_cleaned')}</dt><dd>{k.last_cleaned_on ? formatDate(lang, k.last_cleaned_on) : t('not_recorded')}</dd>
            {k.last_cleaned_source && <dd className="source">{t(k.last_cleaned_source === 'customer' ? 'by_customer' : 'by_job')}</dd>}</div>
          <div><dt>{t('next_cleaning')}</dt><dd><Due tank={k} /></dd>
            {k.reminder_source && <dd className="source">{t(`reminder_${k.reminder_source}`)}</dd>}</div>
        </dl>
      </div>
      <Actions tank={k.id} />
      {editing ? (
        <form onSubmit={setReminder} className="notice">
          <Field label={t('next_cleaning')} optional>{(p) => <input {...p} type="date" min={today()} value={when} onChange={(e) => setWhen(e.target.value)} />}</Field>
          <Problem error={save.error} />
          <div className="row"><button type="button" className="secondary" onClick={() => setEditing(false)}>{t('cancel')}</button><button className="primary" disabled={save.busy}>{t('save')}</button></div>
        </form>
      ) : <button type="button" className="secondary" onClick={() => { setWhen(k.reminder_on ?? ''); setEditing(true) }}>{t('change_date')}</button>}
      <dl className="facts">
        <div><dt>{t('tank_number')}</dt><dd><bdi dir="ltr">{k.tank_number}</bdi></dd></div>
        <div><dt>{t('tank_type')}</dt><dd>{t(k.type)}</dd></div>
        <div><dt>{t('size')}</dt><dd>{t(k.size_band)}{k.litres && <> ({formatNumber(k.litres)} {t('litres')})</>}</dd></div>
        <div><dt>{t('material')}</dt><dd>{t(k.material === 'unknown' ? 'unknown_value' : k.material)}</dd></div>
        {k.location_note && <div><dt>{t('location_note')}</dt><dd>{k.location_note}</dd></div>}
        {k.installed_year && <div><dt>{t('installed_year')}</dt><dd>{k.installed_year}</dd></div>}
      </dl>
      <Link className="secondary" to={`/tanks/${k.id}/edit`}>{t('edit_tank')}</Link>
      <Remove label={t('remove_tank')} ask={t('remove_tank_ask')}
        onRemove={async () => { await call('DELETE', `/tanks/${k.id}`); void go(`/properties/${k.property_id}`, { replace: true }) }} />
    </Page>
  )
}

export function TankForm() {
  const { id, tankId } = useParams()
  const tank = useLoad<Tank>(tankId ? `/tanks/${tankId}` : '/me')
  const bands = useLoad<{ items: SizeBand[] }>('/tank-size-bands')
  if (!bands.data || (tankId && !tank.data)) {
    return <Loading error={bands.error ?? (tankId && tank.error)} retry={() => { bands.reload(); tank.reload() }} />
  }
  return <TankFields bands={bands.data.items} initial={tankId ? tank.data : undefined} propertyId={id} />
}

function TankFields({ bands, initial: k, propertyId }: { bands: SizeBand[]; initial?: Tank; propertyId?: string }) {
  const { t } = useText()
  const go = useNavigate()
  const [name, setName] = useState(k?.name ?? '')
  const [type, setType] = useState<TankType | null>(k?.type ?? null)
  const [band, setBand] = useState<Band | null>(k?.size_band ?? null)
  const [litres, setLitres] = useState(k?.litres?.toString() ?? '')
  const [material, setMaterial] = useState<Material>(k?.material ?? 'unknown')
  const [note, setNote] = useState(k?.location_note ?? '')
  const [year, setYear] = useState(k?.installed_year?.toString() ?? '')
  const [cleaned, setCleaned] = useState(k?.last_cleaned_on ?? '')
  const { busy, error, run } = useAction()
  const verified = k?.last_cleaned_source === 'verified_job'
  const sizes = bands.filter((b) => b.type === type)
  const bandFor = (n: number, ty = type) =>
    bands.find((b) => b.type === ty && n >= b.min_litres && (b.max_litres === null || n <= b.max_litres))?.band
  const range = (b: SizeBand) => b.max_litres
    ? `${t('up_to')} ${formatNumber(b.max_litres)} ${t('litres')}` : `${t('over')} ${formatNumber(b.min_litres - 1)} ${t('litres')}`

  const submit = (e: FormEvent) => {
    e.preventDefault()
    void run(async () => {
      const body = {
        name, type, size_band: band, litres: litres ? Number(litres) : null, material, location_note: note.trim() || null,
        installed_year: year ? Number(year) : null, ...(verified ? {} : { last_cleaned_on: cleaned || null }),
      }
      const saved = k ? await call<Tank>('PATCH', `/tanks/${k.id}`, body) : await call<Tank>('POST', '/tanks', { ...body, property_id: propertyId })
      void go(`/tanks/${saved.id}`, { replace: true })
    })
  }
  return (
    <Page title={t(k ? 'edit_tank' : 'add_tank')} back={k ? `/tanks/${k.id}` : `/properties/${propertyId}`}>
      <form onSubmit={submit}>
        <Field label={t('tank_name')} hint={t('tank_name_hint')}>{(p) => <input {...p} required maxLength={80} value={name} onChange={(e) => setName(e.target.value)} />}</Field>
        <Choices legend={t('tank_type')} name="tank-type" value={type} options={[{ value: 'rooftop', label: t('rooftop') }, { value: 'ground', label: t('ground') }]}
          onChange={(v) => { setType(v); if (litres) setBand(bandFor(Number(litres), v) ?? band) }} />
        {type && <Choices legend={t('size')} name="size" value={band} options={sizes.map((b) => ({ value: b.band, label: t(b.band), note: range(b) }))}
          onChange={(v) => { setBand(v); if (litres && bandFor(Number(litres)) !== v) setLitres('') }} />}
        <Field label={t('litres_exact')} optional>{(p) => <input {...p} type="number" inputMode="numeric" min={100} max={1000000} step={1} value={litres}
          onChange={(e) => { setLitres(e.target.value); const b = bandFor(Number(e.target.value)); if (e.target.value && b) setBand(b) }} />}</Field>
        <Field label={t('material')}>{(p) => <select {...p} value={material} onChange={(e) => setMaterial(e.target.value as Material)}>{MATERIALS.map((m) => <option key={m} value={m}>{t(m)}</option>)}</select>}</Field>
        <Field label={t('last_cleaned')} hint={verified ? t('e_last_cleaned_verified') : t('last_cleaned_hint')} optional={!verified}>
          {(p) => <input {...p} type="date" max={today()} disabled={verified} value={cleaned} onChange={(e) => setCleaned(e.target.value)} />}</Field>
        <Field label={t('location_note')} hint={t('location_note_hint')} optional>{(p) => <input {...p} maxLength={200} value={note} onChange={(e) => setNote(e.target.value)} />}</Field>
        <Field label={t('installed_year')} optional>{(p) => <input {...p} type="number" inputMode="numeric" min={1950} max={Number(today().slice(0, 4))} value={year} onChange={(e) => setYear(e.target.value)} />}</Field>
        <Problem error={error} />
        <button className="primary" disabled={busy}>{t('save')}</button>
      </form>
    </Page>
  )
}
