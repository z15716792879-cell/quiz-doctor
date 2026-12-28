///|
/// quiz-doctor: 题库质检工具库。
///
/// 解析常见纯文本题库格式（题干 / A-H 选项 / 答案 / 解析），
/// 检测空题库、缺答案、选项不足、重复题、答案不在选项、空题干、
/// 解析缺失、选项重复、空选项、答案字母重复、选项字母重复等问题，
/// 输出中文报告、统计、JSON 与 Markdown 导出。
/// 全部逻辑为纯函数、零第三方依赖，方便在 CLI、Web 与测试中复用。

///|
/// 一道题。options 为选项文本数组（下标 0 对应 A），
/// answer 为答案字母串（如 "A" 或多选 "AB"），空串表示缺答案。
/// duplicate_labels 记录解析时重复出现的选项字母（如两个 A 记为 "A"），
/// 重复行不覆盖先到的选项，质检时会报 duplicate-option-label。
#derive(Debug, Eq)
pub(all) struct Question {
  index : Int32
  stem : String
  options : Array[String]
  answer : String
  explanation : String
  duplicate_labels : String
}

///|
/// 质检问题类型。
#derive(Debug, Eq)
pub(all) enum IssueKind {
  EmptyStem
  TooFewOptions
  MissingAnswer
  AnswerNotInOptions
  DuplicateQuestion
  DuplicateOption
  MissingExplanation
  EmptyOption
  DuplicateAnswer
  EmptyQuizBank
  DuplicateOptionLabel
}

///|
/// 问题类型的稳定英文标识，方便脚本与 CI 匹配。
pub fn IssueKind::name(self : IssueKind) -> String {
  match self {
    EmptyStem => "empty-stem"
    TooFewOptions => "too-few-options"
    MissingAnswer => "missing-answer"
    AnswerNotInOptions => "answer-not-in-options"
    DuplicateQuestion => "duplicate-question"
    DuplicateOption => "duplicate-option"
    MissingExplanation => "missing-explanation"
    EmptyOption => "empty-option"
    DuplicateAnswer => "duplicate-answer"
    EmptyQuizBank => "empty-quiz-bank"
    DuplicateOptionLabel => "duplicate-option-label"
  }
}

///|
/// 问题类型的中文名。
pub fn IssueKind::label(self : IssueKind) -> String {
  match self {
    EmptyStem => "空题干"
    TooFewOptions => "选项不足"
    MissingAnswer => "缺答案"
    AnswerNotInOptions => "答案不在选项中"
    DuplicateQuestion => "重复题"
    DuplicateOption => "选项重复"
    MissingExplanation => "解析缺失"
    EmptyOption => "选项为空"
    DuplicateAnswer => "答案字母重复"
    EmptyQuizBank => "空题库"
    DuplicateOptionLabel => "选项字母重复"
  }
}

///|
/// 针对每类问题的修复建议。
pub fn IssueKind::suggestion(self : IssueKind) -> String {
  match self {
    EmptyStem => "补全题干，或删除这道空题"
    TooFewOptions =>
      "补齐选项到要求的最少个数（判断题可设 min_options=2）"
    MissingAnswer => "补上「答案：X」一行"
    AnswerNotInOptions =>
      "核对答案字母与选项个数，改答案或补选项"
    DuplicateQuestion => "删除重复题，或改题干区分考点"
    DuplicateOption => "修改重复的选项文本，确保每个选项不同"
    MissingExplanation =>
      "补上「解析：…」，说明为什么选这个答案"
    EmptyOption =>
      "补全该选项文本，或删除多余的选项行并重新编号"
    DuplicateAnswer => "答案中同一字母只保留一次，如 AA 改为 A"
    EmptyQuizBank =>
      "确认题库文件不为空，且题干以题号开头（如「1.」或「第1题」）"
    DuplicateOptionLabel =>
      "同一字母的选项只保留一行，其余改字母或删除"
  }
}

///|
/// 一条质检问题。question_index 为题目序号（从 1 开始）。
#derive(Debug, Eq)
pub(all) struct Issue {
  question_index : Int32
  kind : IssueKind
  message : String
}

///|
/// 质检报告。
#derive(Debug, Eq)
pub(all) struct Report {
  question_count : Int32
  issues : Array[Issue]
}

