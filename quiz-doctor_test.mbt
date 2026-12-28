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
test "空输入报 empty-quiz-bank 而非全部通过" {
  let report = @quiz-doctor.check_quiz("", @quiz-doctor.default_options())
  assert_eq(report.question_count, 0)
  assert_true(kinds_of(report).contains("empty-quiz-bank"))
  assert_true(report.has_errors())
  let blank = @quiz-doctor.check_quiz("  \n\n", @quiz-doctor.default_options())
  assert_true(kinds_of(blank).contains("empty-quiz-bank"))
}

///|
test "check 空选项（编号跳号）被检出" {
  let content = "1. 题干\nA. 甲\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("empty-option"))
}

///|
test "check 答案字母重复被检出" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AA\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-answer"))
}

///|
test "severity 解析缺失为 warning 其余 error" {
  assert_eq(@quiz-doctor.IssueKind::MissingExplanation.severity(), "warning")
  assert_eq(@quiz-doctor.IssueKind::MissingAnswer.severity(), "error")
}

///|
test "compute_stats 答案分布与通过数" {
  let content = "1. 第一题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n\n2. 第二题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AB\n\n3. 第三题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.question_count, 3)
  assert_eq(stats.single_choice, 1)
  assert_eq(stats.multiple_choice, 1)
  assert_eq(stats.missing_answer, 1)
  assert_eq(stats.with_explanation, 2)
  assert_eq(stats.answer_counts[0], 2)
  assert_eq(stats.answer_counts[1], 1)
  assert_eq(stats.clean_questions, 1)
  assert_eq(stats.warning_count, 1)
}

///|
test "report_to_json 结构与转义" {
  let content = "1. 题干\"引号\"\nA. 甲\nB. 乙\n"
  let json = @quiz-doctor.report_to_json(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(json.contains("\"question_count\":1"))
  assert_true(json.contains("\"kind\":\"missing-answer\""))
  assert_true(json.contains("\"severity\":\"error\""))
}

///|
test "questions_to_json 含题干选项答案" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：北京。\n",
  )
  let json = @quiz-doctor.questions_to_json(qs)
  assert_true(json.contains("\"stem\":\"首都是？\""))
  assert_true(json.contains("\"answer\":\"B\""))
  assert_true(json.contains("\"北京\""))
}

///|
test "stats_to_json 与 render_markdown" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_true(
    @quiz-doctor.stats_to_json(stats).contains("\"clean_questions\":1"),
  )
  let md = @quiz-doctor.render_markdown(report, stats)
  assert_true(md.contains("# 题库质检报告"))
  assert_true(md.contains("全部通过"))
}

///|
test "parse_quiz 第N题与小写全角选项" {
  let content = "第1题：首都是哪里？\na. 上海\nｂ. 北京\nC. 广州\nD. 深圳\n答案是Ｂ\n解析：北京。\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].stem, "首都是哪里？")
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[0].answer, "B")
}

///|
test "parse_quiz 解析几何不被误判为解析行" {
  let content = "1. 解析几何研究什么？\nA. 图形\nB. 声音\nC. 味道\nD. 温度\n答案：A\n解析：坐标与图形。\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].stem, "解析几何研究什么？")
  assert_eq(qs[0].explanation, "坐标与图形。")
}

///|
test "parse_quiz 选项与解析多行续写" {
  let content = "1. 题干\nA. 第一行\n续写部分\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：\n因为甲正确。\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].options[0], "第一行续写部分")
  assert_eq(qs[0].explanation, "因为甲正确。")
}

///|
test "check 选项重复忽略标点与大小写" {
  let content = "1. 题干\nA. Beijing。\nB. beijing\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-option"))
}

///|
test "check 重复答案字母不重复报 answer-not-in-options" {
  let content = "1. 题干\nA. 甲\nB. 乙\n答案：EE\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, {
    min_options: 2,
    require_explanation: true,
  })
  let mut n = 0
  for issue in report.issues {
    if issue.kind.name() == "answer-not-in-options" {
      n = n + 1
    }
  }
  assert_eq(n, 1)
  assert_true(kinds_of(report).contains("duplicate-answer"))
}

///|
test "compute_stats 重复字母按单选计且 clean 不为负" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AA\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.single_choice, 1)
  assert_eq(stats.multiple_choice, 0)
  assert_eq(stats.answer_counts[0], 1)
  let empty_stats = @quiz-doctor.compute_stats(
    [],
    @quiz-doctor.check_quiz("", @quiz-doctor.default_options()),
  )
  assert_eq(empty_stats.clean_questions, 0)
}

///|
test "Report error/warning 计数与 has_errors" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n"
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.warning_count(), 1)
  assert_eq(report.error_count(), 0)
  assert_true(!report.has_errors())
}

