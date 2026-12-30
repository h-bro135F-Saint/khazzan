import { createContext, useContext } from 'react'
import type { Lang } from './api'

const en = {
  brand: 'Khazzan', tagline: 'Every tank’s cleaning, on record',
  test_note: 'Test version. Use sample data only.',
  test_sign_in: 'Sign in with a sample number', test_code: 'code', code_for: 'For',
  e_test_number_only: 'This test version only accepts the sample numbers below.',
  other_lang: 'العربية',
  back: 'Back', save: 'Save', cancel: 'Cancel', loading: 'Loading…', retry: 'Try again', optional: 'optional',
  mobile: 'Mobile number', mobile_hint: 'We’ll text you a 6-digit code.', send_code: 'Send code',
  code_title: 'Enter the code', code_sent: 'We sent it to', code: '6-digit code', check_code: 'Sign in', change_number: 'Change number',
  welcome_title: 'Set up your account', your_name: 'Your name',
  consent_title: 'How we use your details',
  consent_text: 'We store your number, your name, where your properties are and your tank details. We use them to arrange tank care and keep each tank’s record.',
  consent_service: 'I agree to this use of my details', consent_marketing: 'Send me offers and news', create_account: 'Continue',
  properties: 'Your properties', add_property: 'Add property',
  no_properties: 'Add your first property', no_properties_hint: 'Then add its tanks, and each one gets its own record.',
  edit_property: 'Edit property', property_name: 'Name', property_name_hint: 'For example, Family home', property_type: 'Type',
  villa: 'Villa', apartment: 'Apartment', building: 'Building', other: 'Other', district: 'District',
  location: 'Location', use_location: 'Use my current location', location_paste: 'Map link or coordinates', location_link: 'I have a map link',
  map_hint: 'Or tap your property on the map. Tap again to move the pin.', map_label: 'Map. Use the arrow keys to move it and Enter to place the pin in the middle.',
  dammam: 'Dammam', khobar: 'Khobar', dhahran: 'Dhahran',
  location_postal: 'That’s a postal code, and it covers a whole area. Tap your property on the map instead.',
  location_bad: 'We can’t read that link. Tap your property on the map instead.',
  location_denied: 'Your device didn’t share its location. Tap your property on the map instead.',
  location_need: 'Tap your property on the map first.',
  in_area: 'We cover this area:', checking: 'Checking the area…',
  not_yet: 'Not available here yet', not_yet_hint: 'Join the waiting list and we’ll tell you when we reach your area.',
  join_list: 'Join the waiting list', joined: 'You’re on the waiting list', joined_hint: 'We’ll tell you when we reach your area.',
  access_notes: 'Access notes', access_hint: 'For example, use the side gate. Leave out gate codes.',
  tanks: 'Tanks', add_tank: 'Add tank', no_tanks: 'No tanks yet. Add one to start its record.',
  edit_tank: 'Edit tank', tank_name: 'Name', tank_name_hint: 'For example, Main roof tank', tank_type: 'Where is it?', rooftop: 'On the roof', ground: 'In the ground',
  size: 'Size', small: 'Small', medium: 'Medium', large: 'Large', litres: 'litres', litres_exact: 'Exact size in litres',
  up_to: 'Up to', over: 'Over',
  material: 'Material', plastic: 'Plastic', fiberglass: 'Fibreglass', concrete: 'Concrete', steel: 'Steel', unknown: 'I don’t know', unknown_value: 'Not known',
  location_note: 'Where exactly', location_note_hint: 'For example, behind the stairs', installed_year: 'Year installed',
  last_cleaned: 'Last cleaned', last_cleaned_hint: 'Your best guess is fine. Leave it empty if you don’t know.', not_recorded: 'Not recorded',
  by_customer: 'Reported by you', by_job: 'Verified by a Khazzan job',
  next_cleaning: 'Next cleaning', no_reminder: 'No date set', reminder_default: 'Six months after the last cleaning', reminder_customer: 'Chosen by you', reminder_technician: 'Recommended by the technician',
  change_date: 'Change date', overdue: 'Due now', tank_number: 'Tank number',
  remove_property: 'Remove property', remove_property_ask: 'Remove this property and its tanks from your list?',
  remove_tank: 'Remove tank', remove_tank_ask: 'Remove this tank from your list?', keep: 'Keep', remove: 'Remove',
  account: 'Account', sign_out: 'Sign out', language: 'Language', not_found: 'This isn’t in your account.',
  e_invalid_phone: 'Enter a Saudi mobile number, like 05x xxx xxxx.', e_wrong_code: 'That code is wrong or has expired. Check it, or ask for a new one.',
  e_too_many_attempts: 'Too many tries. Wait a while, then try again.', e_code_not_sent: 'We couldn’t send a code to this number. Check it and try again.',
  e_offline: 'No connection. Check your internet and try again.', e_try_again: 'Something went wrong on our side. Try again in a minute.',
  e_outside_service_area: 'We don’t cover this location yet.', e_last_cleaned_in_future: 'The last cleaning can’t be in the future.',
  e_last_cleaned_verified: 'This date comes from a completed job, so it can’t be changed.', e_invalid_input: 'Check these details and try again.',
  e_not_found: 'This isn’t in your account.', e_account_inactive: 'This account is paused. Contact Khazzan support.',
  e_consent_required: 'Agree to how we use your details first.', e_signed_out: 'Sign in again to continue.',
}
export type Key = keyof typeof en

