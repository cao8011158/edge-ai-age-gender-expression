import fs from '@ohos.file.fs'
import photoAccessHelper from '@ohos.file.photoAccessHelper'
import hilog from '@ohos.hilog'
import { common } from '@kit.AbilityKit'

const TAG = 'AlbumSaveService'
const DOMAIN = 0xFF00

export class AlbumSaveService {
  static async savePngFileToAlbum(
    context: common.UIAbilityContext,
    srcFilePath: string,
    displayName: string
  ): Promise<string> {
    hilog.info(DOMAIN, TAG, `savePngFileToAlbum enter`)
    hilog.info(DOMAIN, TAG, `srcFilePath=${srcFilePath}`)
    hilog.info(DOMAIN, TAG, `displayName=${displayName}`)

    if (!context) {
      throw new Error('context is null')
    }
    if (!srcFilePath || srcFilePath.length === 0) {
      throw new Error('srcFilePath empty')
    }
    if (!displayName || displayName.length === 0) {
      throw new Error('displayName empty')
    }

    let srcStat: fs.Stat
    try {
      srcStat = fs.statSync(srcFilePath)
      hilog.info(DOMAIN, TAG, `src file exists, size=${srcStat.size}`)
    } catch (error) {
      hilog.error(DOMAIN, TAG, `source debug file not found`)
      throw new Error('source debug file not found: ' + srcFilePath)
    }

    if (!srcStat.isFile()) {
      throw new Error('source path is not a file: ' + srcFilePath)
    }

    const helper = photoAccessHelper.getPhotoAccessHelper(context)
    hilog.info(DOMAIN, TAG, `getPhotoAccessHelper ok`)

    let desFileUri: string
    try {
      desFileUri = await helper.createAsset(
        photoAccessHelper.PhotoType.IMAGE,
        'png'
      )
      hilog.info(DOMAIN, TAG, `createAsset ok, uri=${desFileUri}`)
    } catch (error) {
      hilog.error(DOMAIN, TAG, `createAsset failed: ${JSON.stringify(error)}`)
      throw new Error('createAsset failed: ' + JSON.stringify(error))
    }

    if (!desFileUri || desFileUri.length === 0) {
      throw new Error('createAsset returned empty uri')
    }

    const srcFile = fs.openSync(srcFilePath, fs.OpenMode.READ_ONLY)
    hilog.info(DOMAIN, TAG, `open src ok, fd=${srcFile.fd}`)

    const desFile = fs.openSync(
      desFileUri,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE
    )
    hilog.info(DOMAIN, TAG, `open dest ok, fd=${desFile.fd}`)

    let totalWritten: number = 0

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
          totalWritten += bytesRead
        } else {
          const chunk = buffer.slice(0, bytesRead)
          fs.writeSync(desFile.fd, chunk)
          totalWritten += bytesRead
        }
      }

      hilog.info(DOMAIN, TAG, `write finished, totalWritten=${totalWritten}`)

      try {
        fs.fsyncSync(desFile.fd)
        hilog.info(DOMAIN, TAG, `fsync ok`)
      } catch (error) {
        hilog.error(DOMAIN, TAG, `fsync failed: ${JSON.stringify(error)}`)
      }
    } finally {
      try {
        fs.closeSync(srcFile)
        hilog.info(DOMAIN, TAG, `close src ok`)
      } catch (error) {
        hilog.error(DOMAIN, TAG, `close src failed: ${JSON.stringify(error)}`)
      }

      try {
        fs.closeSync(desFile)
        hilog.info(DOMAIN, TAG, `close dest ok`)
      } catch (error) {
        hilog.error(DOMAIN, TAG, `close dest failed: ${JSON.stringify(error)}`)
      }
    }

    hilog.info(DOMAIN, TAG, `save success, uri=${desFileUri}`)
    return desFileUri
  }

  static buildAlbumFileName(prefix: string = 'edge_face'): string {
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
}