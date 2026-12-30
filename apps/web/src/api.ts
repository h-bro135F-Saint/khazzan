export type Lang = 'ar' | 'en'
export type Me = {
  id: string; phone: string; name: string | null; language: Lang
  role: string; consents: Partial<Record<'service' | 'marketing', string>>
}
export type Zone = { id: number; name_ar: string; name_en: string }
export type PropertyType = 'villa' | 'apartment' | 'building' | 'other'
export type Property = {
  id: string; name: string; type: PropertyType; district: string; latitude: number; longitude: number
  access_notes: string | null; zone: Zone | null; tank_count: number
}
export type TankType = 'rooftop' | 'ground'
export type Band = 'small' | 'medium' | 'large'
export type Material = 'plastic' | 'fiberglass' | 'concrete' | 'steel' | 'other' | 'unknown'
export type Tank = {
  id: string; tank_number: string; property_id: string; name: string; type: TankType; size_band: Band
  litres: number | null; material: Material; location_note: string | null; installed_year: number | null
  last_cleaned_on: string | null; last_cleaned_source: 'customer' | 'verified_job' | null
  reminder_on: string | null; reminder_source: 'default' | 'customer' | 'technician' | null
}
export type SizeBand = { type: TankType; band: Band; min_litres: number; max_litres: number | null }
export type TimeOfDay = 'morning' | 'afternoon' | 'evening'
export type TankProblem = 'leak' | 'dirty' | 'smell' | 'cover' | 'other'
export type City = 'dammam' | 'khobar' | 'dhahran' | 'other'
export type Requester = 'owner' | 'tenant' | 'manager'
export type Request = {
  id: string; request_number: string; kind: 'cleaning' | 'problem'; status: 'new' | 'confirmed' | 'done' | 'cancelled'
  /** Reports sent without a saved tank have no property_id and no tanks. The tank is described in the fields below. */
  property_id: string | null; property_name: string; preferred_on: string | null; time_of_day: TimeOfDay | null
  disinfection: boolean; problem: TankProblem | null; note: string | null; created_at: string
  contact_name: string | null; contact_phone: string | null; address: string | null
  contact_email: string | null; city: City | null; district: string | null; requester: Requester | null
  tank_type: TankType | null; size_band: Band | null; ground_size_band: Band | null; material: Material | null
  /** Ids, in order. */
  photos: string[]
  tanks: { id: string; name: string; type: TankType }[]
}
type Session = { access_token: string; expires_in: number }

export class ApiError extends Error {
  constructor(public code: string, public fields: string[] = []) { super(code) }
}

// The access token lives in memory only. The long-lived one is in a cookie
// that scripts cannot read, so a reload signs back in through /auth/refresh.
let token: string | null = null
let refreshing: Promise<boolean> | null = null
let onSignedOut = () => {}
export const whenSignedOut = (f: () => void) => { onSignedOut = f }

async function send(method: string, path: string, body?: unknown): Promise<Response> {
  try {
    return await fetch('/api/v1' + path, {
      method,
      headers: {
        ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
        ...(token ? { Authorization: 'Bearer ' + token } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    })
  } catch {
    throw new ApiError('offline')
  }
}

async function read<T>(r: Response): Promise<T> {
  if (r.status === 204) return undefined as T
  const data = await r.json().catch(() => null)
  if (!r.ok) throw new ApiError(data?.error?.code ?? 'try_again', data?.error?.fields)
  return data as T
}

export function resume(): Promise<boolean> {
  refreshing ??= (async () => {
    try {
      const r = await send('POST', '/auth/refresh')
      if (r.status === 401) { token = null; return false }
      token = (await read<Session>(r)).access_token
      return true
    } finally { refreshing = null }
  })()
  return refreshing
}

export const call = async <T>(method: string, path: string, body?: unknown) => read<T>(await signedIn(method, path, body))

/** A photo as an address the page can show. Release it with URL.revokeObjectURL. */
export async function loadPhoto(path: string): Promise<string> {
  const r = await signedIn('GET', path)
  if (!r.ok) await read(r)
  return URL.createObjectURL(await r.blob())
}

async function signedIn(method: string, path: string, body?: unknown): Promise<Response> {
  let r = await send(method, path, body)
  if (r.status === 401) {
    if (await resume()) r = await send(method, path, body)
    if (r.status === 401) { token = null; onSignedOut() }
  }
  return r
}

/** The team's page. Its session is a cookie of its own, apart from any customer's. */
export const callTeam = async <T>(method: string, path: string, body?: unknown) => read<T>(await send(method, '/team' + path, body))

export type TestNumber = { phone: string; code: string }
export const testNumbers = async () => (await read<{ test_numbers: TestNumber[] }>(await send('GET', '/auth/options'))).test_numbers
export const requestCode = async (phone: string) => read<{ phone: string }>(await send('POST', '/auth/otp/request', { phone }))
export async function verifyCode(phone: string, code: string) {
  token = (await read<Session>(await send('POST', '/auth/otp/verify', { phone, code }))).access_token
}
export async function signOut() {
  await read(await send('POST', '/auth/logout'))
  token = null
}
