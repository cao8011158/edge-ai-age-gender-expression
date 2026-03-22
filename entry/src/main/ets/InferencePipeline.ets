import { image } from '@kit.ImageKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'

import { ImageIOService, RGBAImageData } from './ImageIOService'
import { FaceDetectorService } from './FaceDetectorService'
import { FacePreprocess } from './FacePreprocess'
import { ModelInferenceService, ModelInferenceResult } from './ModelInferenceService'
import { ResultPostprocess, FinalResult } from './ResultPostprocess'
import { ModelAssetService } from './ModelAssetService'
import { FaceBox } from './FaceTypes'

export interface InferencePipelineResult {
  imageData: RGBAImageData
  faceBox: FaceBox | null
  inputTensor: Float32Array
  rawResult: ModelInferenceResult
  finalResult: FinalResult
  usedFallbackCenterCrop: boolean
  debugPngPath: string
}

export class InferencePipeline {
  static readonly DEBUG_DIR_NAME: string = 'debug'
  static readonly DEBUG_FILE_NAME: string = 'latest_face_input.png'
  static readonly INPUT_SIZE: number = 224

  static buildDebugDir(context: common.UIAbilityContext): string {
    return context.filesDir
  }

  static buildDebugPngPath(context: common.UIAbilityContext): string {
    return InferencePipeline.buildDebugDir(context) + '/' + InferencePipeline.DEBUG_FILE_NAME
  }

  static ensureDebugDir(context: common.UIAbilityContext): string {
    const debugDir: string = InferencePipeline.buildDebugDir(context)

    console.info('[PIPELINE] context.filesDir = ' + context.filesDir)
    console.info('[PIPELINE] debugDir = ' + debugDir)

    try {
      const stat = fs.statSync(debugDir)
      if (!stat.isDirectory()) {
        throw new Error('target exists but is not a directory: ' + debugDir)
      }
    } catch (err) {
      const error: Error = err as Error
      throw new Error('filesDir not accessible: ' + debugDir + ', reason=' + error.message)
    }

    return debugDir
  }

  static calcByteFingerprint(data: Uint8Array): string {
    const len: number = data.length
    if (len === 0) {
      return 'empty'
    }

    const idx0: number = 0
    const idx1: number = Math.floor(len / 4)
    const idx2: number = Math.floor(len / 2)
    const idx3: number = Math.floor((len * 3) / 4)
    const idx4: number = len - 1

    return (
      'len=' + len.toString() +
        ', [' + idx0.toString() + ']=' + data[idx0].toString() +
        ', [' + idx1.toString() + ']=' + data[idx1].toString() +
        ', [' + idx2.toString() + ']=' + data[idx2].toString() +
        ', [' + idx3.toString() + ']=' + data[idx3].toString() +
        ', [' + idx4.toString() + ']=' + data[idx4].toString()
    )
  }

  static calcFloatFingerprint(data: Float32Array): string {
    const len: number = data.length
    if (len === 0) {
      return 'empty'
    }

    const idx0: number = 0
    const idx1: number = Math.floor(len / 4)
    const idx2: number = Math.floor(len / 2)
    const idx3: number = Math.floor((len * 3) / 4)
    const idx4: number = len - 1

    return (
      'len=' + len.toString() +
        ', [' + idx0.toString() + ']=' + data[idx0].toFixed(6) +
        ', [' + idx1.toString() + ']=' + data[idx1].toFixed(6) +
        ', [' + idx2.toString() + ']=' + data[idx2].toFixed(6) +
        ', [' + idx3.toString() + ']=' + data[idx3].toFixed(6) +
        ', [' + idx4.toString() + ']=' + data[idx4].toFixed(6)
    )
  }

  static firstNFloatText(data: Float32Array, count: number = 10): string {
    const limit: number = Math.min(count, data.length)
    let text: string = ''

    let i: number
    for (i = 0; i < limit; i++) {
      text += '[' + i.toString() + ']=' + data[i].toFixed(6)
      if (i !== limit - 1) {
        text += ', '
      }
    }

    return text
  }

  static faceBoxToText(faceBox: FaceBox | null): string {
    if (faceBox === null) {
      return 'null'
    }

    return (
      'left=' + faceBox.left.toString() +
        ', top=' + faceBox.top.toString() +
        ', width=' + faceBox.width.toString() +
        ', height=' + faceBox.height.toString()
    )
  }

