const plain = (s: string) => s
  .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660)).replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x6f0))
  .replace(/[\s()\-\u200e\u200f\u202a-\u202e]/g, '')

/** The number as people write it, 05…, or null when it isn't a Saudi mobile. The API has the final say. */
export function saudiMobile(raw: string): string | null {
  const m = /^(?:\+?966|00966|0)?(5\d{8})$/.exec(plain(raw))
  return m ? '0' + m[1] : null
}