///|
/// 质检选项。min_options 为每题最少选项数（单选/多选常用 4，
/// 判断题题库可设为 2）；require_explanation 为是否要求每题有解析。
#derive(Debug, Eq)
pub(all) struct Options {
  min_options : Int32
  require_explanation : Bool
}

///|
/// 默认选项：至少 4 个选项，要求解析。
pub fn default_options() -> Options {
  { min_options: 4, require_explanation: true, }
}

///|
/// 去掉 BOM 并统一换行，返回逐行数组。
fn split_lines(content : String) -> Array[String] {
  let mut text = content
  if text.has_prefix("\u{FEFF}") {
    text = text[1:].to_owned()
  }
  let lines : Array[String] = []
  for line in text.split("\n") {
    lines.push(line.trim_end().to_owned())
  }
  lines
}

///|
/// 中文数字字符（第X题 / 章节标题用）。
fn is_chinese_numeral(c : Char) -> Bool {
  c == '零' ||
  c == '一' ||
  c == '二' ||
  c == '三' ||
  c == '四' ||
  c == '五' ||
  c == '六' ||
  c == '七' ||
  c == '八' ||
  c == '九' ||
  c == '十' ||
  c == '百'
}

///|
/// 判断一行是否为题号行，如 "1. 题干"、"2、题干"、"3) 题干"、
/// "(4) 题干"、"第5题：题干"、"第六题 题干"。
/// 是则返回题干部分（可能为空串），否则返回 None。
/// 小数续行（如 "3.14 乘以 2"）不是题号：点号后紧跟数字时不匹配。
fn question_stem(line : String) -> String? {
  let s = line.trim().to_owned()
  if s.has_prefix("第") {
    let rest = s[1:].to_owned()
    let mut j = 0
    for c in rest {
      if c.is_ascii_digit() || is_chinese_numeral(c) {
        j = j + 1
      } else {
        break
      }
    }
    if j > 0 && j < rest.length() && rest[j] == '题' {
      let mut tail = rest[j + 1:].trim().to_owned()
      if tail.has_prefix(":") ||
        tail.has_prefix("：") ||
        tail.has_prefix(".") ||
        tail.has_prefix("、") {
        tail = tail[1:].trim().to_owned()
      }
      return Some(tail)
    }
    return None
  }
  if s.length() >= 3 && (s[0] == '(' || s[0] == '（') {
    let mut j = 1
    while j < s.length() && s[j] >= '0' && s[j] <= '9' {
      j = j + 1
    }
    if j > 1 && j < s.length() && (s[j] == ')' || s[j] == '）') {
      return Some(s[j + 1:].trim().to_owned())
    }
  }
  let mut i = 0
  for c in s {
    if c.is_ascii_digit() {
      i = i + 1
    } else {
      break
    }
  }
  if i == 0 || i >= s.length() {
    return None
  }
  let sep = s[i]
  if sep != '.' && sep != '．' && sep != '、' && sep != ')' && sep != '）' {
    return None
  }
  if (sep == '.' || sep == '．') &&
    i + 1 < s.length() &&
    s[i + 1] >= '0' &&
    s[i + 1] <= '9' {
    return None
  }
  Some(s[i + 1:].trim().to_owned())
}

///|
/// 章节标题行，如 "一、单项选择题"、"第二部分 多选题"。
/// 只在上一题已收尾时由 parse_quiz 跳过，避免污染解析。
fn is_section_heading(line : String) -> Bool {
  let s = line.trim().to_owned()
  if s.length() == 0 || s.length() > 30 {
    return false
  }
  if is_chinese_numeral(s[0].to_int().unsafe_to_char()) {
    let mut j = 0
    while j < s.length() && is_chinese_numeral(s[j].to_int().unsafe_to_char()) {
      j = j + 1
    }
    return j < s.length() && s[j] == '、'
  }
  if s.has_prefix("第") {
    let rest = s[1:].to_owned()
    let mut j = 0
    for c in rest {
      if c.is_ascii_digit() || is_chinese_numeral(c) {
        j = j + 1
      } else {
        break
      }
    }
    if j > 0 && j < rest.length() {
      let tail = rest[j:].to_owned()
      return tail.has_prefix("部分") ||
        tail.has_prefix("章") ||
        tail.has_prefix("节") ||
        tail.has_prefix("类")
    }
  }
  false
}