///|
test "questions_to_json 控制字符转义为 unicode" {
  // 解析时控制字符已被清理；手工构造的题目导出时仍须转义
  let qs : Array[@quiz-doctor.Question] = [
    {
      index: 1,
      stem: "题干\u{0001}尾",
      options: ["甲"],
      answer: "A",
      explanation: "略",
      duplicate_labels: "",
      conflicting_answers: "",
    },
  ]
  let json = @quiz-doctor.questions_to_json(qs)
  assert_true(json.contains("\\u0001"))
  let parsed = @quiz-doctor.parse_quiz(
    "1. 题干\u{0001}尾\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n",
  )
  assert_eq(parsed[0].stem, "题干尾")
}

///|
test "parse_quiz 前言标题不生成幻影题" {
  let content = "期末复习题库\n共 100 题\n1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].stem, "首都是？")
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "parse_quiz 正确答案与答案解析前缀" {
  let content = "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n正确答案：B\n答案解析：北京是首都。\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "北京是首都。")
  assert_eq(qs[0].options[3], "深圳")
}

///|
test "parse_quiz 小数续行不拆题" {
  let content = "1. 计算下面式子\n3.14 乘以 2 等于？\nA. 6.28\nB. 3.14\nC. 1\nD. 2\n答案：A\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_true(qs[0].stem.contains("3.14"))
}

///|
test "check 选项字母重复被检出且不覆盖" {
  let content = "1. 题干\nA. 甲\nA. 乙\nB. 丙\nC. 丁\nD. 戊\n答案：A\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].options[0], "甲")
  assert_eq(qs[0].duplicate_labels, "A")
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-option-label"))
}

///|
test "parse_quiz 中文题号与括号选项" {
  let content = "第一题 首都是？\n(A) 上海\n(B) 北京\n(C) 广州\n(D) 深圳\n答案：B\n解析：略\n\n第二题 1+1 等于？\nA. 1\nB. 2\nC. 3\nD. 4\n答案：B\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[1].answer, "B")
}

///|
test "parse_quiz 章节标题不污染解析" {
  let content = "1. 第一题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：因为甲。\n\n二、多选题\n每题至少两个答案\n2. 第二题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AB\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].explanation, "因为甲。")
}

///|
test "check 手工构造小写答案归一化" {
  let q : @quiz-doctor.Question = {
    index: 1,
    stem: "题干",
    options: ["甲", "乙", "丙", "丁"],
    answer: "a b",
    explanation: "略",
    duplicate_labels: "",
    conflicting_answers: "",
  }
  let report = @quiz-doctor.check_questions([q], @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
  let stats = @quiz-doctor.compute_stats([q], report)
  assert_eq(stats.multiple_choice, 1)
  assert_eq(stats.answer_counts[0], 1)
}

///|
test "compute_stats index 重复时 clean 按位置计" {
  let mk = fn(stem : String) -> @quiz-doctor.Question {
    {
      index: 1,
      stem,
      options: ["甲", "乙", "丙", "丁"],
      answer: "A",
      explanation: "略",
      duplicate_labels: "",
      conflicting_answers: "",
    }
  }
  let qs = [mk("第一题"), mk("第二题")]
  let report : @quiz-doctor.Report = {
    question_count: 2,
    issues: [
      {
        question_index: 1,
        question_position: 1,
        kind: @quiz-doctor.IssueKind::MissingAnswer,
        message: "x",
      },
    ],
  }
  // 两题 index 都是 1，但问题只针对位置 1，另一题仍算干净
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.clean_questions, 1)
}

///|
test "check min_options 钳制到 0..26" {
  let content = "1. 题干\nA. 甲\nB. 乙\nC. 丙\nD. 丁\nE. 戊\nF. 己\nG. 庚\nH. 辛\n答案：A\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, {
    min_options: 99,
    require_explanation: true,
  })
  // 钳制到 26 后 8 个选项仍不足（而非按 99 误报或溢出）
  assert_true(kinds_of(report).contains("too-few-options"))
}

///|
test "parse_quiz 同行选项与题干内嵌选项" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都是？\nA. 上海 B. 北京 C. 广州 D. 深圳\n答案：B\n解析：略\n\n2. 1+1等于？ A. 1 B. 2 C. 3 D. 4\n答案：B\n解析：略\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[1].stem, "1+1等于？")
  assert_eq(qs[1].options[3], "4")
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "parse_quiz Markdown 与全角空格" {
  let content = "### 1. 首都是？\n- A. 上海\n- **B.** 北京\n\u{3000}C. 广州\n- D. 深圳\n> 答案：B\n> 解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].answer, "B")
}

///|
test "check 判断与填空文本答案不误报" {
  let content = "1. 地球是圆的。\n答案：对\n解析：略\n\n2. 中国的首都是____。\n答案：北京\n解析：略\n\n3. 太阳从东边升起。\nA. 正确\nB. 错误\n答案：对\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
  let qs = @quiz-doctor.parse_quiz(content)
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.single_choice, 3)
  assert_eq(stats.missing_answer, 0)
  assert_eq(stats.answer_counts[0], 1)
}

///|
test "check 文本答案不在选项被检出" {
  let content = "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：南京\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("answer-not-in-options"))
  let ok = @quiz-doctor.check_quiz(
    "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：北京\n解析：略\n",
    @quiz-doctor.default_options(),
  )
  assert_eq(ok.issues.length(), 0)
}

