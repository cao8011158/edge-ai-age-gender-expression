import { image } from '@kit.ImageKit'
import { faceDetector } from '@kit.CoreVisionKit'
import { FaceBox } from './FaceTypes'

export class DetectFaceResult {
  box: FaceBox

  constructor(box: FaceBox) {
    this.box = box
  }
}

export class FaceDetectorService {
  private static inited: boolean = false

  private static ensureInit(): void {
    if (!FaceDetectorService.inited) {
      faceDetector.init()
      FaceDetectorService.inited = true
    }
  }

  static async detectAllFaces(pixelMap: image.PixelMap): Promise<Array<DetectFaceResult>> {
    FaceDetectorService.ensureInit()

    const info = await pixelMap.getImageInfo()
    const imageWidth: number = info.size.width
    const imageHeight: number = info.size.height

    const visionInfo: faceDetector.VisionInfo = {
      pixelMap: pixelMap
    }

    const rawResults: Array<faceDetector.Face> = await faceDetector.detect(visionInfo)
    if (rawResults.length === 0) {
      return []
    }

    const outputs: Array<DetectFaceResult> = []

    let i: number
    for (i = 0; i < rawResults.length; i++) {
      const face: faceDetector.Face = rawResults[i]
      const box: FaceBox | null = FaceDetectorService.extractFaceBox(
        face,
        imageWidth,
        imageHeight
      )

      if (box === null) {
        continue
      }

      outputs.push(new DetectFaceResult(box))
    }

    return outputs
  }

  static async detectLargestFace(pixelMap: image.PixelMap): Promise<FaceBox | null> {
    const faces: Array<DetectFaceResult> = await FaceDetectorService.detectAllFaces(pixelMap)

    if (faces.length === 0) {
      return null
    }

    let bestIndex: number = 0
    let bestArea: number = FaceDetectorService.areaOf(faces[0].box)

    let i: number
    for (i = 1; i < faces.length; i++) {
      const area: number = FaceDetectorService.areaOf(faces[i].box)
      if (area > bestArea) {
        bestArea = area
        bestIndex = i
      }
    }

    return faces[bestIndex].box
  }

  private static extractFaceBox(
    face: faceDetector.Face,
    imageWidth: number,
    imageHeight: number
  ): FaceBox | null {
    const rect = face.rect

    if (rect === undefined) {
      return null
    }

    const left: number = rect.left
    const top: number = rect.top
    const width: number = rect.width
    const height: number = rect.height

    if (width <= 0 || height <= 0) {
      return null
    }

    const rawBox: FaceBox = new FaceBox(
      Math.round(left),
      Math.round(top),
      Math.round(width),
      Math.round(height)
    )

    return FaceDetectorService.clampBox(rawBox, imageWidth, imageHeight)
  }

  private static clampBox(
    box: FaceBox,
    imageWidth: number,
    imageHeight: number
  ): FaceBox | null {
    let left: number = box.left
    let top: number = box.top
    let width: number = box.width
    let height: number = box.height

    if (width <= 0 || height <= 0) {
      return null
    }

    if (left < 0) {
      width = width + left
      left = 0
    }

    if (top < 0) {
      height = height + top
      top = 0
    }

    if (left >= imageWidth || top >= imageHeight) {
      return null
    }

    if (left + width > imageWidth) {
      width = imageWidth - left
    }

    if (top + height > imageHeight) {
      height = imageHeight - top
    }

    if (width <= 0 || height <= 0) {
      return null
    }

    return new FaceBox(left, top, width, height)
  }

  private static areaOf(box: FaceBox): number {
    return box.width * box.height
  }
}