///|
/// 选项/答案字母转下标：A-H、a-h、全角字母均可，其余返回 -1。
fn letter_index(c : Char) -> Int32 {
  if c >= 'A' && c <= 'H' {
    c.to_int() - 'A'.to_int()
  } else if c >= 'a' && c <= 'h' {
    c.to_int() - 'a'.to_int()
  } else if c >= 'Ａ' && c <= 'Ｈ' {
    c.to_int() - 'Ａ'.to_int()
  } else if c >= 'ａ' && c <= 'ｈ' {
    c.to_int() - 'ａ'.to_int()
  } else {
    -1
  }
}

///|
/// 判断一行是否为选项行，如 "A. 文本"、"B、文本"、"C: 文本"、"(D) 文本"。
/// 是则返回 (字母下标, 选项文本)，否则返回 None。
fn option_line(line : String) -> (Int32, String)? {
  let s = line.trim().to_owned()
  if s.length() < 2 {
    return None
  }
  if s.length() >= 3 && (s[0] == '(' || s[0] == '（') {
    let idx = letter_index(s[1].to_int().unsafe_to_char())
    if idx >= 0 && (s[2] == ')' || s[2] == '）') {
      return Some((idx, s[3:].trim().to_owned()))
    }
    return None
  }
  let idx = letter_index(s[0].to_int().unsafe_to_char())
  if idx < 0 {
    return None
  }
  let sep = s[1]
  if sep != '.' &&
    sep != '、' &&
    sep != ':' &&
    sep != '：' &&
    sep != ')' &&
    sep != '）' &&
    sep != '．' {
    return None
  }
  Some((idx, s[2:].trim().to_owned()))
}

///|
/// 判断一行是否为答案行，如 "答案：A"、"答案: AB"、"【答案】C"、
/// "正确答案：B"、"参考答案：B"。
/// 是则返回答案字母串（大写、去空格），否则返回 None。
fn answer_line(line : String) -> String? {
  let s = line.trim().to_owned()
  let mut rest = ""
  if s.has_prefix("正确答案：") ||
    s.has_prefix("正确答案:") ||
    s.has_prefix("参考答案：") ||
    s.has_prefix("参考答案:") {
    rest = s[5:].to_owned()
  } else if s.has_prefix("【正确答案】") ||
    s.has_prefix("【参考答案】") {
    rest = s[6:].to_owned()
  } else if s.has_prefix("答案：") ||
    s.has_prefix("答案:") ||
    s.has_prefix("答案是") ||
    s.has_prefix("答案 ") {
    rest = s[2:].to_owned()
  } else if s.has_prefix("【答案】") {
    rest = s[4:].to_owned()
  } else {
    return None
  }
  Some(normalize_answer(rest))
}

///|
/// 归一化答案串：只保留 A-H 字母并转大写（小写/全角/空格/标点均容错）。
/// 手工构造 Question 时 answer 写 "a" 或 "A B" 也能正确质检与统计。
fn normalize_answer(answer : String) -> String {
  let mut letters = ""
  for c in answer {
    let idx = letter_index(c)
    if idx >= 0 {
      letters = letters + ('A'.to_int() + idx).unsafe_to_char().to_string()
    }
  }
  letters
}

///|
/// 判断一行是否为解析行，如 "解析：…"、"【解析】…"、"答案解析：…"。
/// 是则返回解析文本，否则返回 None。
fn explanation_line(line : String) -> String? {
  let s = line.trim().to_owned()
  if s.has_prefix("答案解析：") || s.has_prefix("答案解析:") {
    return Some(s[5:].trim().to_owned())
  }
  if s.has_prefix("【答案解析】") {
    return Some(s[6:].trim().to_owned())
  }
  if s.has_prefix("解析：") || s.has_prefix("解析:") {
    return Some(s[3:].trim().to_owned())
  }
  if s.has_prefix("【解析】") {
    return Some(s[4:].trim().to_owned())
  }
  None
}

