import { expect, test } from 'vitest'
import { formatDate, tankCount, texts } from '../src/i18n'
import { isPostalCode, parseLocation } from '../src/location'
import { saudiMobile } from '../src/phone'
import { words } from '../src/site/words'

test('no text is empty and Arabic is really Arabic', () => {
  for (const [k, v] of Object.entries(texts.ar)) {
    expect(v.trim(), k).not.toBe('')
    if (k !== 'other_lang') expect(v, k).toMatch(/[\u0600-\u06ff]/)
  }
})
test('the company pages say the same things in both languages', () => {
  const flat = (o: object): string[] => Object.values(o).flatMap((v) => (typeof v === 'string' ? [v] : flat(v)))
  const shape = (o: unknown): unknown => (typeof o === 'object' && o ? Object.entries(o).map(([k, v]) => [k, shape(v)]) : 0)
  expect(shape(words.ar)).toEqual(shape(words.en))
  for (const v of flat(words.ar)) expect(v).toMatch(/[\u0600-\u06ff]/)
  for (const v of flat(words.en)) expect(v.trim()).not.toBe('')
})
test('Arabic counts use the right form', () => {
  expect([0, 1, 2, 3, 11, 100].map((n) => tankCount('ar', n)))
    .toEqual(['لا توجد خزانات', 'خزان واحد', 'خزانان', '3 خزانات', '11 خزانًا', '100 خزان'])
  expect([0, 1, 2].map((n) => tankCount('en', n))).toEqual(['No tanks', '1 tank', '2 tanks'])
})
test('dates are Gregorian in both languages', () => {
  expect(formatDate('en', '2027-02-28')).toBe('28 February 2027')
  expect(formatDate('ar', '2027-02-28')).toContain('2027')
})
test.each([
  ['26.43, 50.10'], ['٢٦٫٤٣، ٥٠٫١٠'], ['26.43 50.10'],
  ['https://www.google.com/maps/@26.43,50.10,15z'], ['https://maps.google.com/?q=26.43,50.10'],
  ['https://maps.apple.com/?ll=26.43%2C50.10'], ['https://www.google.com/maps/place/X/@1,2,15z/data=!3d26.43!4d50.10'],
])('reads %s', (s) => expect(parseLocation(s)).toEqual({ latitude: 26.43, longitude: 50.1 }))
test.each(['', 'Dammam', '95, 50', 'https://maps.app.goo.gl/abc', '26.43'])('refuses %s', (s) =>
  expect(parseLocation(s)).toBeNull())
test('knows a postal code from a location', () => {
  expect(['34714', '٣٤٧١٤', ' 34714-1234 '].map(isPostalCode)).toEqual([true, true, true])
  expect(['26.43, 50.10', '3471', 'Dammam', ''].map(isPostalCode)).toEqual([false, false, false, false])
})
test('knows a Saudi mobile number however it is written', () => {
  expect(['+966500000001', '0500000001', '٠٥٠ ٠٠٠ ٠٠٠١', '00966500000001', '500000001'].map(saudiMobile)).toEqual(Array(5).fill('0500000001'))
  expect(['', '12345', '0400000001', '05000000011'].map(saudiMobile)).toEqual([null, null, null, null])
})
