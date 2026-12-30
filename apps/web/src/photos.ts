export const MAX_PHOTOS = 3
const LIMIT = 500_000

/** Makes a photo small enough to send. Drawing it again also drops the hidden location a phone saves in it. */
export async function shrink(file: File): Promise<Blob> {
  const picture = await createImageBitmap(file, { imageOrientation: 'from-image' })
  try {
    for (const [side, quality] of [[1280, 0.8], [1280, 0.6], [900, 0.6], [640, 0.5]] as const) {
      const scale = Math.min(1, side / Math.max(picture.width, picture.height))
      const canvas = document.createElement('canvas')
      canvas.width = Math.max(1, Math.round(picture.width * scale))
      canvas.height = Math.max(1, Math.round(picture.height * scale))
      const pen = canvas.getContext('2d')!
      pen.fillStyle = '#fff' // Behind a see-through picture, JPEG would show black.
      pen.fillRect(0, 0, canvas.width, canvas.height)
      pen.drawImage(picture, 0, 0, canvas.width, canvas.height)
      const small = await new Promise<Blob | null>((done) => canvas.toBlob(done, 'image/jpeg', quality))
      if (small && small.size <= LIMIT) return small
    }
  } finally { picture.close() }
  throw new Error('photo too big')
}

export const toBase64 = (b: Blob) => new Promise<string>((done, fail) => {
  const reader = new FileReader()
  reader.onload = () => done((reader.result as string).split(',')[1]!)
  reader.onerror = () => fail(reader.error)
  reader.readAsDataURL(b)
})