///|
/// 解析题库文本为题目数组。容错处理：BOM、CRLF、题干多行续写、
/// 选项乱序到达时按字母归位、无法识别的行并入当前题干。
/// 首道题号前的标题/说明（前言）不生成幻影题；章节标题行
/// （如「二、多选题」）及其后说明在上一题收尾后跳过。
/// 同一选项字母重复出现时保留先到的一行，字母记入 duplicate_labels。
pub fn parse_quiz(content : String) -> Array[Question] {
  let questions : Array[Question] = []
  let mut stem = ""
  let mut options : Array[String] = []
  let mut answer = ""
  let mut explanation = ""
  let mut duplicate_labels = ""
  let mut started = false
  // committed：当前题已由题号/选项/答案/解析确认；
  // 未确认的暂存题干在题号到达时按前言丢弃。
  let mut committed = false
  let mut in_explanation = false
  let mut skipping_section = false
  fn flush(
    questions : Array[Question],
    stem : String,
    options : Array[String],
    answer : String,
    explanation : String,
    duplicate_labels : String,
    started : Bool,
  ) -> Unit {
    if started {
      questions.push({
        index: questions.length() + 1,
        stem,
        options,
        answer,
        explanation,
        duplicate_labels,
      })
    }
  }
  for line in split_lines(content) {
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    match question_stem(line) {
      Some(s) => {
        if committed {
          flush(
            questions, stem, options, answer, explanation, duplicate_labels, started,
          )
        }
        stem = s
        options = []
        answer = ""
        explanation = ""
        duplicate_labels = ""
        started = true
        committed = true
        in_explanation = false
        skipping_section = false
        continue
      }
      None => ()
    }
    match option_line(line) {
      Some((idx, text)) => {
        if !started {
          started = true
        }
        committed = true
        skipping_section = false
        while options.length() <= idx {
          options.push("")
        }
        if options[idx].trim().is_empty() {
          options[idx] = text
        } else {
          duplicate_labels = duplicate_labels +
            ('A'.to_int() + idx).unsafe_to_char().to_string()
        }
        continue
      }
      None => ()
    }
    match answer_line(line) {
      Some(a) => {
        answer = a
        committed = true
        skipping_section = false
        continue
      }
      None => ()
    }
    match explanation_line(line) {
      Some(e) => {
        explanation = e
        in_explanation = true
        committed = true
        skipping_section = false
        continue
      }
      None => ()
    }
    if skipping_section {
      continue
    }
    if is_section_heading(line) &&
      (!started || !answer.is_empty() || !explanation.is_empty()) {
      skipping_section = true
      continue
    }
    // 无法识别的行：选项出现前并入题干；解析开始后并入解析；
    // 选项之后、答案之前视为最后一个选项的续写
    if options.is_empty() {
      if stem.is_empty() {
        stem = trimmed
        started = true
      } else {
        stem = stem + trimmed
      }
    } else if in_explanation {
      explanation = explanation + trimmed
    } else if answer.is_empty() {
      let last = options.length() - 1
      options[last] = options[last] + trimmed
    } else {
      explanation = explanation + trimmed
      in_explanation = true
    }
  }
  if committed {
    flush(
      questions, stem, options, answer, explanation, duplicate_labels, started,
    )
  } else if started && !options.is_empty() {
    flush(
      questions, stem, options, answer, explanation, duplicate_labels, started,
    )
  }
  questions
}

///|
/// 归一化题干用于查重：去空白与常见标点。
fn normalize_stem(stem : String) -> String {
  let mut out = ""
  for c in stem {
    if c == ' ' ||
      c == '\t' ||
      c == '\u{3000}' ||
      c == '。' ||
      c == '，' ||
      c == ',' ||
      c == '、' ||
      c == '；' ||
      c == ';' ||
      c == '：' ||
      c == ':' ||
      c == '？' ||
      c == '?' ||
      c == '！' ||
      c == '!' ||
      c == '（' ||
      c == '）' ||
      c == '(' ||
      c == ')' ||
      c == '《' ||
      c == '》' ||
      c == '"' ||
      c == '\'' ||
      c == '“' ||
      c == '”' ||
      c == '【' ||
      c == '】' ||
      c == '〈' ||
      c == '〉' ||
      c == '-' ||
      c == '—' ||
      c == '·' ||
      c == '/' ||
      c == '\\' ||
      c == '|' ||
      c == '#' ||
      c == '*' ||
      c == '_' {
      continue
    }
    if c >= 'A' && c <= 'Z' {
      out = out + (c.to_int() + 32).unsafe_to_char().to_string()
    } else if c >= 'Ａ' && c <= 'Ｚ' {
      out = out +
        (c.to_int() - 'Ａ'.to_int() + 'a'.to_int())
        .unsafe_to_char()
        .to_string()
    } else if c >= 'ａ' && c <= 'ｚ' {
      out = out +
        (c.to_int() - 'ａ'.to_int() + 'a'.to_int())
        .unsafe_to_char()
        .to_string()
    } else if c >= '０' && c <= '９' {
      out = out +
        (c.to_int() - '０'.to_int() + '0'.to_int())
        .unsafe_to_char()
        .to_string()
    } else {
      out = out + c.to_string()
    }
  }
  out
}

