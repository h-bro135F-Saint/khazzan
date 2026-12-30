import '@fontsource-variable/readex-pro'
import { lazy, StrictMode, Suspense, useCallback, useEffect, useMemo, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter, Link, Navigate, Route, Routes } from 'react-router'
import { ApiError, call, type Lang, type Me, resume, signOut, whenSignedOut } from './api'
import { LangContext, savedLang, saveLang, useText } from './i18n'
import { PropertyForm, PropertyList, PropertyPage } from './Properties'
import { ReportPage } from './Report'
import { RequestForm, RequestPage, RequestsPage } from './Requests'
import { SignIn, Welcome } from './SignIn'
import { AboutPage, ContactPage, HowPage, PrivacyPage, ServicesPage, SiteHome } from './site/Site'
import './styles.css'
import { TankForm, TankPage } from './Tanks'
import { Loading, Page, Problem, useAction } from './ui'

// Customers never download the team's page.
const TeamApp = lazy(() => import('./Team'))

function Account({ me, onSignOut }: { me: Me; onSignOut: () => void }) {
  const { t, lang, setLang } = useText()
  const { busy, error, run } = useAction()
  return (
    <Page title={t('account')} back="/">
      <dl className="facts">
        <div><dt>{t('your_name')}</dt><dd>{me.name}</dd></div>
        <div><dt>{t('mobile')}</dt><dd><bdi dir="ltr">{me.phone}</bdi></dd></div>
      </dl>
      <button type="button" className="secondary" lang={lang === 'ar' ? 'en' : 'ar'} onClick={() => setLang(lang === 'ar' ? 'en' : 'ar')}>{t('other_lang')}</button>
      <Link className="text-link" to="/about">{t('about_khazzan')}</Link>
      <Problem error={error} />
      <button type="button" className="text-button" disabled={busy} onClick={() => run(async () => { await signOut(); onSignOut() })}>{t('sign_out')}</button>
    </Page>
  )
}

/** Lets a returning customer wait for their tanks instead of seeing the company's front page first. */
const wasSignedIn = () => localStorage.getItem('khazzan_member') === '1'

function App() {
  const [lang, setLangState] = useState<Lang>(savedLang)
  // undefined: still finding out. null: signed out.
  const [me, setMe] = useState<Me | null>()
  const [error, setError] = useState<unknown>()

  const showLang = useCallback((l: Lang) => { saveLang(l); setLangState(l) }, [])
  const setLang = useCallback((l: Lang) => {
    showLang(l)
    if (me) call<Me>('PATCH', '/me', { language: l }).then(setMe, () => {})
  }, [me, showLang])
  const language = useMemo(() => ({ lang, setLang }), [lang, setLang])
  useEffect(() => { document.documentElement.lang = lang; document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr' }, [lang])

  const start = useCallback(async () => {
    setError(undefined)
    try { setMe((await resume()) ? await call<Me>('GET', '/me') : null) } catch (e) { setError(e) }
  }, [])
  useEffect(() => { whenSignedOut(() => setMe(null)); void start() }, [start])
  useEffect(() => { if (me !== undefined) localStorage.setItem('khazzan_member', me ? '1' : '') }, [me])
  const who = me ?? null
  const signedIn = async () => {
    try {
      const m = await call<Me>('GET', '/me')
      // Someone who picked a language on the sign-in page keeps it.
      setMe(m.language === lang ? m : await call<Me>('PATCH', '/me', { language: lang }))
    } catch (e) { if (e instanceof ApiError) throw e; setError(e) }
  }

  return (
    <LangContext value={language}>
      <Banner />
      <Routes>
        {/* The company's pages never wait for the sign-in service. */}
        <Route path="/services" element={<ServicesPage me={who} />} />
        <Route path="/how-we-work" element={<HowPage me={who} />} />
        <Route path="/about" element={<AboutPage me={who} />} />
        <Route path="/contact" element={<ContactPage me={who} />} />
        <Route path="/privacy" element={<PrivacyPage me={who} />} />
        {(me === null || (me === undefined && !wasSignedIn())) && <Route path="/" element={<SiteHome me={null} />} />}
        {me === undefined ? <Route path="*" element={<Loading error={error} retry={start} />} /> : <>
          <Route path="/report" element={<ReportPage me={me} />} />
          {/* Any other address asks for sign-in, then opens. /sign-in itself then leads home. */}
          <Route path="*" element={me === null ? <SignIn onDone={signedIn} />
            : !me.name || !me.consents.service ? <Welcome me={me} onDone={setMe} />
            : <SignedIn me={me} onSignOut={() => setMe(null)} />} />
        </>}
      </Routes>
    </LangContext>
  )
}

function SignedIn({ me, onSignOut }: { me: Me; onSignOut: () => void }) {
  return (
    <>
      <TopBar />
      <Routes>
        <Route path="/" element={<PropertyList />} />
        <Route path="/account" element={<Account me={me} onSignOut={onSignOut} />} />
        <Route path="/properties/new" element={<PropertyForm />} />
        <Route path="/properties/:id" element={<PropertyPage />} />
        <Route path="/properties/:id/edit" element={<PropertyForm />} />
        <Route path="/properties/:id/tanks/new" element={<TankForm />} />
        <Route path="/requests" element={<RequestsPage />} />
        <Route path="/requests/new" element={<RequestForm />} />
        <Route path="/requests/:id" element={<RequestPage />} />
        <Route path="/tanks/:id" element={<TankPage />} />
        <Route path="/tanks/:tankId/edit" element={<TankForm />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </>
  )
}
function Banner() { const { t } = useText(); return <p className="banner">{t('test_note')}</p> }
function TopBar() {
  const { t } = useText()
  return <nav className="top"><Link to="/" className="brand">{t('brand')}</Link><Link to="/account">{t('account')}</Link></nav>
}

createRoot(document.getElementById('root')!).render(
  <StrictMode><BrowserRouter><Routes>
    <Route path="/team/*" element={<Suspense><TeamApp /></Suspense>} />
    <Route path="*" element={<App />} />
  </Routes></BrowserRouter></StrictMode>)
