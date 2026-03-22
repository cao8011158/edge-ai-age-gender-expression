// entry/src/main/ets/pages/Index.ets

import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { image } from '@kit.ImageKit'
import { promptAction } from '@kit.ArkUI'
import { fileIo as fs } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'

import { InferencePipeline, InferencePipelineResult } from '../InferencePipeline'

@Entry
@Component
struct Index {
  @State private imageUri: string = ''
  @State private statusText: string = 'Ready'
  @State private ageText: string = '-'
  @State private genderText: string = '-'
  @State private expressionText: string = '-'
  @State private ageProbText: string = '-'
  @State private genderProbText: string = '-'
  @State private exprProbText: string = '-'
  @State private isRunning: boolean = false

  @State private debugFacePngPath: string = ''
  @State private canSaveFaceToAlbum: boolean = false

  private readonly saveButtonOptions: SaveButtonOptions = {
    icon: SaveIconStyle.FULL_FILLED,
    text: SaveDescription.SAVE_IMAGE,
    buttonType: ButtonType.Capsule
  }

  private async pickImageUri(): Promise<string> {
    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker()
    const result: photoAccessHelper.PhotoSelectResult = await picker.select({
      maxSelectNumber: 1,
      MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
    })

    if (!result.photoUris || result.photoUris.length === 0) {
      throw new Error('No image selected')
    }

    return result.photoUris[0]
  }