///|
test "parse_quiz 文末答案汇总" {
  let content = "1. 甲题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n\n2. 乙题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n\n3. 丙题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n\n参考答案\n1-3：BAC\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 3)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[1].answer, "A")
  assert_eq(qs[2].answer, "C")
  let inline = @quiz-doctor.parse_quiz(
    "1. 甲题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n2. 乙题\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n参考答案：1.B 2.A\n",
  )
  assert_eq(inline[0].answer, "B")
  assert_eq(inline[1].answer, "A")
}

///|
test "check 答案冲突被检出且保留先到" {
  let content = "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n答案：C\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].conflicting_answers, "C")
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("conflicting-answer"))
}

///|
test "parse_quiz 故选详解与英文前缀" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n故选：B\n【详解】北京是首都。\n\n2. Capital?\nA. Shanghai\nB. Beijing\nC. Guangzhou\nD. Shenzhen\nAnswer: B\nExplanation: Beijing.\n",
  )
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "北京是首都。")
  assert_eq(qs[1].answer, "B")
  assert_eq(qs[1].explanation, "Beijing.")
}

///|
test "parse_quiz Q编号中文编号与括号选项" {
  let qs = @quiz-doctor.parse_quiz(
    "Q1. 首都是？\n【A】上海\n【B】北京\n【C】广州\n【D】深圳\n答案：B\n解析：略\n\n二、1+1等于？\nA. 1\nB. 2\nC. 3\nD. 4\n答案：B\n解析：略\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[1].stem, "1+1等于？")
}

///|
test "parse_quiz 解析枚举不误拆题" {
  let content = "1. 首都是？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：理由如下：\n1. 北京是首都\n2. 上海是直辖市\nA. 上海不是首都\n\n2. 1+1等于？\nA. 1\nB. 2\nC. 3\nD. 4\n答案：B\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[1].stem, "1+1等于？")
  assert_eq(qs[0].duplicate_labels, "")
}

///|
test "parse_quiz 题干内嵌答案与超H选项" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都是（ B ）？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n解析：略\n\n2. 选出质数\nA. 2\nB. 3\nC. 5\nD. 7\nE. 11\nF. 13\nG. 17\nH. 19\nI. 23\nJ. 29\n答案：ABCDEFGHIJ\n解析：略\n",
  )
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[1].options.length(), 10)
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.answer_counts.length(), 26)
  assert_eq(stats.answer_counts[9], 1)
}

///|
test "parse_quiz Markdown 表格题库" {
  let content = "| 题号 | 题干 | A | B | C | D | 答案 | 解析 |\n|---|---|---|---|---|---|---|---|\n| 1 | 首都是？ | 上海 | 北京 | 广州 | 深圳 | B | 北京是首都 |\n| 2 | 1+1等于？ | 1 | 2 | 3 | 4 | B | 略 |\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].stem, "首都是？")
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "北京是首都")
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "parse_quiz 答案在选项前与多段解析保留" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都是？\n答案：B\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n解析：第一版。\n解析：第二版。\n",
  )
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].explanation, "第一版。第二版。")
}

///|
test "check Unicode 空白与组合字符查重" {
  // NBSP/零宽空格差异、预组合 é 与组合重音都算重复题
  let content = "1. Café 在哪里？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n2. Cafe\u{301} 在哪里\u{200B}\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n3. 中国的\u{00A0}首都是哪里\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n4. 中国的首都是哪里？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  let mut dups = 0
  for k in kinds {
    if k == "duplicate-question" {
      dups = dups + 1
    }
  }
  assert_eq(dups, 2)
}

///|
test "parse_quiz NBSP 选项与 emoji 文本答案" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 首都？\nA.\u{00A0}上海\nB.\u{00A0}北京\nC. 广州\nD. 深圳\n答案：北京\n解析：略\n\n2. 哪种水果是红色的？\nA. 🍌\nB. 🍎\nC. 🍇\nD. 🍐\n答案：🍎\n解析：略\n",
  )
  assert_eq(qs[0].options[1], "北京")
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
  let stats = @quiz-doctor.compute_stats(qs, report)
  assert_eq(stats.answer_counts[1], 2)
}

///|
test "parse_quiz HTML 实体与 Markdown 内联标记" {
  let qs = @quiz-doctor.parse_quiz(
    "1. Tom &amp; Jerry &lt;动画&gt; *斜体* `代码` [链接](https://example.com) ~~删除~~ 2*3 等于？\nA. 猫 &amp; 鼠\nB. 狗\nC. 鸟\nD. 鱼\n答案：A\n解析：&quot;经典&quot; &#65;&#x42;\n",
  )
  assert_eq(
    qs[0].stem,
    "Tom & Jerry <动画> 斜体 代码 链接 删除 2*3 等于？",
  )
  assert_eq(qs[0].options[0], "猫 & 鼠")
  assert_eq(qs[0].explanation, "\"经典\" AB")
}

