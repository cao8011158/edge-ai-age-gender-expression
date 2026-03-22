import { image } from '@kit.ImageKit'

export class RGBAImageData {
  pixelMap: image.PixelMap
  rgba: Uint8Array
  imageWidth: number
  imageHeight: number

  constructor(
    pixelMap: image.PixelMap,
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number
  ) {
    this.pixelMap = pixelMap
    this.rgba = rgba
    this.imageWidth = imageWidth
    this.imageHeight = imageHeight
  }
}

export class ImageIOService {
  static async pixelMapToRGBA(pixelMap: image.PixelMap): Promise<RGBAImageData> {
    const info = await pixelMap.getImageInfo()
    const imageWidth: number = info.size.width
    const imageHeight: number = info.size.height

    console.info('[ImageIO] width=' + imageWidth.toString() + ', height=' + imageHeight.toString())
    console.info('[ImageIO] imageInfo=' + JSON.stringify(info))

    if (imageWidth <= 0 || imageHeight <= 0) {
      throw new Error('Invalid image size')
    }

    const bufferSize: number = imageWidth * imageHeight * 4
    const arrayBuffer: ArrayBuffer = new ArrayBuffer(bufferSize)

    await pixelMap.readPixelsToBuffer(arrayBuffer)

    const raw: Uint8Array = new Uint8Array(arrayBuffer)

    if (raw.length < bufferSize) {
      throw new Error('Failed to read pixel buffer')
    }

    console.info('[ImageIO] Raw First Pixels =\n' + ImageIOService.dumpFirstPixels(raw, 8))

    // 关键：
    // 这里先把 raw 当作 BGRA 处理，转换成标准 RGBA
    const rgba: Uint8Array = ImageIOService.bgraToRgba(raw)

    console.info('[ImageIO] RGBA First Pixels =\n' + ImageIOService.dumpFirstPixels(rgba, 8))

    return new RGBAImageData(pixelMap, rgba, imageWidth, imageHeight)
  }

  static bgraToRgba(src: Uint8Array): Uint8Array {
    const dst: Uint8Array = new Uint8Array(src.length)

    let i: number
    for (i = 0; i < src.length; i += 4) {
      const b: number = src[i]
      const g: number = src[i + 1]
      const r: number = src[i + 2]
      const a: number = src[i + 3]

      dst[i] = r
      dst[i + 1] = g
      dst[i + 2] = b
      dst[i + 3] = a
    }

    return dst
  }

  static async readPixelMapBuffer(pixelMap: image.PixelMap): Promise<ArrayBuffer> {
    const info = await pixelMap.getImageInfo()
    const imageWidth: number = info.size.width
    const imageHeight: number = info.size.height

    if (imageWidth <= 0 || imageHeight <= 0) {
      throw new Error('Invalid image size')
    }

    const bufferSize: number = imageWidth * imageHeight * 4
    const arrayBuffer: ArrayBuffer = new ArrayBuffer(bufferSize)

    await pixelMap.readPixelsToBuffer(arrayBuffer)

    return arrayBuffer
  }

  static dumpFirstPixels(rgba: Uint8Array, count: number = 8): string {
    if (count <= 0) {
      count = 8
    }

    const pixelCount: number = Math.floor(rgba.length / 4)
    const limit: number = Math.min(count, pixelCount)

    let text: string = ''
    let i: number
    for (i = 0; i < limit; i++) {
      const idx: number = i * 4
      text += '[' + i.toString() + '] '
      text += 'C0=' + rgba[idx].toString() + ', '
      text += 'C1=' + rgba[idx + 1].toString() + ', '
      text += 'C2=' + rgba[idx + 2].toString() + ', '
      text += 'C3=' + rgba[idx + 3].toString()

      if (i !== limit - 1) {
        text += '\n'
      }
    }

    return text
  }

  static validateRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number
  ): void {
    if (imageWidth <= 0 || imageHeight <= 0) {
      throw new Error('Invalid image size')
    }

    const expectedLength: number = imageWidth * imageHeight * 4
    if (rgba.length < expectedLength) {
      throw new Error(
        'RGBA length mismatch, expected=' +
        expectedLength.toString() +
          ', actual=' +
        rgba.length.toString()
      )
    }
  }
}