  private async uriToPixelMap(uri: string): Promise<image.PixelMap> {
    let file: fs.File | undefined = undefined

    try {
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY)
      const imageSource: image.ImageSource = image.createImageSource(file.fd)
      const pixelMap: image.PixelMap = await imageSource.createPixelMap()
      return pixelMap
    } catch (err) {
      const error: Error = err as Error
      throw new Error('Failed to create PixelMap from selected image: ' + error.message)
    } finally {
      if (file !== undefined) {
        fs.closeSync(file)
      }
    }
  }

  private formatProb(value: number): string {
    return value.toFixed(4)
  }

  private resetResult(): void {
    this.ageText = '-'
    this.genderText = '-'
    this.expressionText = '-'
    this.ageProbText = '-'
    this.genderProbText = '-'
    this.exprProbText = '-'
    this.debugFacePngPath = ''
    this.canSaveFaceToAlbum = false
  }

  private buildAlbumFileName(prefix: string = 'edge_face'): string {
    const now: Date = new Date()

    const yyyy: string = now.getFullYear().toString()
    const mm: string = (now.getMonth() + 1).toString().padStart(2, '0')
    const dd: string = now.getDate().toString().padStart(2, '0')
    const hh: string = now.getHours().toString().padStart(2, '0')
    const mi: string = now.getMinutes().toString().padStart(2, '0')
    const ss: string = now.getSeconds().toString().padStart(2, '0')
    const ms: string = now.getMilliseconds().toString().padStart(3, '0')

    return prefix + '_' + yyyy + mm + dd + '_' + hh + mi + ss + '_' + ms
  }

  private copyFileSync(srcPath: string, desUri: string): void {
    const srcFile = fs.openSync(srcPath, fs.OpenMode.READ_ONLY)
    const desFile = fs.openSync(
      desUri,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE
    )

    try {
      const bufferSize: number = 1024 * 256
      const buffer: ArrayBuffer = new ArrayBuffer(bufferSize)

      while (true) {
        const bytesRead: number = fs.readSync(srcFile.fd, buffer)
        if (bytesRead <= 0) {
          break
        }

        if (bytesRead === buffer.byteLength) {
          fs.writeSync(desFile.fd, buffer)
        } else {
          fs.writeSync(desFile.fd, buffer.slice(0, bytesRead))
        }
      }

      try {
        fs.fsyncSync(desFile.fd)
      } catch (_) {
      }
    } finally {
      fs.closeSync(srcFile)
      fs.closeSync(desFile)
    }
  }

  private async saveDebugFaceToAlbum(result: SaveButtonOnClickResult): Promise<void> {
    if (result !== SaveButtonOnClickResult.SUCCESS) {
      this.statusText = 'Save cancelled'
      promptAction.showToast({ message: '保存已取消' })
      return
    }

    if (!this.debugFacePngPath || this.debugFacePngPath.length === 0) {
      this.statusText = 'No debug PNG to save'
      promptAction.showToast({ message: '没有可保存的人脸图片' })
      return
    }

    try {
      const stat = fs.statSync(this.debugFacePngPath)
      if (!stat.isFile()) {
        throw new Error('debug png path is not a file')
      }
    } catch (err) {
      const error: Error = err as Error
      this.statusText = 'Debug PNG missing'
      promptAction.showToast({ message: '调试图片不存在: ' + error.message })
      return
    }

    try {
      this.statusText = 'Saving face PNG to album...'

      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext
      const helper = photoAccessHelper.getPhotoAccessHelper(context)

      const desUri: string = await helper.createAsset(
        photoAccessHelper.PhotoType.IMAGE,
        'png'
      )

      this.copyFileSync(this.debugFacePngPath, desUri)

      this.statusText = 'Saved to album'
      promptAction.showToast({ message: '已保存到相册' })
      console.info('[DEBUG] Saved album uri = ' + desUri)
    } catch (err) {
      const error: Error = err as Error
      this.statusText = 'Save failed: ' + error.message
      console.error('[DEBUG] Save failed = ' + error.message)
      promptAction.showToast({ message: '保存失败: ' + error.message })
    }
  }

  private async runAll(): Promise<void> {
    if (this.isRunning) {
      return
    }

    this.isRunning = true
    this.resetResult()
    this.statusText = 'Running...'

    try {
      const uri: string = await this.pickImageUri()
      this.imageUri = uri
      console.info('[DEBUG] Selected URI = ' + uri)

      this.statusText = 'Decoding image...'
      const pixelMap: image.PixelMap = await this.uriToPixelMap(uri)

      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext

      const pipelineResult: InferencePipelineResult = await InferencePipeline.run(
        context,
        pixelMap,
        (status: string) => {
          this.statusText = status
        }
      )

      this.ageText = pipelineResult.finalResult.age
      this.genderText = pipelineResult.finalResult.gender
      this.expressionText = pipelineResult.finalResult.expression

      this.ageProbText = this.formatProb(pipelineResult.finalResult.ageProb)
      this.genderProbText = this.formatProb(pipelineResult.finalResult.genderProb)
      this.exprProbText = this.formatProb(pipelineResult.finalResult.exprProb)

      this.debugFacePngPath = pipelineResult.debugPngPath

      try {
        const stat = fs.statSync(this.debugFacePngPath)
        this.canSaveFaceToAlbum = stat.isFile()
      } catch (_) {
        this.canSaveFaceToAlbum = false
      }

      if (pipelineResult.usedFallbackCenterCrop) {
        this.statusText = this.canSaveFaceToAlbum
          ? 'Done (fallback center crop)'
          : 'Done (fallback center crop, no debug png)'
      } else {
        this.statusText = this.canSaveFaceToAlbum
          ? 'Done (face detected)'
          : 'Done (face detected, no debug png)'
      }
    } catch (err) {
      const error: Error = err as Error
      this.statusText = 'Error: ' + error.message
      console.error('[DEBUG] Error = ' + error.message)
      promptAction.showToast({ message: error.message })
    } finally {
      this.isRunning = false
    }
  }

  build() {
    Column({ space: 16 }) {
      Text('Edge AI Face App')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .margin({ top: 24 })

      Text(this.statusText)
        .fontSize(14)
        .width('90%')

      if (this.imageUri.length > 0) {
        Image(this.imageUri)
          .width('90%')
          .height(260)
          .objectFit(ImageFit.Contain)
          .borderRadius(12)
      }

      Button(this.isRunning ? 'Running...' : 'Pick Image & Run')
        .enabled(!this.isRunning)
        .width('80%')
        .height(48)
        .onClick(() => {
          this.runAll()
        })

      SaveButton(this.saveButtonOptions)
        .enabled(this.canSaveFaceToAlbum && !this.isRunning)
        .width('80%')
        .height(48)
        .onClick(async (_event: ClickEvent, result: SaveButtonOnClickResult) => {
          await this.saveDebugFaceToAlbum(result)
        })

      Column({ space: 10 }) {
        Text('Age: ' + this.ageText).fontSize(18)
        Text('Gender: ' + this.genderText).fontSize(18)
        Text('Expression: ' + this.expressionText).fontSize(18)
        Text('Age Prob: ' + this.ageProbText).fontSize(14)
        Text('Gender Prob: ' + this.genderProbText).fontSize(14)
        Text('Expr Prob: ' + this.exprProbText).fontSize(14)
        Text('Debug PNG: ' + (this.canSaveFaceToAlbum ? this.debugFacePngPath : 'not ready'))
          .fontSize(12)
      }
      .width('90%')
      .padding(16)
      .borderRadius(12)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
  }
}