///|
test "parse_quiz 表格答案列在选项前与转义竖线" {
  let content = "| 题干 | 答案 | A | B | C | D | 解析 |\n|---|---|---|---|---|---|---|\n| 首都？ | B | 上海 | 北京 | 广州 | 深圳 | 略 |\n| a \\| b 是什么？ | A | 甲 | 乙 | 丙 | 丁 | 略 |\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].options[1], "北京")
  assert_eq(qs[1].stem, "a | b 是什么？")
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "check 纯标点答案按缺答案且数字填空合法" {
  let mk = fn(answer : String) -> @quiz-doctor.Question {
    {
      index: 1,
      stem: "填空",
      options: [],
      answer,
      explanation: "略",
      duplicate_labels: "",
      conflicting_answers: "",
    }
  }
  let bad = @quiz-doctor.check_questions(
    [mk("!!!")],
    @quiz-doctor.default_options(),
  )
  assert_true(kinds_of(bad).contains("missing-answer"))
  let bad_stats = @quiz-doctor.compute_stats([mk("!!!")], bad)
  assert_eq(bad_stats.missing_answer, 1)
  let ok = @quiz-doctor.check_questions(
    [mk("123")],
    @quiz-doctor.default_options(),
  )
  assert_eq(ok.issues.length(), 0)
}

///|
test "check 只有 Unicode 空白的字段按空处理" {
  let q : @quiz-doctor.Question = {
    index: 1,
    stem: "\n",
    options: ["\u{00A0}", "乙", "丙", "丁"],
    answer: "B",
    explanation: "\u{00A0}\u{200B}",
    duplicate_labels: "",
    conflicting_answers: "",
  }
  let kinds = kinds_of(
    @quiz-doctor.check_questions([q], @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("empty-stem"))
  assert_true(kinds.contains("empty-option"))
  assert_true(kinds.contains("missing-explanation"))
}

///|
test "parse_quiz 乱序选项按字母归位" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 题干？\nB. 乙\nA. 甲\nD. 丁\nC. 丙\n答案：A\n解析：略\n\n2. 题干二？\nC. 丙\nA. 甲\nB. 乙\nD. 丁\n答案：C\n解析：略\n",
  )
  assert_eq(qs[0].stem, "题干？")
  assert_eq(qs[0].options, ["甲", "乙", "丙", "丁"])
  assert_eq(qs[1].options, ["甲", "乙", "丙", "丁"])
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "parse_quiz 缺答案题后接判断题不吞题" {
  let content = "1. 单选\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：略\n2. 多选\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AB\n解析：略\n3. 缺答案\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：略\n4. 判断\n答案：对\n解析：略\n5. 文本映射\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：乙\n解析：略\n6. 文本不映射\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：戊\n解析：略\n7. 重复字母\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AA\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 7)
  let report = @quiz-doctor.check_questions(qs, @quiz-doctor.default_options())
  let stats = @quiz-doctor.compute_stats(qs, report)
  // 统计恒等式：单选+多选+缺答案 = 总题数
  assert_eq(
    stats.single_choice + stats.multiple_choice + stats.missing_answer,
    7,
  )
  assert_eq(stats.missing_answer, 1)
  assert_eq(stats.multiple_choice, 1)
  assert_eq(stats.clean_questions, 4)
}

///|
test "parse_quiz 只有答案汇总不造幻影题" {
  assert_eq(@quiz-doctor.parse_quiz("参考答案：1.B 2.C\n").length(), 0)
  assert_eq(@quiz-doctor.parse_quiz("参考答案\n1.B 2.C\n").length(), 0)
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(
      "参考答案：1.B 2.C\n",
      @quiz-doctor.default_options(),
    ),
  )
  assert_eq(kinds, ["empty-quiz-bank"])
}

///|
test "questions_to_json 转义 DEL 与行分隔符" {
  let q : @quiz-doctor.Question = {
    index: 1,
    stem: "a\u{007F}b\u{2028}c\u{2029}d🍎",
    options: ["甲"],
    answer: "A",
    explanation: "",
    duplicate_labels: "",
    conflicting_answers: "",
  }
  let json = @quiz-doctor.questions_to_json([q])
  assert_true(json.contains("\\u007f"))
  assert_true(json.contains("\\u2028"))
  assert_true(json.contains("\\u2029"))
  assert_true(json.contains("🍎"))
}

///|
test "report_to_json 含 question_position" {
  let report = @quiz-doctor.check_quiz(
    "1. 题干\nA. 甲\nB. 乙\n答案：C\n",
    @quiz-doctor.default_options(),
  )
  let json = @quiz-doctor.report_to_json(report)
  assert_true(json.contains("\"question_position\":1"))
  assert_eq(report.issues[0].question_position, 1)
}

///|
test "parse_quiz 汇总溢出与带符号题号不误填" {
  let base = "1. 一？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：x\n"
  assert_eq(
    @quiz-doctor.parse_quiz(base + "参考答案：4294967297.B")[0].answer,
    "",
  )
  assert_eq(@quiz-doctor.parse_quiz(base + "参考答案：-1.B")[0].answer, "")
  assert_eq(@quiz-doctor.parse_quiz(base + "参考答案：+1.B")[0].answer, "")
  assert_eq(@quiz-doctor.parse_quiz(base + "参考答案：0.B")[0].answer, "")
}

