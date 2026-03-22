// entry/src/main/ets/services/ResultPostprocess.ets

export class FinalResult {
  age: string = ''
  gender: string = ''
  expression: string = ''

  ageProb: number = 0
  genderProb: number = 0
  exprProb: number = 0
}

// ✅ 独立函数（不使用 this）
function sigmoid(x: number): number {
  return 1 / (1 + Math.exp(-x))
}

export class ResultPostprocess {

  public static process(
    ageLogit: number,
    genderLogit: number,
    exprLogit: number
  ): FinalResult {

    const result: FinalResult = new FinalResult()

    // ======================
    // Age
    // ======================
    const ageProb: number = sigmoid(ageLogit)
    result.ageProb = ageProb

    if (ageProb >= 0.65) {
      result.age = 'elderly'
    } else {
      result.age = 'adult'
    }

    // ======================
    // Gender
    // ======================
    const genderProb: number = sigmoid(genderLogit)
    result.genderProb = genderProb

    if (genderProb >= 0.5) {
      result.gender = 'female'
    } else {
      result.gender = 'male'
    }

    // ======================
    // Expression
    // ======================
    const exprProb: number = sigmoid(exprLogit)
    result.exprProb = exprProb

    if (exprProb >= 0.5) {
      result.expression = 'happy'
    } else {
      result.expression = 'sad'
    }

    return result
  }
}