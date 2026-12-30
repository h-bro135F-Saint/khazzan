import L from 'leaflet'
import 'leaflet/dist/leaflet.css'
import { useEffect, useRef } from 'react'
import { useText } from './i18n'
import type { Point } from './location'

// Map centres only; they never become a property's location by themselves.
const CITIES = [
  { key: 'dammam', at: [26.434, 50.104] },
  { key: 'khobar', at: [26.284, 50.208] },
  { key: 'dhahran', at: [26.29, 50.114] },
] as const
const PIN = L.divIcon({
  className: 'pin', iconSize: [36, 46], iconAnchor: [18, 45],
  html: '<svg viewBox="0 0 36 46" aria-hidden="true"><path d="M18 45C8 32 2 26 2 17a16 16 0 0 1 32 0c0 9-6 15-16 28z" fill="#C2410C" stroke="#fff" stroke-width="2"/><circle cx="18" cy="17" r="6" fill="#fff"/></svg>',
})

/** Tap anywhere to place the pin. With a keyboard: arrows move the map, Enter places the pin in the middle. */
export function MapPicker({ point, onPick }: { point: Point | null; onPick: (p: Point) => void }) {
  const { t } = useText()
  const box = useRef<HTMLDivElement>(null)
  const map = useRef<L.Map>(null)
  const pin = useRef<L.Marker>(null)
  const pick = useRef(onPick)
  pick.current = onPick

  useEffect(() => {
    const m = L.map(box.current!, { scrollWheelZoom: false, attributionControl: false }).setView([26.35, 50.13], 11)
    L.control.attribution({ prefix: false }).addTo(m)
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">OpenStreetMap</a>',
    }).addTo(m)
    const choose = (at: L.LatLng) => {
      const p = at.wrap()
      pick.current({ latitude: Number(p.lat.toFixed(6)), longitude: Number(p.lng.toFixed(6)) })
    }
    m.on('click', (e) => choose(e.latlng))
    m.on('keydown', (e) => {
      if (e.originalEvent.key !== 'Enter' || e.originalEvent.target !== m.getContainer()) return
      e.originalEvent.preventDefault()
      choose(m.getCenter())
    })
    map.current = m
    return () => { m.remove(); map.current = null; pin.current = null }
  }, [])

  const { latitude, longitude } = point ?? {}
  useEffect(() => {
    const m = map.current!
    if (latitude === undefined || longitude === undefined) {
      pin.current?.remove(); pin.current = null
      return
    }
    const at = L.latLng(latitude, longitude)
    if (pin.current) pin.current.setLatLng(at)
    else pin.current = L.marker(at, { icon: PIN, interactive: false, keyboard: false }).addTo(m)
    // Come close enough to see the building, so a rough first tap is easy to correct.
    if (m.getZoom() < 17 || !m.getBounds().contains(at)) m.setView(at, 17)
  }, [latitude, longitude])

  return (
    <div className="map-picker">
      <div className="cities">
        {CITIES.map((c) => <button key={c.key} type="button" onClick={() => map.current?.setView([...c.at], 14)}>{t(c.key)}</button>)}
      </div>
      <div ref={box} className="map" dir="ltr" role="application" aria-label={t('map_label')} />
    </div>
  )
}
