import { type ReactNode, useEffect, useState } from 'react'
import { Link, NavLink, useLocation } from 'react-router'
import type { Me } from '../api'
import { useText } from '../i18n'
import { TankPicture } from '../ui'
import { company } from './company'
import { House, OpenTank } from './drawings'
import './site.css'
import { words } from './words'

const PAGES = [['/services', 'services'], ['/how-we-work', 'how'], ['/about', 'about'], ['/contact', 'contact']] as const
const useWords = () => words[useText().lang]

export function Frame({ title, me, children }: { title?: string; me: Me | null; children: ReactNode }) {
  const { t, lang, setLang } = useText()
  const w = useWords()
  const { pathname } = useLocation()
  const [open, setOpen] = useState(false)
  useEffect(() => { document.title = title ? `${title} | ${t('brand')}` : `${t('brand')} | ${w.hero.title}` }, [title, t, w])
  useEffect(() => { setOpen(false); window.scrollTo(0, 0) }, [pathname])
  return (
    <div className="site">
      <a className="skip" href="#page">{w.nav.skip}</a>
      <header className={title ? 'site-bar' : 'site-bar on-sky'} onKeyDown={(e) => { if (e.key === 'Escape') setOpen(false) }}>
        <Link to="/" className="site-brand">{t('brand')}</Link>
        <Link to="/book" className="book-link">{w.nav.book}</Link>
        {me && <Link to="/my-tanks" className="tanks-link">{w.nav.my_tanks}</Link>}
        <button type="button" className="menu-button" aria-expanded={open} aria-controls="site-menu" onClick={() => setOpen(!open)}>{w.nav.menu}</button>
        <nav id="site-menu" className={open ? 'open' : undefined} aria-label={w.nav.main}>
          <NavLink to="/book" className="menu-only">{w.ask}</NavLink>
          <NavLink to="/report" className="menu-only">{w.report}</NavLink>
          {PAGES.map(([to, k]) => <NavLink key={to} to={to}>{w.nav[k]}</NavLink>)}
          {!me && <Link to="/sign-in">{w.nav.sign_in}</Link>}
          <button type="button" lang={lang === 'ar' ? 'en' : 'ar'} onClick={() => setLang(lang === 'ar' ? 'en' : 'ar')}>{t('other_lang')}</button>
        </nav>
      </header>
      <div id="page" role="main" tabIndex={-1}>{children}</div>
      <footer className="site-foot">
        <div className="wrap">
          <div><p className="site-brand">{t('brand')}</p><p>{w.foot.line}</p></div>
          <nav aria-label={w.foot.pages}>
            {PAGES.map(([to, k]) => <Link key={to} to={to}>{w.nav[k]}</Link>)}
            <Link to="/privacy">{w.foot.privacy}</Link>
          </nav>
          <nav aria-label={w.foot.reach}><Link to="/book">{w.ask}</Link><Link to="/report">{w.report}</Link></nav>
        </div>
      </footer>
    </div>
  )
}

function Actions() {
  const w = useWords()
  return <div className="site-actions"><Link className="primary" to="/book">{w.ask}</Link><Link className="secondary" to="/report">{w.report}</Link></div>
}
const Pairs = ({ list, className }: { list: string[][]; className: string }) =>
  <dl className={className}>{list.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}</dl>
const Sequence = ({ list }: { list: string[][] }) =>
  <ol className="sequence">{list.map(([k, v]) => <li key={k}><h3>{k}</h3><p>{v}</p></li>)}</ol>
export function Head({ title, intro }: { title: string; intro?: string }) {
  return <div className="site-head"><div className="wrap"><h1>{title}</h1>{intro && <p>{intro}</p>}</div></div>
}

function Visit({ title }: { title: string }) {
  const { visit: v } = useWords()
  const [step, setStep] = useState(0)
  const last = step === v.steps.length - 1
  return (
    <section className="visit">
      <div className="wrap">
        <div className="visit-head"><h2>{title}</h2><p>{v.text}</p></div>
        <OpenTank step={step + 1} />
        <div className="visit-steps">
          <ol>
            {v.steps.map((s, i) => (
              <li key={i} className={i === step ? 'now' : undefined}>
                <button type="button" aria-expanded={i === step} onClick={() => setStep(i)}><span className="n">{i + 1}</span>{s.name}</button>
                {i === step && <p>{s.text}</p>}
              </li>
            ))}
          </ol>
          <button type="button" className="visit-next" onClick={() => setStep(last ? 0 : step + 1)}>{last ? v.again : v.next}</button>
        </div>
      </div>
    </section>
  )
}

function Closing() {
  const { close } = useWords()
  return <section className="closing"><div className="wrap"><div><h2>{close.title}</h2><p>{close.text}</p></div><Actions /></div></section>
}