///|
test "parse_quiz 畸形汇总不冒充文本答案" {
  let base = "1. 一？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n解析：x\n"
  assert_eq(
    @quiz-doctor.parse_quiz(base + "参考答案：1-999999999：AAAA")[0].answer,
    "",
  )
  assert_eq(
    @quiz-doctor.parse_quiz(base + "参考答案：3-1：ABC")[0].answer,
    "",
  )
  // 正常单题参考答案仍可解析
  assert_eq(@quiz-doctor.parse_quiz(base + "参考答案：B")[0].answer, "B")
}

///|
test "parse_quiz 重复汇总冲突去重" {
  let content = "1. 一？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：x\n参考答案：1.B\n参考答案：1.B 1.C 1.B"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].conflicting_answers, "B,C")
}

///|
test "parse_quiz 表格重复表头与多余单元格" {
  let dup = "| 题干 | 答案 | 答案 | 甲 | 乙 | 丙 | 丁 | 解析 |\n|---|---|---|---|---|---|---|---|\n| 一？ | A | B | 甲 | 乙 | 丙 | 丁 | x |"
  let qs = @quiz-doctor.parse_quiz(dup)
  assert_eq(qs[0].answer, "A")
  assert_eq(qs[0].options.length(), 4)
  let pipe = "| 题干 | A | B | C | D | 答案 | 解析 |\n|---|---|---|---|---|---|---|\n| a|b 是什么？ | 甲 | 乙 | 丙 | 丁 | A | x |"
  let qs2 = @quiz-doctor.parse_quiz(pipe)
  assert_eq(qs2[0].stem, "a|b 是什么？")
  assert_eq(qs2[0].answer, "A")
  assert_eq(qs2[0].options.length(), 4)
  assert_eq(qs2[0].explanation, "x")
}

///|
test "parse_quiz 控制字符与终端转义被清理" {
  let content = "1. 题\u{0}干\u{1B}[31m红\u{7F}？\nA. 甲\u{0}\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：x\u{2}"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].stem, "题干[31m红？")
  assert_eq(qs[0].options[0], "甲")
  assert_eq(qs[0].explanation, "x")
}

///|
test "check 手工字段纯标点不误报" {
  let qs : Array[@quiz-doctor.Question] = [
    {
      index: 1,
      stem: "一？",
      options: ["甲", "乙", "丙", "丁"],
      answer: "A",
      explanation: "x",
      duplicate_labels: "!!!@@@",
      conflicting_answers: ",,,",
    },
    {
      index: 2,
      stem: "二？",
      options: ["甲", "乙", "丙", "丁"],
      answer: "A",
      explanation: "x",
      duplicate_labels: "aA",
      conflicting_answers: "A,A",
    },
  ]
  let kinds = kinds_of(
    @quiz-doctor.check_questions(qs, @quiz-doctor.default_options()),
  )
  // 第二题 aA 归一化为单个 A，只报一条；冲突项与答案相同不报
  let mut dup_count = 0
  for k in kinds {
    if k == "duplicate-option-label" {
      dup_count = dup_count + 1
    }
  }
  assert_eq(dup_count, 1)
  assert_true(!kinds.contains("conflicting-answer"))
}

///|
test "json 孤立代理与统计钳制" {
  let lone = (55296).unsafe_to_char().to_string()
  let qs : Array[@quiz-doctor.Question] = [
    {
      index: 1,
      stem: lone,
      options: ["甲"],
      answer: "A",
      explanation: "x",
      duplicate_labels: "",
      conflicting_answers: "",
    },
  ]
  assert_true(@quiz-doctor.questions_to_json(qs).contains("\\ud800"))
  let bad : @quiz-doctor.Stats = {
    question_count: -1,
    single_choice: 0,
    multiple_choice: 0,
    missing_answer: 0,
    with_explanation: 0,
    answer_counts: [1, -2],
    error_count: 0,
    warning_count: 0,
    clean_questions: 99,
  }
  let json = @quiz-doctor.stats_to_json(bad)
  assert_true(json.contains("\"question_count\":0"))
  assert_true(json.contains("\"answer_counts\":[1,0,0,0"))
}

///|
test "markdown 转义反斜杠竖线与控制字符" {
  let report : @quiz-doctor.Report = {
    question_count: 1,
    issues: [
      {
        question_index: 1,
        question_position: 1,
        kind: MissingAnswer,
        message: "a\\|b\u{1B}[31m",
      },
    ],
  }
  let stats = @quiz-doctor.compute_stats([], report)
  let md = @quiz-doctor.render_markdown(report, stats)
  assert_true(md.contains("a\\\\\\|b[31m"))
  assert_true(!md.contains("\u{1B}"))
}

