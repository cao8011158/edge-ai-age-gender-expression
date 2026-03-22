// entry/src/main/ets/ModelAssetService.ets

import { common } from '@kit.AbilityKit'
import { resourceManager } from '@kit.LocalizationKit'
import { fileIo as fs } from '@kit.CoreFileKit'

export class ModelAssetService {
  private static readonly MODEL_FILE_NAME: string = 'model_fp32.ms'

  static async ensureModelCopied(context: common.UIAbilityContext): Promise<string> {
    const filesDir: string = context.filesDir
    const targetPath: string = filesDir + '/' + ModelAssetService.MODEL_FILE_NAME

    let exists: boolean = false
    try {
      exists = fs.accessSync(targetPath)
    } catch (_err) {
      exists = false
    }

    if (exists) {
      return targetPath
    }

    const rm: resourceManager.ResourceManager = context.resourceManager
    const modelBuffer: Uint8Array = await rm.getRawFileContent(ModelAssetService.MODEL_FILE_NAME)

    if (modelBuffer.length === 0) {
      throw new Error('rawfile model is empty')
    }

    let file: fs.File | undefined = undefined
    try {
      file = fs.openSync(
        targetPath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC
      )

      fs.writeSync(file.fd, modelBuffer.buffer)

      return targetPath
    } catch (err) {
      const error: Error = err as Error
      throw new Error('copy model failed: ' + error.message)
    } finally {
      if (file !== undefined) {
        fs.closeSync(file)
      }
    }
  }
}