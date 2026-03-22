// entry/src/main/ets/services/ModelInferenceService.ets

import mindSporeLite from '@ohos.ai.mindSporeLite'
import { BusinessError } from '@kit.BasicServicesKit'

interface MSTensorLike {
  setData(data: ArrayBuffer): void
  getData(): Float32Array | ArrayBuffer
}

interface ModelLike {
  getInputs(): MSTensorLike[]
  predict(inputs: MSTensorLike[]): Promise<MSTensorLike[]>
}

export class ModelInferenceResult {
  ageLogit: number = 0
  genderLogit: number = 0
  exprLogit: number = 0
}

export class ModelInferenceService {
  private model: ModelLike | null = null
  private isInitialized: boolean = false

  async init(modelPath: string): Promise<void> {
    if (this.isInitialized) {
      return
    }

    if (modelPath.length === 0) {
      throw new Error('model path empty')
    }

    try {
      console.info('[DEBUG][Model] init modelPath=' + modelPath)
      const loadedModel = await mindSporeLite.loadModelFromFile(modelPath)
      this.model = loadedModel as object as ModelLike
      this.isInitialized = true
      console.info('[DEBUG][Model] loadModelFromFile success')
    } catch (err) {
      const e: BusinessError = err as BusinessError
      throw new Error('loadModelFromFile failed: ' + e.message)
    }
  }

  private firstNFloatText(data: Float32Array, count: number = 8): string {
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

  private calcFloatFingerprint(data: Float32Array): string {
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

  private toFloat32(data: Float32Array | ArrayBuffer): Float32Array {
    return data instanceof Float32Array ? new Float32Array(data) : new Float32Array(data)
  }

  private float32ToArrayBuffer(data: Float32Array): ArrayBuffer {
    const buffer: ArrayBuffer = new ArrayBuffer(data.length * 4)
    const view: Float32Array = new Float32Array(buffer)
    view.set(data)
    return buffer
  }

  private comparePrefix(a: Float32Array, b: Float32Array, count: number = 16): boolean {
    const limit: number = Math.min(count, a.length, b.length)

    let i: number
    for (i = 0; i < limit; i++) {
      const diff: number = Math.abs(a[i] - b[i])
      if (diff > 1e-6) {
        return false
      }
    }
    return true
  }

  private verifyInputWasWritten(inputTensor: MSTensorLike, expectedInput: Float32Array): void {
    let raw: Float32Array | ArrayBuffer

    try {
      raw = inputTensor.getData()
    } catch (err) {
      const e: BusinessError = err as BusinessError
      throw new Error('input tensor getData failed after setData: ' + e.message)
    }

    const readback: Float32Array = this.toFloat32(raw)

    console.info('[DEBUG][Model] Input Readback FP = ' + this.calcFloatFingerprint(readback))
    console.info('[DEBUG][Model] Input Readback[0:8] = ' + this.firstNFloatText(readback, 8))

    if (readback.length === 0) {
      throw new Error('setData failed: input tensor readback is empty')
    }

    if (readback.length !== expectedInput.length) {
      throw new Error(
        'setData failed: input tensor readback length mismatch, expected=' +
        expectedInput.length.toString() +
          ', actual=' +
        readback.length.toString()
      )
    }

    if (!this.comparePrefix(readback, expectedInput, 16)) {
      throw new Error(
        'setData failed: input tensor readback does not match provided input. ' +
          'Do not trust current prediction result.'
      )
    }
  }

  async run(
    inputData: Float32Array,
    modelPath?: string
  ): Promise<ModelInferenceResult> {
    if (!this.isInitialized) {
      if (modelPath === undefined || modelPath.length === 0) {
        throw new Error('model not initialized')
      }
      await this.init(modelPath)
    }

    if (this.model === null) {
      throw new Error('model null')
    }

    const expected: number = 1 * 3 * 224 * 224
    if (inputData.length !== expected) {
      throw new Error('input length wrong: ' + inputData.length.toString())
    }

    const inputs: MSTensorLike[] = this.model.getInputs()
    if (inputs.length === 0) {
      throw new Error('model inputs empty')
    }

    const inputCopy: Float32Array = new Float32Array(inputData)

    console.info('[DEBUG][Model] Input FP = ' + this.calcFloatFingerprint(inputCopy))
    console.info('[DEBUG][Model] Input[0:8] = ' + this.firstNFloatText(inputCopy, 8))
    console.info(
      '[DEBUG][Model] Input meta = length=' + inputCopy.length.toString() +
        ', byteLength=' + inputCopy.byteLength.toString()
    )

    const inputBuffer: ArrayBuffer = this.float32ToArrayBuffer(inputCopy)
    console.info('[DEBUG][Model] Input buffer byteLength=' + inputBuffer.byteLength.toString())

    try {
      inputs[0].setData(inputBuffer)
      console.info('[DEBUG][Model] setData(ArrayBuffer) called')
    } catch (err) {
      const e: BusinessError = err as BusinessError
      throw new Error('setData threw exception: ' + e.message)
    }

    this.verifyInputWasWritten(inputs[0], inputCopy)

    let outputs: MSTensorLike[]
    try {
      outputs = await this.model.predict(inputs)
    } catch (err) {
      const e: BusinessError = err as BusinessError
      throw new Error('predict failed: ' + e.message)
    }

    if (outputs.length < 3) {
      throw new Error('invalid outputs, outputs.length=' + outputs.length.toString())
    }

    const ageRaw: Float32Array | ArrayBuffer = outputs[0].getData()
    const genderRaw: Float32Array | ArrayBuffer = outputs[1].getData()
    const exprRaw: Float32Array | ArrayBuffer = outputs[2].getData()

    const ageData: Float32Array = this.toFloat32(ageRaw)
    const genderData: Float32Array = this.toFloat32(genderRaw)
    const exprData: Float32Array = this.toFloat32(exprRaw)

    if (ageData.length === 0 || genderData.length === 0 || exprData.length === 0) {
      throw new Error('output tensor empty')
    }

    console.info('[DEBUG][Model] ageData = ' + this.firstNFloatText(ageData, 4))
    console.info('[DEBUG][Model] genderData = ' + this.firstNFloatText(genderData, 4))
    console.info('[DEBUG][Model] exprData = ' + this.firstNFloatText(exprData, 4))

    const result: ModelInferenceResult = new ModelInferenceResult()
    result.ageLogit = Number(ageData[0])
    result.genderLogit = Number(genderData[0])
    result.exprLogit = Number(exprData[0])

    console.info(
      '[DEBUG][Model] logits = age=' + result.ageLogit.toString() +
        ', gender=' + result.genderLogit.toString() +
        ', expr=' + result.exprLogit.toString()
    )

    return result
  }

  release(): void {
    this.model = null
    this.isInitialized = false
    console.info('[DEBUG][Model] release')
  }
}