///|
/// 对题目数组做质检，返回报告。
pub fn check_questions(
  questions : Array[Question],
  options : Options,
) -> Report {
  let issues : Array[Issue] = []
  let seen : Array[String] = []
  // min_options 钳制到 0..8，避免负数/超 A-H 上限的配置误报
  let min_options = if options.min_options < 0 {
    0
  } else if options.min_options > 8 {
    8
  } else {
    options.min_options
  }
  if questions.is_empty() {
    issues.push({
      question_index: 0,
      kind: EmptyQuizBank,
      message: "题库为空，没有解析到任何题目",
    })
  }
  for q in questions {
    if q.stem.trim().is_empty() {
      issues.push({
        question_index: q.index,
        kind: EmptyStem,
        message: "第 \{q.index} 题题干为空",
      })
    }
    if q.options.length() < min_options {
      issues.push({
        question_index: q.index,
        kind: TooFewOptions,
        message: "第 \{q.index} 题只有 \{q.options.length()} 个选项，少于要求的 \{min_options} 个",
      })
    }
    // 选项重复（忽略空选项）
    let mut dup_option = false
    for i in 0..<q.options.length() {
      for j in (i + 1)..<q.options.length() {
        if !normalize_stem(q.options[i]).is_empty() &&
          normalize_stem(q.options[i]) == normalize_stem(q.options[j]) {
          dup_option = true
        }
      }
    }
    if dup_option {
      issues.push({
        question_index: q.index,
        kind: DuplicateOption,
        message: "第 \{q.index} 题存在文本相同的选项",
      })
    }
    let answer = normalize_answer(q.answer)
    if answer.is_empty() {
      issues.push({
        question_index: q.index,
        kind: MissingAnswer,
        message: "第 \{q.index} 题没有答案",
      })
    } else {
      let checked : Array[Char] = []
      for c in answer {
        if checked.contains(c) {
          continue
        }
        checked.push(c)
        let idx = c.to_int() - 'A'.to_int()
        if idx < 0 ||
          idx >= q.options.length() ||
          q.options[idx].trim().is_empty() {
          issues.push({
            question_index: q.index,
            kind: AnswerNotInOptions,
            message: "第 \{q.index} 题答案 \{c} 不在已有选项中",
          })
        }
      }
    }
    // 空选项（如跳过 B 直接写 C，B 为空）
    let mut has_empty_option = false
    for opt in q.options {
      if opt.trim().is_empty() {
        has_empty_option = true
      }
    }
    if has_empty_option {
      issues.push({
        question_index: q.index,
        kind: EmptyOption,
        message: "第 \{q.index} 题存在空选项（可能漏写或编号跳号）",
      })
    }
    // 答案字母重复（如 AA）
    let mut dup_answer = false
    for i in 0..<answer.length() {
      for j in (i + 1)..<answer.length() {
        if answer[i] == answer[j] {
          dup_answer = true
        }
      }
    }
    if dup_answer {
      issues.push({
        question_index: q.index,
        kind: DuplicateAnswer,
        message: "第 \{q.index} 题答案 \{answer} 中有重复字母",
      })
    }
    if !q.duplicate_labels.is_empty() {
      issues.push({
        question_index: q.index,
        kind: DuplicateOptionLabel,
        message: "第 \{q.index} 题选项字母 \{q.duplicate_labels} 重复出现",
      })
    }
    if options.require_explanation && q.explanation.trim().is_empty() {
      issues.push({
        question_index: q.index,
        kind: MissingExplanation,
        message: "第 \{q.index} 题没有解析",
      })
    }
    let key = normalize_stem(q.stem)
    if !key.is_empty() && seen.contains(key) {
      issues.push({
        question_index: q.index,
        kind: DuplicateQuestion,
        message: "第 \{q.index} 题与前面某题题干重复",
      })
    } else if !key.is_empty() {
      seen.push(key)
    }
  }
  { question_count: questions.length(), issues, }
}

