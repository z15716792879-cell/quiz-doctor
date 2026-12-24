///|
fn kinds_of(report : @quiz-doctor.Report) -> Array[String] {
  let kinds : Array[String] = []
  for issue in report.issues {
    kinds.push(issue.kind.name())
  }
  kinds
}

///|
test "parse_quiz 解析标准格式" {
  let content = "1. 中国的首都是哪里？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：北京是中国的首都。\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].stem, "中国的首都是哪里？")
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "北京是中国的首都。")
}

///|
test "parse_quiz 兼容 CRLF 与 BOM" {
  let content = "\u{FEFF}1、1+1等于几？\r\nA、1\r\nB、2\r\nC、3\r\nD、4\r\n答案: B\r\n解析: 1+1=2。\r\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].options[3], "4")
}

///|
test "parse_quiz 多题与多选答案" {
  let content = "1. 第一题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n\n2. 第二题（多选）\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AB\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[1].index, 2)
  assert_eq(qs[1].answer, "AB")
}

///|
test "parse_quiz 题干多行续写" {
  let content = "1. 阅读下面材料，\n回答问题：作者是谁？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：C\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].stem, "阅读下面材料，回答问题：作者是谁？")
}

///|
test "check 缺答案被检出" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("missing-answer"))
}

///|
test "check 选项不足被检出" {
  let content = "1. 题干\nA. 甲\nB. 乙\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("too-few-options"))
}

///|
test "check 判断题可用 min_options=2 放行" {
  let content = "1. 地球是圆的。\nA. 对\nB. 错\n答案：A\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, {
    min_options: 2,
    require_explanation: true,
  })
  assert_eq(report.issues.length(), 0)
}

///|
test "check 答案不在选项被检出" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\n答案：D\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, {
      min_options: 2,
      require_explanation: true,
    }),
  )
  assert_true(kinds.contains("answer-not-in-options"))
}

///|
test "check 空题干被检出" {
  let content = "1.\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("empty-stem"))
}

///|
test "check 解析缺失被检出且可关闭" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("missing-explanation"))
  let report = @quiz-doctor.check_quiz(content, {
    min_options: 4,
    require_explanation: false,
  })
  assert_eq(report.issues.length(), 0)
}

///|
test "check 重复题被检出（忽略标点差异）" {
  let content = "1. 中国的首都是哪里？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：略\n\n2. 中国的首都是哪里\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-question"))
}

///|
test "check 选项重复被检出" {
  let content = "1. 题干\nA. 甲\nB. 甲\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-option"))
}

///|
test "check 完美题库零问题" {
  let content = "1. 第一题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：因为甲。\n\n2. 第二题\nA. 子\nB. 丑\nC. 寅\nD. 卯\n答案：D\n解析：因为卯。\n"
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.question_count, 2)
  assert_eq(report.issues.length(), 0)
}

///|
test "render_report 中文报告含建议" {
  let content = "1. 题干\nA. 甲\nB. 乙\n"
  let text = @quiz-doctor.render_report(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(text.contains("题库质检报告"))
  assert_true(text.contains("建议"))
  assert_true(text.contains("缺答案"))
}

///|
test "render_report 全部通过" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let text = @quiz-doctor.render_report(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(text.contains("全部通过"))
}

///|
test "空输入零题零问题" {
  let report = @quiz-doctor.check_quiz("", @quiz-doctor.default_options())
  assert_eq(report.question_count, 0)
  assert_eq(report.issues.length(), 0)
}