export function SiteHome({ me }: { me: Me | null }) {
  const w = useWords()
  return (
    <Frame me={me}>
      <section className="hero">
        <div className="wrap">
          <div className="hero-words"><h1>{w.hero.title}</h1><p>{w.hero.text}</p><Actions /></div>
          <p className="hero-where">{w.hero.where}</p>
          <House label={w.hero.picture} />
        </div>
      </section>
      <section className="wrap offer">
        <h2>{w.offer.title}</h2>
        <div className="two-tanks">
          <div className="rooftop"><div><h3>{w.offer.roof}</h3><p>{w.offer.roof_text}</p></div><TankPicture type="rooftop" /></div>
          <div className="ground"><div><h3>{w.offer.ground}</h3><p>{w.offer.ground_text}</p></div><TankPicture type="ground" /></div>
        </div>
        <Link className="text-link" to="/services">{w.offer.all}</Link>
      </section>
      <Visit title={w.visit.title} />
      <section className="wrap record">
        <div><h2>{w.record.title}</h2><p>{w.record.text}</p></div>
        <figure className="record-tag">
          <figcaption>{w.record.example}</figcaption>
          <h3>{w.record.tank}</h3>
          <p className="muted">{w.record.number} <bdi dir="ltr">KZ-000000</bdi></p>
          <Pairs list={w.record.rows} className="lines" />
        </figure>
      </section>
      <Closing />
    </Frame>
  )
}

export function ServicesPage({ me }: { me: Me | null }) {
  const { services: s } = useWords()
  return (
    <Frame title={s.title} me={me}>
      <Head title={s.title} intro={s.intro} />
      <div className="wrap service-list">
        {s.list.map((x) => (
          <section key={x.name}><h2>{x.name}</h2><div><p>{x.text}</p><ul className="ticks">{x.points.map((p) => <li key={p}>{p}</li>)}</ul></div></section>
        ))}
      </div>
      <section className="band"><div className="wrap split"><h2>{s.who_title}</h2><Pairs list={s.who} className="plain" /></div></section>
      <section className="wrap split block"><h2>{s.later_title}</h2><p className="reading">{s.later}</p></section>
      <Closing />
    </Frame>
  )
}

export function HowPage({ me }: { me: Me | null }) {
  const { how: h } = useWords()
  return (
    <Frame title={h.title} me={me}>
      <Head title={h.title} intro={h.intro} />
      <section className="wrap block"><h2>{h.before_title}</h2><Sequence list={h.before} /></section>
      <Visit title={h.visit_title} />
      <section className="wrap block"><h2>{h.after_title}</h2><Sequence list={h.after} /></section>
      <section className="band"><div className="wrap split"><h2>{h.check_title}</h2><ul className="ticks">{h.check.map((c) => <li key={c}>{c}</li>)}</ul></div></section>
      <section className="wrap block"><div className="danger-note"><h2>{h.safe_title}</h2><p>{h.safe}</p></div></section>
      <Closing />
    </Frame>
  )
}

export function AboutPage({ me }: { me: Me | null }) {
  const w = useWords()
  const a = w.about
  return (
    <Frame title={a.title} me={me}>
      <Head title={a.title} intro={a.intro} />
      <section className="wrap split block"><h2>{a.why_title}</h2><div className="reading">{a.why.map((p) => <p key={p}>{p}</p>)}</div></section>
      <section className="vision"><div className="wrap">
        <div><h2>{a.vision_title}</h2><p className="big">{a.vision}</p></div>
        <div><h2>{a.mission_title}</h2><p>{a.mission}</p></div>
      </div></section>
      <section className="wrap split block"><h2>{a.promise_title}</h2><Pairs list={a.promises} className="plain" /></section>
      <section className="band"><div className="wrap split"><h2>{a.where_title}</h2><div><Pairs list={a.where} className="plain" /><p className="muted">{a.where_note}</p></div></div></section>
      <section className="wrap split block"><h2>{a.facts_title}</h2>
        <Pairs className="lines" list={[[a.name, a.name_value], [a.field, a.field_value], [a.region, a.region_value], [a.registration, company.registration ?? w.contact.soon]]} />
      </section>
      <Closing />
    </Frame>
  )
}

export function ContactPage({ me }: { me: Me | null }) {
  const w = useWords()
  const c = w.contact
  const links = { phone: `tel:${company.phone}`, whatsapp: `https://wa.me/${company.whatsapp?.replace(/\D/g, '')}`, email: `mailto:${company.email}` }
  return (
    <Frame title={c.title} me={me}>
      <Head title={c.title} intro={c.intro} />
      <section className="wrap ways">
        <div><Link className="primary" to="/book">{w.ask}</Link><p>{c.ask_text}</p></div>
        <div><Link className="secondary" to="/report">{w.report}</Link><p>{c.report_text}</p></div>
        <dl className="lines">
          {(['phone', 'whatsapp', 'email'] as const).map((k) => <div key={k}><dt>{c[k]}</dt><dd>{company[k] ? <a href={links[k]}><bdi dir="ltr">{company[k]}</bdi></a> : c.soon}</dd></div>)}
          <div><dt>{c.address}</dt><dd>{company.address ?? c.soon}</dd></div>
        </dl>
      </section>
      <section className="band"><div className="wrap split"><h2>{c.questions_title}</h2>
        <div className="questions">{c.questions.map(([q, a]) => <details key={q}><summary>{q}</summary><p>{a}</p></details>)}</div>
      </div></section>
    </Frame>
  )
}

export function PrivacyPage({ me }: { me: Me | null }) {
  const { privacy: p } = useWords()
  return <Frame title={p.title} me={me}><Head title={p.title} intro={p.intro} /><section className="wrap block"><Pairs list={p.list} className="plain" /></section></Frame>
}