const ar: Record<Key, string> = {
  brand: 'خزّان', tagline: 'سجلّ تنظيف لكل خزان',
  test_note: 'نسخة تجريبية. استخدم بيانات وهمية فقط.',
  test_sign_in: 'سجّل الدخول برقم تجريبي', test_code: 'الرمز', code_for: 'للرقم',
  e_test_number_only: 'هذه النسخة التجريبية تقبل الأرقام التجريبية أدناه فقط.',
  other_lang: 'English',
  back: 'رجوع', save: 'حفظ', cancel: 'إلغاء', loading: 'جارٍ التحميل…', retry: 'حاول مرة أخرى', optional: 'اختياري',
  mobile: 'رقم الجوال', mobile_hint: 'سنرسل لك رمزًا من 6 أرقام.', send_code: 'أرسل الرمز',
  code_title: 'أدخل الرمز', code_sent: 'أرسلناه إلى', code: 'الرمز من 6 أرقام', check_code: 'تسجيل الدخول', change_number: 'تغيير الرقم',
  welcome_title: 'أكمل حسابك', your_name: 'اسمك',
  consent_title: 'كيف نستخدم بياناتك',
  consent_text: 'نحفظ رقمك واسمك ومواقع عقاراتك وبيانات خزاناتك، ونستخدمها لترتيب العناية بالخزانات وحفظ سجل كل خزان.',
  consent_service: 'أوافق على استخدام بياناتي بهذه الطريقة', consent_marketing: 'أرسلوا لي العروض والأخبار', create_account: 'متابعة',
  properties: 'عقاراتك', add_property: 'إضافة عقار',
  no_properties: 'أضف أول عقار', no_properties_hint: 'ثم أضف خزاناته، وسيكون لكل خزان سجل خاص به.',
  edit_property: 'تعديل العقار', property_name: 'الاسم', property_name_hint: 'مثال: بيت العائلة', property_type: 'النوع',
  villa: 'فيلا', apartment: 'شقة', building: 'عمارة', other: 'أخرى', district: 'الحي',
  location: 'الموقع', use_location: 'استخدم موقعي الحالي', location_paste: 'رابط الخريطة أو الإحداثيات', location_link: 'لدي رابط من الخرائط',
  map_hint: 'أو اضغط على مكان عقارك في الخريطة. اضغط مرة أخرى لتحريك العلامة.', map_label: 'خريطة. حرّكها بمفاتيح الأسهم، واضغط Enter لوضع العلامة في وسطها.',
  dammam: 'الدمام', khobar: 'الخبر', dhahran: 'الظهران',
  location_postal: 'هذا رمز بريدي يغطي منطقة كاملة. اضغط على مكان عقارك في الخريطة بدلًا منه.',
  location_bad: 'لم نتمكن من قراءة هذا الرابط. اضغط على مكان عقارك في الخريطة بدلًا منه.',
  location_denied: 'لم يشارك جهازك موقعه. اضغط على مكان عقارك في الخريطة.',
  location_need: 'اضغط على مكان عقارك في الخريطة أولًا.',
  in_area: 'نخدم هذه المنطقة:', checking: 'نتحقق من المنطقة…',
  not_yet: 'الخدمة غير متاحة هنا بعد', not_yet_hint: 'انضم إلى قائمة الانتظار وسنخبرك عند وصولنا إلى منطقتك.',
  join_list: 'انضم إلى قائمة الانتظار', joined: 'أنت الآن في قائمة الانتظار', joined_hint: 'سنخبرك عند وصولنا إلى منطقتك.',
  access_notes: 'ملاحظات الدخول', access_hint: 'مثال: الدخول من البوابة الجانبية. لا تكتب رموز البوابات.',
  tanks: 'الخزانات', add_tank: 'إضافة خزان', no_tanks: 'لا توجد خزانات بعد. أضف خزانًا ليبدأ سجله.',
  edit_tank: 'تعديل الخزان', tank_name: 'الاسم', tank_name_hint: 'مثال: خزان السطح الرئيسي', tank_type: 'أين يقع؟', rooftop: 'على السطح', ground: 'أرضي',
  size: 'الحجم', small: 'صغير', medium: 'متوسط', large: 'كبير', litres: 'لتر', litres_exact: 'السعة الدقيقة باللتر',
  up_to: 'حتى', over: 'أكثر من',
  material: 'المادة', plastic: 'بلاستيك', fiberglass: 'فيبرجلاس', concrete: 'خرسانة', steel: 'ستيل', unknown: 'لا أعرف', unknown_value: 'غير معروفة',
  location_note: 'المكان بالتحديد', location_note_hint: 'مثال: خلف الدرج', installed_year: 'سنة التركيب',
  last_cleaned: 'آخر تنظيف', last_cleaned_hint: 'يكفي تاريخ تقريبي. اتركه فارغًا إن كنت لا تعرفه.', not_recorded: 'غير مسجل',
  by_customer: 'حسب إفادتك', by_job: 'موثّق من خدمة خزّان',
  next_cleaning: 'التنظيف القادم', no_reminder: 'لم يُحدد تاريخ', reminder_default: 'بعد ستة أشهر من آخر تنظيف', reminder_customer: 'اخترته أنت', reminder_technician: 'أوصى به الفني',
  change_date: 'تغيير التاريخ', overdue: 'حان موعده', tank_number: 'رقم الخزان',
  remove_property: 'إزالة العقار', remove_property_ask: 'هل تريد إزالة هذا العقار وخزاناته من قائمتك؟',
  remove_tank: 'إزالة الخزان', remove_tank_ask: 'هل تريد إزالة هذا الخزان من قائمتك؟', keep: 'إبقاء', remove: 'إزالة',
  account: 'الحساب', sign_out: 'تسجيل الخروج', language: 'اللغة', not_found: 'هذا غير موجود في حسابك.',
  e_invalid_phone: 'أدخل رقم جوال سعودي، مثل ‎05x xxx xxxx.', e_wrong_code: 'الرمز غير صحيح أو انتهت صلاحيته. تحقق منه أو اطلب رمزًا جديدًا.',
  e_too_many_attempts: 'محاولات كثيرة. انتظر قليلًا ثم حاول مرة أخرى.', e_code_not_sent: 'لم نتمكن من إرسال رمز إلى هذا الرقم. تحقق منه وحاول مرة أخرى.',
  e_offline: 'لا يوجد اتصال. تحقق من الإنترنت وحاول مرة أخرى.', e_try_again: 'حدث خطأ من جهتنا. حاول مرة أخرى بعد دقيقة.',
  e_outside_service_area: 'لا نخدم هذا الموقع بعد.', e_last_cleaned_in_future: 'لا يمكن أن يكون آخر تنظيف في المستقبل.',
  e_last_cleaned_verified: 'هذا التاريخ من خدمة مكتملة، لذلك لا يمكن تغييره.', e_invalid_input: 'راجع هذه البيانات وحاول مرة أخرى.',
  e_not_found: 'هذا غير موجود في حسابك.', e_account_inactive: 'هذا الحساب موقوف. تواصل مع دعم خزّان.',
  e_consent_required: 'وافق أولًا على طريقة استخدام بياناتك.', e_signed_out: 'سجّل الدخول مرة أخرى للمتابعة.',
}
export const texts: Record<Lang, Record<Key, string>> = { ar, en }