///|
test "parse_quiz 超长畸形行不平方级" {
  let parts : Array[String] = []
  for _ in 0..<20000 {
    parts.push("[")
  }
  let brackets = parts.join("")
  let qs = @quiz-doctor.parse_quiz(
    "1. " +
    brackets +
    "题？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：x",
  )
  assert_eq(qs.length(), 1)
  let parts2 : Array[String] = []
  for _ in 0..<20000 {
    parts2.push("> ")
  }
  let qs2 = @quiz-doctor.parse_quiz(
    parts2.join("") +
    "1. 题？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：A\n解析：x",
  )
  assert_eq(qs2[0].stem, "题？")
  let parts3 : Array[String] = []
  for _ in 0..<25000 {
    parts3.push("AB")
  }
  let qs3 = @quiz-doctor.parse_quiz(
    "1. 题？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：" +
    parts3.join("") +
    "\n解析：x",
  )
  let kinds = kinds_of(
    @quiz-doctor.check_questions(qs3, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-answer"))
}

///|
test "parse_quiz 答案汇总答案前缀与括号标题" {
  let base = "1. 题一\nA. 甲 B. 乙 C. 丙 D. 丁\n2. 题二\nA. 甲 B. 乙 C. 丙 D. 丁\n"
  for
    suffix in [
      "答案：1.A 2.B\n", "【参考答案】\n1.A 2.B\n", "【参考答案】1.A 2.B\n",
      "【答案】1.A 2.B\n",
    ] {
    let qs = @quiz-doctor.parse_quiz(base + suffix)
    assert_eq(qs.length(), 2)
    assert_eq(qs[0].answer, "A")
    assert_eq(qs[1].answer, "B")
  }
}

///|
test "parse_quiz 解析汇总分发与故选提取" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 题一\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：A\n2. 题二\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：B\n解析：1.甲正确。2.乙正确。\n",
  )
  assert_eq(qs[0].explanation, "甲正确。")
  assert_eq(qs[1].explanation, "乙正确。")
  let qs2 = @quiz-doctor.parse_quiz(
    "1. 题干\nA. 甲 B. 乙 C. 丙 D. 丁\n解析：甲错误，乙正确，故选B。\n2. 题二\nA. 甲 B. 乙 C. 丙 D. 丁\n解析：A选项错误，B选项也不对。\n",
  )
  assert_eq(qs2[0].answer, "B")
  assert_eq(qs2[1].answer, "")
}

