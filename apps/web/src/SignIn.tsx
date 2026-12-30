import { type FormEvent, useEffect, useState } from 'react'
import { Link } from 'react-router'
import { call, type Me, requestCode, type TestNumber, testNumbers, verifyCode } from './api'
import { useText } from './i18n'
import { Field, Problem, TankPicture, useAction } from './ui'

export const NOTICE_VERSION = 'draft-1'

export function SignIn({ onDone }: { onDone: () => Promise<void> }) {
  const { t, lang, setLang } = useText()
  const [phone, setPhone] = useState('')
  const [sentTo, setSentTo] = useState<string>()
  const [code, setCode] = useState('')
  const [samples, setSamples] = useState<TestNumber[]>([])
  const { busy, error, setError, run } = useAction()
  useEffect(() => { testNumbers().then(setSamples, () => {}) }, [])
  const send = (e: FormEvent) => {
    e.preventDefault()
    void run(async () => { setSentTo((await requestCode(phone)).phone); setCode('') })
  }
  const check = (e: FormEvent) => {
    e.preventDefault()
    void run(async () => { await verifyCode(sentTo!, code); await onDone() })
  }
  return (
    <div className="sign-in">
      <div className="sky">
        <button type="button" className="lang" lang={lang === 'ar' ? 'en' : 'ar'} onClick={() => setLang(lang === 'ar' ? 'en' : 'ar')}>{t('other_lang')}</button>
        <div><Link to="/" className="wordmark">{t('brand')}</Link><p className="tagline">{t('tagline')}</p></div>
        <TankPicture type="rooftop" />
      </div>
      <main>
        {!sentTo && <div className="group"><Link className="secondary" to="/report">{t('report_problem')}</Link><p className="hint">{t('report_open')}</p></div>}
        {!sentTo ? (
          <form onSubmit={send}>
            <h1 className="sr-only">{t('check_code')}</h1>
            <Field label={t('mobile')} hint={samples.length ? undefined : t('mobile_hint')}>
              {(p) => <input {...p} dir="ltr" type="tel" inputMode="tel" autoComplete="tel" placeholder="05x xxx xxxx" required value={phone} onChange={(e) => setPhone(e.target.value)} />}
            </Field>
            <Problem error={error} />
            <button className="primary" disabled={busy}>{t('send_code')}</button>
          </form>
        ) : (
          <form onSubmit={check}>
            <h1>{t('code_title')}</h1>
            <p>{t(samples.length ? 'code_for' : 'code_sent')} <bdi dir="ltr">{sentTo}</bdi></p>
            <Field label={t('code')}>
              {(p) => <input {...p} dir="ltr" className="code" inputMode="numeric" autoComplete="one-time-code" maxLength={6} autoFocus required value={code} onChange={(e) => setCode(e.target.value)} />}
            </Field>
            <Problem error={error} />
            <button className="primary" disabled={busy}>{t('check_code')}</button>
            <button type="button" className="text-button" onClick={() => { setSentTo(undefined); setError(undefined) }}>{t('change_number')}</button>
          </form>
        )}
        {samples.length > 0 && (
          <section className="notice">
            <h2>{t('test_sign_in')}</h2>
            <ul>{samples.map((s) => <li key={s.phone}><bdi dir="ltr">{s.phone}</bdi> {t('test_code')} <bdi dir="ltr">{s.code}</bdi></li>)}</ul>
          </section>
        )}
      </main>
    </div>
  )
}

export function Welcome({ me, onDone }: { me: Me; onDone: (me: Me) => void }) {
  const { t } = useText()
  const [name, setName] = useState(me.name ?? '')
  const [service, setService] = useState(false)
  const [marketing, setMarketing] = useState(false)
  const { busy, error, run } = useAction()
  const save = (e: FormEvent) => {
    e.preventDefault()
    void run(async () => {
      if (name.trim() !== me.name) await call('PATCH', '/me', { name })
      if (marketing) await call('POST', '/me/consents', { purpose: 'marketing', version: NOTICE_VERSION, given: true })
      onDone(await call<Me>('POST', '/me/consents', { purpose: 'service', version: NOTICE_VERSION, given: true }))
    })
  }
  return (
    <main>
      <h1>{t('welcome_title')}</h1>
      <form onSubmit={save}>
        <Field label={t('your_name')}>{(p) => <input {...p} autoComplete="name" maxLength={100} required value={name} onChange={(e) => setName(e.target.value)} />}</Field>
        <section className="notice"><h2>{t('consent_title')}</h2><p>{t('consent_text')}</p></section>
        <label className="check"><input type="checkbox" required checked={service} onChange={(e) => setService(e.target.checked)} /><span>{t('consent_service')}</span></label>
        <label className="check"><input type="checkbox" checked={marketing} onChange={(e) => setMarketing(e.target.checked)} /><span>{t('consent_marketing')} <span className="optional">({t('optional')})</span></span></label>
        <Problem error={error} />
        <button className="primary" disabled={busy}>{t('create_account')}</button>
      </form>
    </main>
  )
}