  private static async saveRgbaAsDebugPng(
    rgba: Uint8Array,
    outputPath: string
  ): Promise<void> {
    let pixelMap: image.PixelMap | null = null
    let file: fs.File | null = null

    try {
      console.info('[PIPELINE] saveRgbaAsDebugPng outputPath = ' + outputPath)
      console.info('[PIPELINE] Debug RGBA Fingerprint = ' + InferencePipeline.calcByteFingerprint(rgba))

      pixelMap = await image.createPixelMap(rgba.buffer, {
        size: {
          width: InferencePipeline.INPUT_SIZE,
          height: InferencePipeline.INPUT_SIZE
        },
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: false,
        alphaType: image.AlphaType.OPAQUE,
        scaleMode: image.ScaleMode.FIT_TARGET_SIZE
      })

      const imagePackerApi: image.ImagePacker = image.createImagePacker()
      const packOpts: image.PackingOption = {
        format: 'image/png',
        quality: 100
      }

      const pngBuffer: ArrayBuffer = await imagePackerApi.packing(pixelMap, packOpts)
      console.info('[PIPELINE] PNG buffer byteLength = ' + pngBuffer.byteLength.toString())

      file = fs.openSync(
        outputPath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE
      )

      fs.writeSync(file.fd, pngBuffer)

      try {
        fs.fsyncSync(file.fd)
      } catch (_) {
      }

      fs.closeSync(file)
      file = null

      const stat = fs.statSync(outputPath)
      if (!stat.isFile()) {
        throw new Error('png written but stat says not a file: ' + outputPath)
      }

      console.info('[PIPELINE] Debug PNG file created OK = ' + outputPath)
    } catch (err) {
      const error: Error = err as Error
      throw new Error('Failed to save debug png: path=' + outputPath + ', reason=' + error.message)
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file)
        } catch (_) {
        }
      }

      if (pixelMap !== null) {
        try {
          pixelMap.release()
        } catch (_) {
        }
      }
    }
  }

  static async run(
    context: common.UIAbilityContext,
    pixelMap: image.PixelMap,
    onStatus?: (status: string) => void
  ): Promise<InferencePipelineResult> {
    let modelService: ModelInferenceService | null = null

    try {
      onStatus?.('Reading RGBA...')
      const imageData: RGBAImageData = await ImageIOService.pixelMapToRGBA(pixelMap)

      console.info(
        '[PIPELINE] Image Size = ' +
        imageData.imageWidth.toString() +
          ' x ' +
        imageData.imageHeight.toString()
      )
      console.info('[PIPELINE] RGBA Fingerprint = ' + InferencePipeline.calcByteFingerprint(imageData.rgba))
      console.info('[PIPELINE] First Pixels =\n' + ImageIOService.dumpFirstPixels(imageData.rgba, 8))

      onStatus?.('Detecting face...')
      const faceBox: FaceBox | null = await FaceDetectorService.detectLargestFace(pixelMap)
      console.info('[PIPELINE] FaceBox = ' + InferencePipeline.faceBoxToText(faceBox))

      onStatus?.('Preprocessing...')
      let debugRgba: Uint8Array
      let inputTensor: Float32Array
      let usedFallbackCenterCrop: boolean = false

      if (faceBox !== null) {
        debugRgba = FacePreprocess.cropResizeRGBAFromRGBA(
          imageData.rgba,
          imageData.imageWidth,
          imageData.imageHeight,
          faceBox
        )
      } else {
        usedFallbackCenterCrop = true
        debugRgba = FacePreprocess.centerCropResizeRGBAFromRGBA(
          imageData.rgba,
          imageData.imageWidth,
          imageData.imageHeight
        )
      }

      inputTensor = FacePreprocess.rgba224ToNCHW(debugRgba)

      console.info('[PIPELINE] Input Fingerprint = ' + InferencePipeline.calcFloatFingerprint(inputTensor))
      console.info('[PIPELINE] Input[0:10] = ' + InferencePipeline.firstNFloatText(inputTensor, 10))

      onStatus?.('Exporting debug PNG...')
      const debugDir: string = InferencePipeline.ensureDebugDir(context)
      const debugPngPath: string = InferencePipeline.buildDebugPngPath(context)

      console.info('[PIPELINE] ensureDebugDir OK = ' + debugDir)
      console.info('[PIPELINE] debugPngPath = ' + debugPngPath)

      await InferencePipeline.saveRgbaAsDebugPng(debugRgba, debugPngPath)
      console.info('[PIPELINE] Debug PNG Path = ' + debugPngPath)

      onStatus?.('Preparing model...')
      const modelPath: string = await ModelAssetService.ensureModelCopied(context)
      console.info('[PIPELINE] Model Path = ' + modelPath)

      onStatus?.('Running inference...')
      modelService = new ModelInferenceService()
      const rawResult: ModelInferenceResult = await modelService.run(inputTensor, modelPath)

      console.info(
        '[PIPELINE] Raw Logits = age=' + rawResult.ageLogit.toString() +
          ', gender=' + rawResult.genderLogit.toString() +
          ', expr=' + rawResult.exprLogit.toString()
      )

      onStatus?.('Postprocessing...')
      const finalResult: FinalResult = ResultPostprocess.process(
        rawResult.ageLogit,
        rawResult.genderLogit,
        rawResult.exprLogit
      )

      return {
        imageData: imageData,
        faceBox: faceBox,
        inputTensor: inputTensor,
        rawResult: rawResult,
        finalResult: finalResult,
        usedFallbackCenterCrop: usedFallbackCenterCrop,
        debugPngPath: debugPngPath
      }
    } finally {
      if (modelService !== null) {
        modelService.release()
      }
    }
  }
}