///|
test "parse_quiz 圈号全角题号与CR换行" {
  let qs = @quiz-doctor.parse_quiz(
    "① 题一\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：A\n解析：甲。\n② 题二\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：B\n解析：乙。\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[1].answer, "B")
  let qs2 = @quiz-doctor.parse_quiz(
    "１．题一\nＡ．甲 Ｂ．乙 Ｃ．丙 Ｄ．丁\n答案：Ａ\n解析：甲。\n２．题二\nＡ．甲 Ｂ．乙 Ｃ．丙 Ｄ．丁\n答案：Ｂ\n解析：乙。\n",
  )
  assert_eq(qs2.length(), 2)
  assert_eq(qs2[0].stem, "题一")
  let qs3 = @quiz-doctor.parse_quiz(
    "1. 题一\rA. 甲 B. 乙 C. 丙 D. 丁\r答案：A\r解析：甲。\r2. 题二\rA. 甲 B. 乙 C. 丙 D. 丁\r答案：B\r解析：乙。",
  )
  assert_eq(qs3.length(), 2)
  assert_eq(qs3[1].answer, "B")
}

///|
test "parse_quiz 罗马章节材料题与小题" {
  let qs = @quiz-doctor.parse_quiz(
    "Ⅰ、单选题\n1. 题一\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：A\n解析：甲。\nⅡ、多选题\n2. 题二\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：AB\n解析：甲乙。\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].explanation, "甲。")
  let qs2 = @quiz-doctor.parse_quiz(
    "阅读下面材料，回答问题。\n材料：小明有3个苹果，小红有5个。\n1. 两人共有几个？\nA. 6 B. 7 C. 8 D. 9\n答案：C\n解析：3+5=8。\n",
  )
  assert_eq(qs2.length(), 1)
  assert_true(qs2[0].stem.contains("材料：小明有3个苹果"))
  let qs3 = @quiz-doctor.parse_quiz(
    "1. 阅读材料。\n(1) 第一小题\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：A\n解析：甲。\n(2) 第二小题\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：B\n解析：乙。\n",
  )
  assert_eq(qs3.length(), 2)
  assert_true(qs3[0].stem.contains("阅读材料"))
  // 普通判断题无选项不被材料逻辑误吞
  let qs4 = @quiz-doctor.parse_quiz(
    "1. 地球是圆的\n2. 太阳从西边升起\n参考答案：1.对 2.错\n",
  )
  assert_eq(qs4.length(), 2)
  assert_eq(qs4[1].answer, "错")
}

///|
test "parse_quiz 空格分隔多选不误拆文本答案" {
  let qs = @quiz-doctor.parse_quiz(
    "1. 多选\nA. 甲 B. 乙 C. 丙 D. 丁\n答案：a c d\n解析：甲丙丁。\n2. 首都是\nA. Beijing B. Shanghai C. Guangzhou D. Shenzhen\n答案：Beijing City\n解析：北京。\n",
  )
  assert_eq(qs[0].answer, "ACD")
  assert_eq(qs[1].answer, "Beijing City")
}

///|
test "parse_quiz 英文答案前缀与多选分隔" {
  let qs = @quiz-doctor.parse_quiz(
    "Question 1: What is 2+2?\nA. 3\nB. 4\nC. 5\nD. 6\nCorrect answer: B\nRationale: Addition.\n\nQuestion 2. Select primes.\nA. 2\nB. 3\nC. 4\nD. 9\nAnswers: A and B\nExplanation: primes\n\n3. Fruits?\nA. Apple\nB. Car\nC. Banana\nD. Bus\nAnswer: A, C\nExplanation: fruit\n\n4. Capital?\nA. London\nB. Paris\nC. Berlin\nD. Madrid\nThe answer is Option B\nExplanation: geo\n",
  )
  assert_eq(qs.length(), 4)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "Addition.")
  assert_eq(qs[1].answer, "AB")
  assert_eq(qs[2].answer, "AC")
  assert_eq(qs[3].answer, "B")
}

///|
test "parse_quiz 英文汇总与章节标题" {
  let qs = @quiz-doctor.parse_quiz(
    "Part I: Multiple Choice\n1. Capital of France?\nA. London\nB. Paris\nC. Berlin\nD. Madrid\nExplanation: geo\n\nSection B\n2. Capital of Spain?\nA. London\nB. Paris\nC. Berlin\nD. Madrid\nExplanation: geo\n\nAnswer Key: 1.B 2-D\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[1].answer, "D")
  assert_eq(qs[0].explanation, "geo")
  let qs2 = @quiz-doctor.parse_quiz(
    "1. Capital?\nA. London B. Paris C. Berlin D. Madrid\n\n2. Sum?\nA. 3 B. 4 C. 5 D. 6\n\nAnswers:\n1. B\n2. B\n",
  )
  assert_eq(qs2.length(), 2)
  assert_eq(qs2[1].answer, "B")
}

///|
test "check 英文判断 YesNo 与 TF 不误报" {
  let report = @quiz-doctor.check_quiz(
    "1. Is the sky blue?\nA. Yes\nB. No\nAnswer: Yes\nExplanation: Rayleigh.\n\n2. Water is wet.\nAnswer: T\nExplanation: Yes.\n\n3. Fire is cold.\nAnswer: F\nExplanation: No.\n",
    @quiz-doctor.default_options(),
  )
  assert_eq(report.issues.length(), 0)
}

///|
test "parse_quiz 代码围栏与编号代码行" {
  let qs = @quiz-doctor.parse_quiz(
    "1. Output?\n```python\n1. x = 1\n2. print(x)\n```\nA. 1\nB. 2\nC. error\nD. none\nAnswer: A\nExplanation: x\n\n2. Consider:\n1. int a = 1;\n2. print(a);\nWhat prints?\nA. 1\nB. 2\nC. error\nD. none\nAnswer: A\nExplanation: a\n",
  )
  assert_eq(qs.length(), 2)
  assert_true(qs[0].stem.contains("print(x)"))
  assert_eq(qs[0].answer, "A")
  assert_true(qs[1].stem.contains("int a = 1;"))
  assert_eq(qs[1].options.length(), 4)
}

///|
test "parse_quiz Aiken 与 GIFT 格式" {
  let qs = @quiz-doctor.parse_quiz(
    "What is the capital of France?\nA. London\nB. Paris\nC. Berlin\nD. Madrid\nANSWER: B\n\nWhat is 2+2?\nA. 3\nB. 4\nC. 5\nD. 6\nANSWER: B\n",
  )
  assert_eq(qs.length(), 2)
  assert_eq(qs[1].stem, "What is 2+2?")
  let qs2 = @quiz-doctor.parse_quiz(
    "::Capital:: What is the capital of France? {~London =Paris ~Berlin ~Madrid}\n\nEarth is round. {TRUE}\n",
  )
  assert_eq(qs2.length(), 2)
  assert_eq(qs2[0].answer, "B")
  assert_eq(qs2[0].options[1], "Paris")
  assert_eq(qs2[1].answer, "A")
}

///|
test "parse_quiz 英文表格与标记正确答案" {
  let qs = @quiz-doctor.parse_quiz(
    "| Question | A | B | C | D | Answer | Explanation |\n|---|---|---|---|---|---|---|\n| Capital of France? | London | Paris | Berlin | Madrid | B | geography |\n",
  )
  assert_eq(qs.length(), 1)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].answer, "B")
  let qs2 = @quiz-doctor.parse_quiz(
    "| Stem | Options | Answer |\n|---|---|---|\n| Capital? | London; Paris; Berlin; Madrid | B |\n",
  )
  assert_eq(qs2[0].options.length(), 4)
  let qs3 = @quiz-doctor.parse_quiz(
    "1. What is 2+2?\nA. 3\n✓ B. 4\nC. 5\nD. 6\nExplanation: math\n\n2. Sum?\nA. 3\nB. 4 *\nC. 5\nD. 6\nExplanation: math\n",
  )
  assert_eq(qs3[0].answer, "B")
  assert_eq(qs3[0].options[1], "4")
  assert_eq(qs3[1].answer, "B")
  assert_eq(qs3[1].options[1], "4")
}

