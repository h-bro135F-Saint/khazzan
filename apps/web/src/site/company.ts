/** Facts only the company can give. Leave a line null until it is real: the site then says it is coming. */
export const company: Record<'phone' | 'whatsapp' | 'email' | 'address' | 'registration', string | null> = {
  phone: null, // Shown and dialled as written, for example +966500000000
  whatsapp: null, // The same form as phone
  email: null,
  address: null,
  registration: null, // Commercial registration number
}