const counts: Record<Lang, Partial<Record<Intl.LDMLPluralRule, string>> & { other: string }> = {
  en: { zero: 'No tanks', one: '1 tank', other: '# tanks' },
  ar: { zero: 'لا توجد خزانات', one: 'خزان واحد', two: 'خزانان', few: '# خزانات', many: '# خزانًا', other: '# خزان' },
}
export function tankCount(lang: Lang, n: number): string {
  const rule = n === 0 ? 'zero' : new Intl.PluralRules(lang).select(n)
  return (counts[lang][rule] ?? counts[lang].other).replace('#', String(n))
}
export const formatDate = (lang: Lang, iso: string) =>
  new Intl.DateTimeFormat(lang === 'ar' ? 'ar-SA-u-ca-gregory-nu-latn' : 'en-GB',
    { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' }).format(new Date(iso + 'T00:00:00Z'))
export const formatNumber = (n: number) => n.toLocaleString('en-US')
/** Today in Riyadh as YYYY-MM-DD. */
export const today = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Riyadh' }).format(new Date())

export const LangContext = createContext<{ lang: Lang; setLang: (l: Lang) => void }>({ lang: 'ar', setLang: () => {} })
export function useText() {
  const { lang, setLang } = useContext(LangContext)
  return { lang, setLang, t: (k: Key) => texts[lang][k] }
}