///|
test "parse_quiz 双语 Passage 与双语答案行" {
  let qs = @quiz-doctor.parse_quiz(
    "Passage: Tom has a cat. The cat is black.\n1. What color is the cat?\nA. white\nB. black\nC. red\nD. blue\n答案 Answer: B\n解析 Explanation: passage\n",
  )
  assert_eq(qs.length(), 1)
  assert_true(qs[0].stem.contains("Passage: Tom has a cat."))
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[0].explanation, "passage")
}

///|
test "罗马数字选项与答案映射" {
  let content = "1. 下列说法正确的是\ni. 甲\nii. 乙\niii. 丙\niv. 丁\n答案：ii\n解析：略\n2. 下列正确的是\nI. 甲\nII. 乙\nIII. 丙\nIV. 丁\n答案：III\n解析：略\n3. 以下正确的是\nⅠ. 甲\nⅡ. 乙\nⅢ. 丙\nⅣ. 丁\n答案：Ⅱ\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 3)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].options[1], "乙")
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[1].answer, "C")
  assert_eq(qs[2].options.length(), 4)
  assert_eq(qs[2].answer, "B")
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "罗马内嵌选项与材料枚举不误拆" {
  let content = "1. 下列说法正确的是 i. 甲 ii. 乙 iii. 丙 iv. 丁\n答案：ii\n解析：略\n2. 阅读材料：i. 第一点 ii. 第二点，下列正确的是\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：B\n解析：略\n3. 阅读材料回答：\n(i) 作者是谁？\n(ii) 主旨是什么？\n答案：甲；乙\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 3)
  assert_eq(qs[0].options.length(), 4)
  assert_eq(qs[0].answer, "B")
  assert_eq(qs[1].options[1], "乙")
  assert_eq(qs[2].options.length(), 0)
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "数学选项负号分数括号不误判重复" {
  let content = "1. x 的值是\nA. 1\nB. -1\nC. 1/2\nD. -1/2\n答案：B\n解析：略\n2. 点坐标是\nA. (1,2)\nB. 1,2\nC. (2,1)\nD. (-1,2)\n答案：A\n解析：略\n3. 已知 $x^2=4$，解是\nA. $2$\nB. $-2$\nC. $\\pm2$\nD. $4$\n答案：$C$\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[2].answer, "C")
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "数学等价选项判重" {
  let content = "1. 值是\nA. ½\nB. 1/2\nC. x²\nD. x^2\n答案：A\n解析：略\n"
  let kinds = kinds_of(
    @quiz-doctor.check_quiz(content, @quiz-doctor.default_options()),
  )
  assert_true(kinds.contains("duplicate-option"))
}

///|
test "图片题干选项与图片答案" {
  let content = "1. 如图 ![三角形](tri.png) 中 AB 长是\nA. ![图A](a.png)\nB. ![图B](b.png)\nC. ![图C](c.png)\nD. ![图D](d.png)\n答案：![B图](b.png)\n解析：略\n2. 如图所示，求 x\n![图](1.png)\nA. 1\nB. 2\nC. 3\nD. 4\n答案：B\n解析：略\n3. 如图所示，求 x\n![图](2.png)\nA. 1\nB. 2\nC. 3\nD. 4\n答案：C\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs[0].answer, "B")
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "多空填空编号答案与逐行续写" {
  let content = "1. 水的化学式是____，二氧化碳的化学式是____。\n答案：(1)H2O (2)CO2\n解析：略\n2. 首都是____，最大城市是____。\n答案：空1：北京；空2：上海\n解析：略\n3. 首都名称____，最大城市名称____。\n答案：北京\n上海\n解析：略\n4. 甲____乙____\n答案：①北京 ②上海\n解析：略\n"
  let qs = @quiz-doctor.parse_quiz(content)
  assert_eq(qs.length(), 4)
  assert_eq(qs[0].answer, "H2O；CO2")
  assert_eq(qs[1].answer, "北京；上海")
  assert_eq(qs[2].answer, "北京；上海")
  assert_eq(qs[3].answer, "北京；上海")
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}

///|
test "多空填空答案个数不符被检出" {
  let content = "1. 甲是____，乙是____，丙是____。\n答案：1；2\n解析：略\n2. 甲是____，乙是____。\n答案：1；2\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  let kinds = kinds_of(report)
  assert_true(kinds.contains("blank-answer-mismatch"))
  assert_eq(report.issues.length(), 1)
}

///|
test "数字与单字母罗马答案按选项序号映射" {
  let content = "1. 正确的是\ni. 甲\nii. 乙\niii. 丙\niv. 丁\nv. 戊\n答案：v\n解析：略\n2. 下列正确的是\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：2\n解析：略\n"
  let report = @quiz-doctor.check_quiz(content, @quiz-doctor.default_options())
  assert_eq(report.issues.length(), 0)
}