///|
/// 一步到位：解析文本并质检。
pub fn check_quiz(content : String, options : Options) -> Report {
  check_questions(parse_quiz(content), options)
}

///|
/// 报告中的 error 条数（解析缺失为 warning，其余为 error）。
pub fn Report::error_count(self : Report) -> Int32 {
  let mut n = 0
  for issue in self.issues {
    if issue.kind.severity() == "error" {
      n = n + 1
    }
  }
  n
}

///|
/// 报告中的 warning 条数。
pub fn Report::warning_count(self : Report) -> Int32 {
  self.issues.length() - self.error_count()
}

///|
/// 是否存在 error 级问题，CI 中可据此拦截题库导入。
pub fn Report::has_errors(self : Report) -> Bool {
  self.error_count() > 0
}

///|
/// 把报告渲染成中文文本，每条问题附修复建议。
pub fn render_report(report : Report) -> String {
  let mut out = "题库质检报告：共 \{report.question_count} 题，发现 \{report.issues.length()} 个问题\n"
  if report.issues.is_empty() {
    out = out + "全部通过，没有发现问题。\n"
    return out
  }
  for issue in report.issues {
    out = out +
      "- [\{issue.kind.label()}] \{issue.message}；建议：\{issue.kind.suggestion()}\n"
  }
  out
}

///|
/// 问题严重程度：error 必须修复，warning 建议修复。
pub fn IssueKind::severity(self : IssueKind) -> String {
  match self {
    MissingExplanation => "warning"
    _ => "error"
  }
}

///|
/// 题库统计：题量、单选/多选、答案分布、解析覆盖率与问题计数。
/// answer_counts 下标 0..7 对应答案字母 A..H（多选每字母各计一次）。
#derive(Debug, Eq)
pub(all) struct Stats {
  question_count : Int32
  single_choice : Int32
  multiple_choice : Int32
  missing_answer : Int32
  with_explanation : Int32
  answer_counts : Array[Int32]
  error_count : Int32
  warning_count : Int32
  clean_questions : Int32
}

///|
/// 统计题目与报告。clean_questions 为零问题题目数，
/// 可据此算通过率 clean_questions / question_count。
pub fn compute_stats(questions : Array[Question], report : Report) -> Stats {
  let mut single = 0
  let mut multiple = 0
  let mut missing = 0
  let mut with_exp = 0
  let counts : Array[Int32] = [0, 0, 0, 0, 0, 0, 0, 0]
  for q in questions {
    let unique : Array[Char] = []
    for c in normalize_answer(q.answer) {
      if !unique.contains(c) {
        unique.push(c)
      }
    }
    if unique.is_empty() {
      missing = missing + 1
    } else if unique.length() == 1 {
      single = single + 1
    } else {
      multiple = multiple + 1
    }
    for c in unique {
      let idx = c.to_int() - 'A'.to_int()
      if idx >= 0 && idx < 8 {
        counts[idx] = counts[idx] + 1
      }
    }
    if !q.explanation.trim().is_empty() {
      with_exp = with_exp + 1
    }
  }
  let mut errors = 0
  let mut warnings = 0
  for issue in report.issues {
    if issue.kind.severity() == "warning" {
      warnings = warnings + 1
    } else {
      errors = errors + 1
    }
  }
  // 按题目位置计零问题数：手工构造的 index 重复/越界也不高估通过率
  let mut clean = 0
  for q in questions {
    let mut dirty = false
    for issue in report.issues {
      if issue.question_index == q.index {
        dirty = true
      }
    }
    if !dirty {
      clean = clean + 1
    }
  }
  {
    question_count: questions.length(),
    single_choice: single,
    multiple_choice: multiple,
    missing_answer: missing,
    with_explanation: with_exp,
    answer_counts: counts,
    error_count: errors,
    warning_count: warnings,
    clean_questions: clean,
  }
}

