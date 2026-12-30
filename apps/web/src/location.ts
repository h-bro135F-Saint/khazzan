const DIGITS = '٠١٢٣٤٥٦٧٨٩'
export type Point = { latitude: number; longitude: number }

const latinDigits = (raw: string) => raw.trim().replace(/[٠-٩]/g, (d) => String(DIGITS.indexOf(d)))

/** A Saudi postal code: 5 digits, or 9 with the additional number. It covers a whole area, so it can't place a pin. */
export const isPostalCode = (raw: string) => /^\d{5}([\s-]?\d{4})?$/.test(latinDigits(raw))

/** Reads "26.43, 50.10", or a full Google or Apple map link that holds the coordinates. */
export function parseLocation(raw: string): Point | null {
  let s = latinDigits(raw).replace(/٫/g, '.').replace(/،/g, ',')
  try { s = decodeURIComponent(s) } catch { /* not encoded */ }
  const n = String.raw`(-?\d{1,3}(?:\.\d+)?)`
  const m = s.match(new RegExp(`!3d${n}!4d${n}`))
    ?? s.match(new RegExp(`[?&](?:q|ll|query|destination)=(?:loc:)?${n},\\s*${n}`))
    ?? s.match(new RegExp(`@${n},${n}`))
    ?? s.match(new RegExp(`^${n}\\s*[,\\s]\\s*${n}$`))
  if (!m) return null
  const latitude = Number(m[1]), longitude = Number(m[2])
  return Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180 ? { latitude, longitude } : null
}
