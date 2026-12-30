import { type FormEvent, useState } from 'react'
import { Link, useNavigate } from 'react-router'
import { type Band, call, type Me, type TankType, type TimeOfDay } from './api'
import { formatDate, type Key, useText } from './i18n'
import { saudiMobile } from './phone'
import { daysFromToday, TIMES } from './Requests'
import { NOTICE_VERSION } from './SignIn'
import { Frame, Head } from './site/Site'
import { PersonFields, PhoneField, Pick, startPerson, StepForm, useSizeLabel, useSteps } from './Steps'
import { Choices, Field, Problem, TankPicture, useAction } from './ui'

const STEPS: Key[] = ['step_tank', 'step_day', 'step_personal', 'step_check']
const TANKS: TankType[] = ['rooftop', 'ground']
const BANDS: Band[] = ['small', 'medium', 'large']

/** Asking for a cleaning. Open to everyone, like the problem report. The team calls to agree the day and the price. */
export function BookPage({ me }: { me: Me | null }) {
  const { t, lang } = useText()
  const go = useNavigate()
  const [person, setPerson] = useState(() => startPerson(me))
  // A tank that is asked for has a key here, with '' until its size is chosen.
  const [tanks, setTanks] = useState<Partial<Record<TankType, Band | ''>>>({})
  const [disinfection, setDisinfection] = useState(false)
  const [date, setDate] = useState('')
  const [time, setTime] = useState<TimeOfDay | null>(null)
  const [note, setNote] = useState('')
  const [badPhone, setBadPhone] = useState(false)
  const [sent, setSent] = useState<{ request_number: string; id: string | null }>()
  const { busy, error, setError, run } = useAction()
  const at = useSteps(STEPS.length, !!sent)
  const size = useSizeLabel()
  const comma = lang === 'ar' ? '، ' : ', '
  const chosen = TANKS.filter((k) => k in tanks)
  const tankName = (k: TankType) => t(k === 'rooftop' ? 'tank_rooftop' : 'tank_ground')

  const toggle = (k: TankType, on: boolean) => setTanks((now) => {
    const { [k]: _, ...rest } = now
    return on ? { ...rest, [k]: '' } : rest
  })
  const ready = [chosen.length > 0 && chosen.every((k) => tanks[k]), !!date && !!time,
    [person.first_name, person.last_name, person.contact_phone, person.city, person.district, person.address].every((v) => v.trim()), true][at.step - 1]!
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (at.step === 3 && !saudiMobile(person.contact_phone)) return setBadPhone(true)
    if (!at.last) { setError(undefined); return at.next() }
    void run(async () => {
      setSent(await call('POST', '/cleanings', {
        ...person, contact_email: person.contact_email.trim() || null, roof_size: tanks.rooftop ?? null, ground_size: tanks.ground ?? null,
        disinfection, preferred_on: date, time_of_day: time, note: note.trim() || null, privacy_version: NOTICE_VERSION,
      }))
      // Going back must not show the form again as if nothing was sent.
      void go('/book', { replace: true })
    })
  }

  return (
    <Frame title={t('book_title')} me={me}>
      <Head title={t('book_title')} intro={sent ? undefined : t('book_intro')} />
      <div className="wrap request-form">
        {sent ? <>
          <section className="notice">
            <h2 ref={at.title} tabIndex={-1}>{t('book_sent')}</h2>
            <p>{t('book_sent_hint')}</p>
            <dl className="facts">
              <div><dt>{t('request_number')}</dt><dd><bdi dir="ltr">{sent.request_number}</bdi></dd></div>
              <div><dt>{t('mobile')}</dt><dd><bdi dir="ltr">{saudiMobile(person.contact_phone)}</bdi></dd></div>
              <div><dt>{t('preferred_time')}</dt><dd>{formatDate(lang, date)}</dd><dd>{t(time!)}</dd></div>
            </dl>
          </section>
          <Link className="primary" to={sent.id ? `/requests/${sent.id}` : '/'}>{t(sent.id ? 'see_request' : 'back_home')}</Link>
        </> : (
          <StepForm steps={STEPS} at={at} heading="book_steps" ready={ready} busy={busy} send="send_request" onSubmit={submit}>
            {at.step === 1 && <>
              <fieldset>
                <legend>{t('which_tank')}</legend>
                <div className="choice-grid tank-choice">
                  {TANKS.map((k) => (
                    <label key={k}><input type="checkbox" checked={k in tanks} onChange={(e) => toggle(k, e.target.checked)} />
                      <TankPicture type={k} /><span className="choice-label">{tankName(k)}</span></label>
                  ))}
                </div>
                <p className="hint">{t('both_tanks_hint')}</p>
              </fieldset>
              {chosen.length > 0 && <div className="fields two">
                {chosen.map((k) => <Pick key={k} label={`${t('size')}: ${tankName(k)}`} value={tanks[k]!} options={BANDS} name={(b) => size(k, b)}
                  onChange={(b) => setTanks((now) => ({ ...now, [k]: b }))} />)}
              </div>}
              <label className="check"><input type="checkbox" checked={disinfection} onChange={(e) => setDisinfection(e.target.checked)} /><span>{t('with_disinfection')}</span></label>
            </>}
            {at.step === 2 && <>
              <div className="fields two"><Field label={t('preferred_day')} required>{(p) => <input {...p} type="date" required min={daysFromToday(1)} max={daysFromToday(90)} value={date} onChange={(e) => setDate(e.target.value)} />}</Field></div>
              <Choices legend={t('preferred_time')} name="time" value={time} onChange={setTime} options={TIMES.map((v) => ({ value: v, label: t(v) }))} />
            </>}
            {at.step === 3 && <>
              <PersonFields a={person} set={(k, v) => setPerson((now) => ({ ...now, [k]: v }))}>
                <PhoneField value={person.contact_phone} bad={badPhone} onChange={(v) => { setPerson((now) => ({ ...now, contact_phone: v })); setBadPhone(false) }} />
              </PersonFields>
              {badPhone && <div className="problem" role="alert"><p>{t('e_invalid_phone')}</p></div>}
              {person.city === 'other' && <p className="notice">{t('city_not_yet')}</p>}
            </>}
            {at.step === 4 && <>
              <dl className="lines">
                <div><dt>{t('tanks')}</dt>{chosen.map((k) => <dd key={k}>{tankName(k)}{comma}{size(k, tanks[k] as Band)}</dd>)}</div>
                <div><dt>{t('disinfection')}</dt><dd>{t(disinfection ? 'yes' : 'no')}</dd></div>
                <div><dt>{t('preferred_time')}</dt><dd>{formatDate(lang, date)}{comma}{t(time!)}</dd></div>
                <div><dt>{t('contact')}</dt><dd><bdi>{person.first_name} {person.last_name}</bdi></dd><dd><bdi dir="ltr">{saudiMobile(person.contact_phone)}</bdi></dd></div>
                <div><dt>{t('address')}</dt><dd>{t(person.city === 'other' ? 'city_other' : person.city as 'dammam')}{comma}<bdi>{person.district}</bdi></dd><dd><bdi>{person.address}</bdi></dd></div>
              </dl>
              <Field label={t('note')} hint={t('note_hint')} optional>{(p) => <textarea {...p} rows={3} maxLength={500} value={note} onChange={(e) => setNote(e.target.value)} />}</Field>
              <p className="hint">{t('request_not_booking')} {t('book_details_use')}</p>
              <Problem error={error} />
            </>}
          </StepForm>
        )}
      </div>
    </Frame>
  )
}
