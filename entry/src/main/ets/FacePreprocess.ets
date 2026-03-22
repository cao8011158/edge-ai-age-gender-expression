import { FaceBox } from './FaceTypes'

export class FacePreprocess {
  static readonly TARGET_SIZE: number = 224

  static readonly MEAN_R: number = 0.485
  static readonly MEAN_G: number = 0.456
  static readonly MEAN_B: number = 0.406

  static readonly STD_R: number = 0.229
  static readonly STD_G: number = 0.224
  static readonly STD_B: number = 0.225

  /**
   * 主入口：
   * 从整张 RGBA 图像中，按人脸框裁剪 -> resize -> normalize -> 输出 CHW Float32Array
   */
  static cropResizeNormalizeFromRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number,
    faceBox: FaceBox,
    expandScale: number = 1.25
  ): Float32Array {
    FacePreprocess.validateRGBA(rgba, imageWidth, imageHeight)

    const cropBox: FaceBox = FacePreprocess.makeExpandedSquareBox(
      faceBox,
      imageWidth,
      imageHeight,
      expandScale
    )

    return FacePreprocess.sampleBoxToNCHW(
      rgba,
      imageWidth,
      imageHeight,
      cropBox,
      FacePreprocess.TARGET_SIZE,
      FacePreprocess.TARGET_SIZE
    )
  }

  /**
   * 备用：整图中心裁剪 -> normalize -> CHW
   */
  static centerCropResizeNormalizeFromRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number
  ): Float32Array {
    FacePreprocess.validateRGBA(rgba, imageWidth, imageHeight)

    const cropBox: FaceBox = FacePreprocess.makeCenterSquareBox(imageWidth, imageHeight)

    return FacePreprocess.sampleBoxToNCHW(
      rgba,
      imageWidth,
      imageHeight,
      cropBox,
      FacePreprocess.TARGET_SIZE,
      FacePreprocess.TARGET_SIZE
    )
  }

  /**
   * 新增：
   * 从整张 RGBA 图像中，按人脸框裁剪 -> resize -> 输出 RGBA Uint8Array
   * 这个给 debug PNG 用，不做 normalize
   */
  static cropResizeRGBAFromRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number,
    faceBox: FaceBox,
    expandScale: number = 1.25
  ): Uint8Array {
    FacePreprocess.validateRGBA(rgba, imageWidth, imageHeight)

    const cropBox: FaceBox = FacePreprocess.makeExpandedSquareBox(
      faceBox,
      imageWidth,
      imageHeight,
      expandScale
    )

    return FacePreprocess.sampleBoxToRGBA(
      rgba,
      imageWidth,
      imageHeight,
      cropBox,
      FacePreprocess.TARGET_SIZE,
      FacePreprocess.TARGET_SIZE
    )
  }

  /**
   * 新增：
   * 中心裁剪 -> resize -> RGBA Uint8Array
   * fallback debug 用
   */
  static centerCropResizeRGBAFromRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number
  ): Uint8Array {
    FacePreprocess.validateRGBA(rgba, imageWidth, imageHeight)

    const cropBox: FaceBox = FacePreprocess.makeCenterSquareBox(imageWidth, imageHeight)

    return FacePreprocess.sampleBoxToRGBA(
      rgba,
      imageWidth,
      imageHeight,
      cropBox,
      FacePreprocess.TARGET_SIZE,
      FacePreprocess.TARGET_SIZE
    )
  }

  /**
   * 新增：
   * 已经是 224x224 RGBA 的图，转成模型需要的 CHW Float32
   */
  static rgba224ToNCHW(rgba224: Uint8Array): Float32Array {
    const size: number = FacePreprocess.TARGET_SIZE
    const expectedLength: number = size * size * 4

    if (rgba224.length !== expectedLength) {
      throw new Error(
        'Invalid RGBA length for rgba224ToNCHW, expected=' +
        expectedLength.toString() +
          ', actual=' +
        rgba224.length.toString()
      )
    }

    const hw: number = size * size
    const chw: Float32Array = new Float32Array(3 * hw)

    let i: number
    for (i = 0; i < hw; i++) {
      const r: number = rgba224[i * 4] / 255.0
      const g: number = rgba224[i * 4 + 1] / 255.0
      const b: number = rgba224[i * 4 + 2] / 255.0

      const rn: number = (r - FacePreprocess.MEAN_R) / FacePreprocess.STD_R
      const gn: number = (g - FacePreprocess.MEAN_G) / FacePreprocess.STD_G
      const bn: number = (b - FacePreprocess.MEAN_B) / FacePreprocess.STD_B

      chw[i] = rn
      chw[hw + i] = gn
      chw[2 * hw + i] = bn
    }

    return chw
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
      throw new Error('RGBA buffer length mismatch')
    }
  }

  static makeCenterSquareBox(
    imageWidth: number,
    imageHeight: number
  ): FaceBox {
    const side: number = Math.min(imageWidth, imageHeight)
    const left: number = Math.floor((imageWidth - side) / 2)
    const top: number = Math.floor((imageHeight - side) / 2)

    return new FaceBox(left, top, side, side)
  }

  /**
   * 根据 face box 扩成正方形，并限制在图像内部
   */
  static makeExpandedSquareBox(
    faceBox: FaceBox,
    imageWidth: number,
    imageHeight: number,
    expandScale: number = 1.25
  ): FaceBox {
    if (faceBox.width <= 0 || faceBox.height <= 0) {
      throw new Error('Invalid face box')
    }

    const cx: number = faceBox.left + faceBox.width / 2.0
    const cy: number = faceBox.top + faceBox.height / 2.0

    let side: number = Math.max(faceBox.width, faceBox.height) * expandScale
    side = Math.max(1, Math.round(side))

    if (side > imageWidth) {
      side = imageWidth
    }
    if (side > imageHeight) {
      side = imageHeight
    }

    let left: number = Math.round(cx - side / 2.0)
    let top: number = Math.round(cy - side / 2.0)

    if (left < 0) {
      left = 0
    }
    if (top < 0) {
      top = 0
    }
    if (left + side > imageWidth) {
      left = imageWidth - side
    }
    if (top + side > imageHeight) {
      top = imageHeight - side
    }

    if (left < 0) {
      left = 0
    }
    if (top < 0) {
      top = 0
    }

    return new FaceBox(left, top, side, side)
  }

  /**
   * 双线性插值采样，输出 CHW
   */
  static sampleBoxToNCHW(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number,
    cropBox: FaceBox,
    outWidth: number,
    outHeight: number
  ): Float32Array {
    if (cropBox.width <= 0 || cropBox.height <= 0) {
      throw new Error('Invalid crop box')
    }

    const chw: Float32Array = new Float32Array(3 * outWidth * outHeight)
    const hw: number = outWidth * outHeight

    let oy: number
    let ox: number

    for (oy = 0; oy < outHeight; oy++) {
      for (ox = 0; ox < outWidth; ox++) {
        const srcX: number = cropBox.left + ((ox + 0.5) * cropBox.width) / outWidth - 0.5
        const srcY: number = cropBox.top + ((oy + 0.5) * cropBox.height) / outHeight - 0.5

        const x0: number = FacePreprocess.clampInt(Math.floor(srcX), 0, imageWidth - 1)
        const y0: number = FacePreprocess.clampInt(Math.floor(srcY), 0, imageHeight - 1)
        const x1: number = FacePreprocess.clampInt(x0 + 1, 0, imageWidth - 1)
        const y1: number = FacePreprocess.clampInt(y0 + 1, 0, imageHeight - 1)

        const dx: number = srcX - x0
        const dy: number = srcY - y0

        const idx00: number = (y0 * imageWidth + x0) * 4
        const idx10: number = (y0 * imageWidth + x1) * 4
        const idx01: number = (y1 * imageWidth + x0) * 4
        const idx11: number = (y1 * imageWidth + x1) * 4

        const r00: number = rgba[idx00] / 255.0
        const g00: number = rgba[idx00 + 1] / 255.0
        const b00: number = rgba[idx00 + 2] / 255.0

        const r10: number = rgba[idx10] / 255.0
        const g10: number = rgba[idx10 + 1] / 255.0
        const b10: number = rgba[idx10 + 2] / 255.0

        const r01: number = rgba[idx01] / 255.0
        const g01: number = rgba[idx01 + 1] / 255.0
        const b01: number = rgba[idx01 + 2] / 255.0

        const r11: number = rgba[idx11] / 255.0
        const g11: number = rgba[idx11 + 1] / 255.0
        const b11: number = rgba[idx11 + 2] / 255.0

        const r0: number = r00 * (1.0 - dx) + r10 * dx
        const r1: number = r01 * (1.0 - dx) + r11 * dx
        const r: number = r0 * (1.0 - dy) + r1 * dy

        const g0: number = g00 * (1.0 - dx) + g10 * dx
        const g1: number = g01 * (1.0 - dx) + g11 * dx
        const g: number = g0 * (1.0 - dy) + g1 * dy

        const b0: number = b00 * (1.0 - dx) + b10 * dx
        const b1: number = b01 * (1.0 - dx) + b11 * dx
        const b: number = b0 * (1.0 - dy) + b1 * dy

        const rn: number = (r - FacePreprocess.MEAN_R) / FacePreprocess.STD_R
        const gn: number = (g - FacePreprocess.MEAN_G) / FacePreprocess.STD_G
        const bn: number = (b - FacePreprocess.MEAN_B) / FacePreprocess.STD_B

        const outIndex: number = oy * outWidth + ox
        chw[outIndex] = rn
        chw[hw + outIndex] = gn
        chw[2 * hw + outIndex] = bn
      }
    }

    return chw
  }

  /**
   * 新增：
   * 双线性插值采样，输出 RGBA（不做 normalize）
   */
  static sampleBoxToRGBA(
    rgba: Uint8Array,
    imageWidth: number,
    imageHeight: number,
    cropBox: FaceBox,
    outWidth: number,
    outHeight: number
  ): Uint8Array {
    if (cropBox.width <= 0 || cropBox.height <= 0) {
      throw new Error('Invalid crop box')
    }

    const out: Uint8Array = new Uint8Array(outWidth * outHeight * 4)

    let oy: number
    let ox: number

    for (oy = 0; oy < outHeight; oy++) {
      for (ox = 0; ox < outWidth; ox++) {
        const srcX: number = cropBox.left + ((ox + 0.5) * cropBox.width) / outWidth - 0.5
        const srcY: number = cropBox.top + ((oy + 0.5) * cropBox.height) / outHeight - 0.5

        const x0: number = FacePreprocess.clampInt(Math.floor(srcX), 0, imageWidth - 1)
        const y0: number = FacePreprocess.clampInt(Math.floor(srcY), 0, imageHeight - 1)
        const x1: number = FacePreprocess.clampInt(x0 + 1, 0, imageWidth - 1)
        const y1: number = FacePreprocess.clampInt(y0 + 1, 0, imageHeight - 1)

        const dx: number = srcX - x0
        const dy: number = srcY - y0

        const idx00: number = (y0 * imageWidth + x0) * 4
        const idx10: number = (y0 * imageWidth + x1) * 4
        const idx01: number = (y1 * imageWidth + x0) * 4
        const idx11: number = (y1 * imageWidth + x1) * 4

        const r00: number = rgba[idx00]
        const g00: number = rgba[idx00 + 1]
        const b00: number = rgba[idx00 + 2]

        const r10: number = rgba[idx10]
        const g10: number = rgba[idx10 + 1]
        const b10: number = rgba[idx10 + 2]

        const r01: number = rgba[idx01]
        const g01: number = rgba[idx01 + 1]
        const b01: number = rgba[idx01 + 2]

        const r11: number = rgba[idx11]
        const g11: number = rgba[idx11 + 1]
        const b11: number = rgba[idx11 + 2]

        const r0: number = r00 * (1.0 - dx) + r10 * dx
        const r1: number = r01 * (1.0 - dx) + r11 * dx
        const r: number = r0 * (1.0 - dy) + r1 * dy

        const g0: number = g00 * (1.0 - dx) + g10 * dx
        const g1: number = g01 * (1.0 - dx) + g11 * dx
        const g: number = g0 * (1.0 - dy) + g1 * dy

        const b0: number = b00 * (1.0 - dx) + b10 * dx
        const b1: number = b01 * (1.0 - dx) + b11 * dx
        const b: number = b0 * (1.0 - dy) + b1 * dy

        const outIndex: number = (oy * outWidth + ox) * 4
        out[outIndex] = FacePreprocess.toByte(r)
        out[outIndex + 1] = FacePreprocess.toByte(g)
        out[outIndex + 2] = FacePreprocess.toByte(b)
        out[outIndex + 3] = 255
      }
    }

    return out
  }

  static clampInt(value: number, min: number, max: number): number {
    if (value < min) {
      return min
    }
    if (value > max) {
      return max
    }
    return value
  }

  static toByte(value: number): number {
    let v: number = Math.round(value)
    if (v < 0) {
      v = 0
    }
    if (v > 255) {
      v = 255
    }
    return v
  }
}