///|
/// JSON 字符串转义（引号、反斜杠与控制字符）。
fn json_escape(s : String) -> String {
  let mut out = ""
  for c in s {
    if c == '"' {
      out = out + "\\\""
    } else if c == '\\' {
      out = out + "\\\\"
    } else if c == '\n' {
      out = out + "\\n"
    } else if c == '\r' {
      out = out + "\\r"
    } else if c == '\t' {
      out = out + "\\t"
    } else if c.to_int() < 32 {
      let hex = "0123456789abcdef"
      let v = c.to_int()
      out = out +
        "\\u00" +
        hex[v / 16].to_int().unsafe_to_char().to_string() +
        hex[v % 16].to_int().unsafe_to_char().to_string()
    } else {
      out = out + c.to_string()
    }
  }
  out
}

///|
/// 把质检报告导出为 JSON，方便 CI / 脚本消费：
/// {"question_count":N,"issue_count":M,"issues":[{...}]}
pub fn report_to_json(report : Report) -> String {
  let mut out = "{\"question_count\":\{report.question_count},\"issue_count\":\{report.issues.length()},\"issues\":["
  let mut first = true
  for issue in report.issues {
    if !first {
      out = out + ","
    }
    first = false
    out = out +
      "{\"question_index\":\{issue.question_index},\"kind\":\"\{issue.kind.name()}\",\"label\":\"\{json_escape(issue.kind.label())}\",\"severity\":\"\{issue.kind.severity()}\",\"message\":\"\{json_escape(issue.message)}\",\"suggestion\":\"\{json_escape(issue.kind.suggestion())}\"}"
  }
  out + "]}"
}

///|
/// 把解析后的题目导出为 JSON 数组，方便导入其他题库系统。
pub fn questions_to_json(questions : Array[Question]) -> String {
  let mut out = "["
  let mut first_q = true
  for q in questions {
    if !first_q {
      out = out + ","
    }
    first_q = false
    out = out +
      "{\"index\":\{q.index},\"stem\":\"\{json_escape(q.stem)}\",\"options\":["
    let mut first_o = true
    for opt in q.options {
      if !first_o {
        out = out + ","
      }
      first_o = false
      out = out + "\"\{json_escape(opt)}\""
    }
    out = out +
      "],\"answer\":\"\{json_escape(q.answer)}\",\"explanation\":\"\{json_escape(q.explanation)}\",\"duplicate_labels\":\"\{json_escape(q.duplicate_labels)}\"}"
  }
  out + "]"
}

///|
/// 把统计导出为 JSON。
pub fn stats_to_json(stats : Stats) -> String {
  let mut counts = ""
  let mut first = true
  for n in stats.answer_counts {
    if !first {
      counts = counts + ","
    }
    first = false
    counts = counts + "\{n}"
  }
  "{\"question_count\":\{stats.question_count},\"single_choice\":\{stats.single_choice},\"multiple_choice\":\{stats.multiple_choice},\"missing_answer\":\{stats.missing_answer},\"with_explanation\":\{stats.with_explanation},\"answer_counts\":[\{counts}],\"error_count\":\{stats.error_count},\"warning_count\":\{stats.warning_count},\"clean_questions\":\{stats.clean_questions}}"
}

///|
/// 把报告渲染为 Markdown 表格，适合贴进 PR / Issue / 验收文档。
pub fn render_markdown(report : Report, stats : Stats) -> String {
  let mut out = "# 题库质检报告\n\n"
  out = out +
    "- 题目总数：\{stats.question_count}（单选 \{stats.single_choice}，多选 \{stats.multiple_choice}，缺答案 \{stats.missing_answer}）\n"
  out = out +
    "- 零问题题目：\{stats.clean_questions}，错误 \{stats.error_count} 条，警告 \{stats.warning_count} 条\n"
  out = out + "- 有解析题目：\{stats.with_explanation}\n\n"
  if report.issues.is_empty() {
    return out + "全部通过，没有发现问题。\n"
  }
  out = out +
    "| 题号 | 类型 | 严重程度 | 问题 | 修复建议 |\n|---|---|---|---|---|\n"
  for issue in report.issues {
    out = out +
      "| \{issue.question_index} | \{issue.kind.label()} | \{issue.kind.severity()} | \{md_escape(issue.message)} | \{md_escape(issue.kind.suggestion())} |\n"
  }
  out
}

///|
/// 转义 Markdown 表格中的竖线与换行，避免破坏表格结构。
fn md_escape(s : String) -> String {
  let mut out = ""
  for c in s {
    if c == '|' {
      out = out + "\\|"
    } else if c == '\n' || c == '\r' {
      out = out + " "
    } else {
      out = out + c.to_string()
    }
  }
  out
}
