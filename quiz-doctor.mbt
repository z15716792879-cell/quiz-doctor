///|
/// quiz-doctor: 题库质检工具库。
///
/// 解析常见纯文本题库格式（题干 / A-D 选项 / 答案 / 解析），
/// 检测缺答案、选项不足、重复题、答案不在选项、空题干、
/// 解析缺失、选项重复等问题，输出中文报告与修复建议。
/// 全部逻辑为纯函数、零第三方依赖，方便在 CLI、Web 与测试中复用。

///|
/// 一道题。options 为选项文本数组（下标 0 对应 A），
/// answer 为答案字母串（如 "A" 或多选 "AB"），空串表示缺答案。
#derive(Debug, Eq)
pub(all) struct Question {
  index : Int32
  stem : String
  options : Array[String]
  answer : String
  explanation : String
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
  }
}

///|
/// 针对每类问题的修复建议。
pub fn IssueKind::suggestion(self : IssueKind) -> String {
  match self {
    EmptyStem => "补全题干，或删除这道空题"
    TooFewOptions =>
      "补齐到至少 4 个选项（判断题可在选项中写对/错）"
    MissingAnswer => "补上「答案：X」一行"
    AnswerNotInOptions =>
      "核对答案字母与选项个数，改答案或补选项"
    DuplicateQuestion => "删除重复题，或改题干区分考点"
    DuplicateOption => "修改重复的选项文本，确保每个选项不同"
    MissingExplanation =>
      "补上「解析：…」，说明为什么选这个答案"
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
/// 判断一行是否为题号行，如 "1. 题干"、"2、题干"、"3) 题干"。
/// 是则返回题干部分（可能为空串），否则返回 None。
fn question_stem(line : String) -> String? {
  let s = line.trim().to_owned()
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
  if sep != '.' && sep != '、' && sep != ')' && sep != '）' {
    return None
  }
  Some(s[i + 1:].trim().to_owned())
}

///|
/// 判断一行是否为选项行，如 "A. 文本"、"B、文本"、"C: 文本"。
/// 是则返回 (字母下标, 选项文本)，否则返回 None。
fn option_line(line : String) -> (Int32, String)? {
  let s = line.trim().to_owned()
  if s.length() < 2 {
    return None
  }
  let letter = s[0]
  if letter < 'A' || letter > 'H' {
    return None
  }
  let sep = s[1]
  if sep != '.' && sep != '、' && sep != ':' && sep != '：' && sep != ')' {
    return None
  }
  Some((letter.to_int() - 'A'.to_int(), s[2:].trim().to_owned()))
}

///|
/// 判断一行是否为答案行，如 "答案：A"、"答案: AB"、"【答案】C"。
/// 是则返回答案字母串（大写、去空格），否则返回 None。
fn answer_line(line : String) -> String? {
  let s = line.trim().to_owned()
  let mut rest = ""
  if s.has_prefix("答案") {
    rest = s[2:].to_owned()
  } else if s.has_prefix("【答案】") {
    rest = s[4:].to_owned()
  } else {
    return None
  }
  let mut letters = ""
  for c in rest {
    if c >= 'A' && c <= 'H' {
      letters = letters + c.to_string()
    } else if c >= 'a' && c <= 'h' {
      letters = letters + (c.to_int() - 32).unsafe_to_char().to_string()
    }
  }
  Some(letters)
}

///|
/// 判断一行是否为解析行，如 "解析：…"、"【解析】…"。
/// 是则返回解析文本，否则返回 None。
fn explanation_line(line : String) -> String? {
  let s = line.trim().to_owned()
  if s.has_prefix("解析") {
    let rest = s[2:].trim().to_owned()
    if rest.has_prefix(":") || rest.has_prefix("：") {
      return Some(rest[1:].trim().to_owned())
    }
    return Some(rest)
  }
  if s.has_prefix("【解析】") {
    return Some(s[4:].trim().to_owned())
  }
  None
}

///|
/// 解析题库文本为题目数组。容错处理：BOM、CRLF、题干多行续写、
/// 选项乱序到达时按字母归位、无法识别的行并入当前题干。
pub fn parse_quiz(content : String) -> Array[Question] {
  let questions : Array[Question] = []
  let mut stem = ""
  let mut options : Array[String] = []
  let mut answer = ""
  let mut explanation = ""
  let mut started = false
  fn flush(
    questions : Array[Question],
    stem : String,
    options : Array[String],
    answer : String,
    explanation : String,
    started : Bool,
  ) -> Unit {
    if started {
      questions.push({
        index: questions.length() + 1,
        stem,
        options,
        answer,
        explanation,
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
        flush(questions, stem, options, answer, explanation, started)
        stem = s
        options = []
        answer = ""
        explanation = ""
        started = true
        continue
      }
      None => ()
    }
    match option_line(line) {
      Some((idx, text)) => {
        if !started {
          started = true
        }
        while options.length() <= idx {
          options.push("")
        }
        options[idx] = text
        continue
      }
      None => ()
    }
    match answer_line(line) {
      Some(a) => {
        answer = a
        continue
      }
      None => ()
    }
    match explanation_line(line) {
      Some(e) => {
        explanation = e
        continue
      }
      None => ()
    }
    // 无法识别的行：选项出现前并入题干，之后并入解析
    if options.is_empty() {
      if stem.is_empty() {
        stem = trimmed
        started = true
      } else {
        stem = stem + trimmed
      }
    } else if !explanation.is_empty() {
      explanation = explanation + trimmed
    }
  }
  flush(questions, stem, options, answer, explanation, started)
  questions
}

///|
/// 归一化题干用于查重：去空白与常见标点。
fn normalize_stem(stem : String) -> String {
  let mut out = ""
  for c in stem {
    if c == ' ' ||
      c == '\t' ||
      c == '。' ||
      c == '，' ||
      c == '？' ||
      c == '?' ||
      c == '（' ||
      c == '）' ||
      c == '(' ||
      c == ')' {
      continue
    }
    out = out + c.to_string()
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
  for q in questions {
    if q.stem.trim().is_empty() {
      issues.push({
        question_index: q.index,
        kind: EmptyStem,
        message: "第 \{q.index} 题题干为空",
      })
    }
    if q.options.length() < options.min_options {
      issues.push({
        question_index: q.index,
        kind: TooFewOptions,
        message: "第 \{q.index} 题只有 \{q.options.length()} 个选项，少于要求的 \{options.min_options} 个",
      })
    }
    // 选项重复（忽略空选项）
    let mut dup_option = false
    for i in 0..<q.options.length() {
      for j in (i + 1)..<q.options.length() {
        if !q.options[i].is_empty() && q.options[i] == q.options[j] {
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
    if q.answer.is_empty() {
      issues.push({
        question_index: q.index,
        kind: MissingAnswer,
        message: "第 \{q.index} 题没有答案",
      })
    } else {
      for c in q.answer {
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
