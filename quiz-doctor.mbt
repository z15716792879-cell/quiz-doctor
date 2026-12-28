///|
/// quiz-doctor: 题库质检工具库。
///
/// 解析常见纯文本题库格式（题干 / A-Z 选项 / 答案 / 解析），
/// 检测空题库、缺答案、选项不足、重复题、答案不在选项、空题干、
/// 解析缺失、选项重复、空选项、答案字母重复、选项字母重复、答案冲突等问题，
/// 输出中文报告、统计、JSON 与 Markdown 导出。
/// 全部逻辑为纯函数、零第三方依赖，方便在 CLI、Web 与测试中复用。

///|
/// 一道题。options 为选项文本数组（下标 0 对应 A），
/// answer 为答案字母串（如 "A" 或多选 "AB"），空串表示缺答案。
/// duplicate_labels 记录解析时重复出现的选项字母（如两个 A 记为 "A"），
/// 重复行不覆盖先到的选项，质检时会报 duplicate-option-label。
/// answer 也可以是判断/填空的文本答案（如 "对"、"北京"）。
/// conflicting_answers 记录与先到答案冲突的后续答案（逗号分隔），
/// 先到答案保留，质检时会报 conflicting-answer。
#derive(Debug, Eq)
pub(all) struct Question {
  index : Int32
  stem : String
  options : Array[String]
  answer : String
  explanation : String
  duplicate_labels : String
  conflicting_answers : String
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
  ConflictingAnswer
  BlankAnswerMismatch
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
    ConflictingAnswer => "conflicting-answer"
    BlankAnswerMismatch => "blank-answer-mismatch"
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
    ConflictingAnswer => "答案冲突"
    BlankAnswerMismatch => "填空答案个数不符"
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
    ConflictingAnswer =>
      "同一题出现多个不同答案，核对后只保留一个正确答案"
    BlankAnswerMismatch =>
      "核对题干空数与答案个数，多个空的答案用「；」分隔逐空填写"
  }
}

///|
/// 一条质检问题。question_index 为题目自带序号（手工构造时可重复），
/// question_position 为题目在数组中的位置（从 1 开始，0 表示不针对
/// 具体题目，如空题库），统计零问题题目数时按位置计不混淆重复序号。
#derive(Debug, Eq)
pub(all) struct Issue {
  question_index : Int32
  question_position : Int32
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
/// 去掉首尾空白（含全角空格 U+3000，String::trim 不处理它）。

///|
/// Unicode 空白/不可见字符（NBSP、全角空格、零宽空格、BOM 等），
/// String::trim 与普通空格判断都不处理它们。
fn is_space_unit(c : UInt16) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\r' ||
  c == '\n' ||
  c == 0x0B ||
  c == 0x0C ||
  c == 0x00A0 ||
  c == 0x1680 ||
  (c >= 0x2000 && c <= 0x200B) ||
  c == 0x202F ||
  c == 0x205F ||
  c == 0x3000 ||
  c == 0xFEFF
}

///|
fn trim_ws(s : String) -> String {
  let mut start = 0
  let mut end = s.length()
  while start < end && is_space_unit(s[start]) {
    start = start + 1
  }
  while end > start && is_space_unit(s[end - 1]) {
    end = end - 1
  }
  s[start:end].to_owned()
}

///|
/// 控制字符（NUL/ESC/DEL/C1 等，制表符除外）：题库文本中出现多为
/// 复制污染或终端转义注入，清理时去掉，报告渲染时也不原样输出。

///|
/// 拼接多行题干/解析：英文词间补空格（"What is" + "the capital"
/// 不得粘成一词），中文续写不加空格（保持既有行为）。
fn join_parts(parts : Array[String]) -> String {
  let out : Array[String] = []
  for part in parts {
    let t = trim_ws(part)
    if t.is_empty() {
      continue
    }
    if !out.is_empty() {
      let prev = out[out.length() - 1]
      let pc = prev[prev.length() - 1]
      let nc = t[0]
      let prev_ascii = pc < 128 && pc != ' ' && pc != '(' && pc != '['
      let next_ascii = nc < 128 &&
        nc != ' ' &&
        nc != ')' &&
        nc != ']' &&
        nc != '.' &&
        nc != ',' &&
        nc != '?' &&
        nc != '!' &&
        nc != ';' &&
        nc != ':'
      if prev_ascii && next_ascii {
        out.push(" ")
      }
    }
    out.push(t)
  }
  out.join("")
}

///|
fn is_control_unit(c : UInt16) -> Bool {
  (c < 32 && c != '\t' && c != '\n' && c != '\r') || (c >= 0x7F && c <= 0x9F)
}

///|
fn strip_controls(s : String) -> String {
  let mut has = false
  for c in s {
    if c.to_int() < 65536 && is_control_unit(c.to_int().to_uint16()) {
      has = true
      break
    }
  }
  if !has {
    return s
  }
  let parts : Array[String] = []
  for c in s {
    if !(c.to_int() < 65536 && is_control_unit(c.to_int().to_uint16())) {
      parts.push(c.to_string())
    }
  }
  parts.join("")
}

///|
/// 报告消息中的超长字段截断，避免畸形答案把报告撑爆。
fn truncate_field(s : String) -> String {
  let t = strip_controls(s)
  if t.length() <= 32 {
    t
  } else {
    t[0:32].to_owned() + "…"
  }
}

///|
/// 追加冲突答案：去重且最多保留 8 条，避免重复汇总把字段撑爆。
fn add_conflict(existing : String, value : String) -> String {
  let v = trim_ws(value)
  if v.is_empty() {
    return existing
  }
  let parts : Array[String] = []
  if !existing.is_empty() {
    for part in existing.split(",") {
      let t = trim_ws(part.to_owned())
      if !t.is_empty() {
        parts.push(t)
      }
    }
  }
  if parts.contains(v) || parts.length() >= 8 {
    return existing
  }
  parts.push(v)
  parts.join(",")
}

///|
/// 简单字符串替换（实体/标签清理用）。
fn replace_all(s : String, old : String, new : String) -> String {
  if old.is_empty() || s.length() < old.length() {
    return s
  }
  // 快速路径：首字符都不出现时原样返回，避免逐行逐字拼接
  let mut has_first = false
  for c in s {
    if c.to_int() == old[0].to_int() {
      has_first = true
      break
    }
  }
  if !has_first {
    return s
  }
  let parts : Array[String] = []
  let mut seg_start = 0
  let mut i = 0
  while i + old.length() <= s.length() {
    if s[i:i + old.length()] == old {
      parts.push(s[seg_start:i].to_owned())
      parts.push(new)
      i = i + old.length()
      seg_start = i
    } else {
      i = i + 1
    }
  }
  if seg_start == 0 {
    return s
  }
  parts.push(s[seg_start:].to_owned())
  parts.join("")
}

///|
/// 解码 HTML 实体：&amp; &lt; &gt; &quot; &apos; &nbsp; 与
/// 数字实体 &#65; / &#x41;。单趟扫描，&amp;lt; 只解为 &lt; 不二次解码。
fn decode_entities(s : String) -> String {
  let mut has_amp = false
  for c in s {
    if c == '&' {
      has_amp = true
      break
    }
  }
  if !has_amp {
    return s
  }
  let parts : Array[String] = []
  let mut seg_start = 0
  let mut i = 0
  while i < s.length() {
    if s[i] == '&' {
      let mut j = i + 1
      while j < s.length() && j - i <= 10 && s[j] != ';' {
        j = j + 1
      }
      if j < s.length() && s[j] == ';' && j > i + 1 {
        let name = s[i + 1:j].to_owned()
        let mut decoded = ""
        if name == "amp" {
          decoded = "&"
        } else if name == "lt" {
          decoded = "<"
        } else if name == "gt" {
          decoded = ">"
        } else if name == "quot" {
          decoded = "\""
        } else if name == "apos" || name == "#39" {
          decoded = "'"
        } else if name == "nbsp" {
          decoded = " "
        } else if name.has_prefix("#x") || name.has_prefix("#X") {
          let mut v = 0
          let mut ok = name.length() > 2
          for c in name[2:].to_owned() {
            let d = if c >= '0' && c <= '9' {
              c.to_int() - '0'.to_int()
            } else if c >= 'a' && c <= 'f' {
              c.to_int() - 'a'.to_int() + 10
            } else if c >= 'A' && c <= 'F' {
              c.to_int() - 'A'.to_int() + 10
            } else {
              ok = false
              0
            }
            v = v * 16 + d
          }
          if ok && v > 0 && v <= 0x10FFFF && !(v >= 0xD800 && v <= 0xDFFF) {
            decoded = v.unsafe_to_char().to_string()
          }
        } else if name.has_prefix("#") {
          let mut v = 0
          let mut ok = name.length() > 1
          for c in name[1:].to_owned() {
            if c >= '0' && c <= '9' {
              v = v * 10 + (c.to_int() - '0'.to_int())
            } else {
              ok = false
            }
          }
          if ok && v > 0 && v <= 0x10FFFF && !(v >= 0xD800 && v <= 0xDFFF) {
            decoded = v.unsafe_to_char().to_string()
          }
        }
        if !decoded.is_empty() {
          parts.push(s[seg_start:i].to_owned())
          parts.push(decoded)
          i = j + 1
          seg_start = i
          continue
        }
      }
    }
    i = i + 1
  }
  if seg_start == 0 {
    return s
  }
  parts.push(s[seg_start:].to_owned())
  parts.join("")
}

///|
/// 清理 Markdown 内联标记：链接/图片保留文字、代码反引号、删除线、
/// 加粗与斜体星号。填空下划线 ____ 不动。
fn strip_markdown_inline(s : String) -> String {
  let mut has_mark = false
  for c in s {
    if c == '*' || c == '`' || c == '~' || c == '[' {
      has_mark = true
      break
    }
  }
  if !has_mark {
    return s
  }
  // 预计算每个位置之后最近的 ] 与 )，避免 [[[[… 畸形行平方级扫描
  let n = s.length()
  let next_close : Array[Int32] = []
  let next_paren : Array[Int32] = []
  for _ in 0..<=n {
    next_close.push(-1)
    next_paren.push(-1)
  }
  let mut nc = -1
  let mut np = -1
  let mut k = n - 1
  while k >= 0 {
    next_close[k] = nc
    next_paren[k] = np
    if s[k] == ']' {
      nc = k
    }
    if s[k] == ')' {
      np = k
    }
    k = k - 1
  }
  let parts : Array[String] = []
  let mut i = 0
  while i < s.length() {
    // 链接 [文字](url) / 图片 ![文字](url)：url 像链接才拆
    let link_start = if s[i] == '[' {
      i
    } else if s[i] == '!' && i + 1 < s.length() && s[i + 1] == '[' {
      i + 1
    } else {
      -1
    }
    if link_start >= 0 {
      let close = next_close[link_start]
      if close > link_start && close + 1 < s.length() && s[close + 1] == '(' {
        let paren = next_paren[close + 1]
        if paren < s.length() {
          let url = s[close + 2:paren].to_owned()
          if url.has_prefix("http://") ||
            url.has_prefix("https://") ||
            url.has_prefix("www.") ||
            url.has_prefix("#") ||
            url.has_prefix("/") {
            parts.push(s[link_start + 1:close].to_owned())
            i = paren + 1
            continue
          }
        }
      }
    }
    if s[i] == '`' {
      i = i + 1
      continue
    }
    if s[i] == '~' && i + 1 < s.length() && s[i + 1] == '~' {
      i = i + 2
      continue
    }
    if s[i] == '*' {
      if i + 1 < s.length() && s[i + 1] == '*' {
        i = i + 2
        continue
      }
      // 单星号斜体开关；数字间乘号（2*3）与空格旁孤星保留
      let prev_digit = i > 0 && s[i - 1] >= '0' && s[i - 1] <= '9'
      let next_digit = i + 1 < s.length() && s[i + 1] >= '0' && s[i + 1] <= '9'
      let prev_space = i == 0 || is_space_unit(s[i - 1])
      let next_space = i + 1 >= s.length() || is_space_unit(s[i + 1])
      if (prev_digit && next_digit) || (prev_space && next_space) {
        parts.push("*")
      } else {
        // 斜体开关星号去掉
      }
      i = i + 1
      continue
    }
    parts.push(s[i].to_int().unsafe_to_char().to_string())
    i = i + 1
  }
  parts.join("")
}

///|
/// 清理一行中的 Markdown 标记与 HTML 实体：
/// 标题 #、引用 >、列表 -/*/+、加粗 **、&nbsp;、<br>。
fn clean_line(line : String) -> String {
  let mut s = replace_all(line, "<br />", " ")
  s = replace_all(s, "<br/>", " ")
  s = replace_all(s, "<br>", " ")
  s = strip_controls(s)
  s = decode_entities(s)
  s = strip_markdown_inline(s)
  // 索引式剥引用/列表/标题前缀：> > > … 畸形行不再逐次复制整行
  let mut offset = 0
  let mut changed = true
  while changed {
    changed = false
    while offset < s.length() && is_space_unit(s[offset]) {
      offset = offset + 1
    }
    if offset + 1 < s.length() &&
      s[offset] == '>' &&
      (s[offset + 1] == ' ' || s[offset + 1] == '\u{3000}') {
      offset = offset + 1
      changed = true
    } else if offset + 2 < s.length() &&
      (s[offset] == '-' || s[offset] == '*' || s[offset] == '+') &&
      s[offset + 1] == ' ' {
      offset = offset + 2
      changed = true
    } else if offset < s.length() && s[offset] == '#' {
      let mut j = offset
      while j < s.length() && s[j] == '#' {
        j = j + 1
      }
      if j < s.length() && (s[j] == ' ' || s[j] == '\u{3000}') {
        offset = j
        changed = true
      }
    }
  }
  trim_ws(s[offset:].to_owned())
}

///|
/// 去掉 BOM 并统一换行，返回逐行数组（已清理 Markdown/HTML 标记）。
fn split_lines(content : String) -> Array[String] {
  let mut text = content
  if text.has_prefix("\u{FEFF}") {
    text = text[1:].to_owned()
  }
  let lines : Array[String] = []
  // 统一 CRLF 与旧 Mac 的单独 \r 换行，避免整份题库并成一行
  // 代码围栏 ``` 内的行原样保留（不清理 Markdown/实体，
  // 编号/选项样式的代码行也不得被当作题目结构解析）
  let mut in_fence = false
  for line in text.split("\n") {
    for part in line.to_owned().split("\r") {
      let raw = part.to_owned()
      if trim_ws(raw).has_prefix("```") {
        in_fence = !in_fence
        lines.push("```")
      } else if in_fence {
        lines.push(strip_controls(raw))
      } else {
        lines.push(clean_line(raw))
      }
    }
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
/// 章节标题的题型关键词，如「一、单项选择题（每题2分）」。
fn is_heading_text(rest : String) -> Bool {
  if rest.length() > 40 {
    return false
  }
  let keywords = [
    "单项选择", "多项选择", "不定项", "选择题", "判断题", "填空题",
    "简答题", "论述题", "计算题", "名词解释", "主观题", "客观题",
    "阅读理解", "完形填空", "单选题", "多选题", "Multiple Choice",
    "True/False", "True or False", "Fill in the Blank", "Short Answer", "Reading Comprehension",
    "Listening Comprehension",
  ]
  for k in keywords {
    if rest.has_prefix(k) {
      return true
    }
  }
  false
}

///|
/// 判断一行是否为题号行，如 "1. 题干"、"2、题干"、"3) 题干"、"4：题干"、
/// "(5) 题干"、"【6】题干"、"Q7. 题干"、"第8题：题干"、"第九题 题干"、
/// "一、题干"（中文编号题目；「一、单选题」这类章节标题不算）。
/// 是则返回 (题号, 题干部分)，题号未知时为 -1；否则返回 None。
/// 小数续行（"3.14 …"）与年份续行（"2024. 年…"）不是题号。
fn question_line(line : String) -> (Int32, String)? {
  let s = trim_ws(line)
  // 圈号题号：① 题干 … ⑩ 题干（U+2460..U+2473 为 1..20）
  if !s.is_empty() && s[0] >= 0x2460 && s[0] <= 0x2473 {
    let mut tail = trim_ws(s[1:].to_owned())
    if tail.has_prefix(".") ||
      tail.has_prefix("、") ||
      tail.has_prefix("：") ||
      tail.has_prefix(":") {
      tail = trim_ws(tail[1:].to_owned())
    }
    return Some((s[0].to_int() - 0x2460 + 1, tail))
  }
  // 全角数字题号：１．题干 / １、题干
  if !s.is_empty() && s[0] >= '０' && s[0] <= '９' {
    let mut j = 0
    let mut num = 0
    while j < s.length() && s[j] >= '０' && s[j] <= '９' {
      num = num * 10 + (s[j].to_int() - '０'.to_int())
      j = j + 1
    }
    if j < s.length() &&
      (
        s[j] == '．' ||
        s[j] == '.' ||
        s[j] == '、' ||
        s[j] == '）' ||
        s[j] == ')' ||
        s[j] == '：' ||
        s[j] == ':'
      ) {
      return Some((num, trim_ws(s[j + 1:].to_owned())))
    }
    return None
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
    if j > 0 && j < rest.length() && rest[j] == '题' {
      let mut tail = trim_ws(rest[j + 1:].to_owned())
      if tail.has_prefix(":") ||
        tail.has_prefix("：") ||
        tail.has_prefix(".") ||
        tail.has_prefix("、") {
        tail = trim_ws(tail[1:].to_owned())
      }
      return Some((-1, tail))
    }
    return None
  }
  // 【6】题干 / [6] 题干
  if s.length() >= 3 && (s[0] == '【' || s[0] == '[') {
    let mut j = 1
    while j < s.length() && s[j] >= '0' && s[j] <= '9' {
      j = j + 1
    }
    if j > 1 && j < s.length() && (s[j] == '】' || s[j] == ']') {
      return Some((parse_int(s[1:j].to_owned()), trim_ws(s[j + 1:].to_owned())))
    }
  }
  // (5) 题干
  if s.length() >= 3 && (s[0] == '(' || s[0] == '（') {
    let mut j = 1
    while j < s.length() && s[j] >= '0' && s[j] <= '9' {
      j = j + 1
    }
    if j > 1 && j < s.length() && (s[j] == ')' || s[j] == '）') {
      return Some((parse_int(s[1:j].to_owned()), trim_ws(s[j + 1:].to_owned())))
    }
  }
  // Question 7: 题干 / Question 7. 题干 / No.7 题干 / #7 题干
  for pre in ["Question ", "question ", "QUESTION ", "No. ", "No.", "#"] {
    if s.has_prefix(pre) {
      let rest = trim_ws(s[pre.length():].to_owned())
      let mut j = 0
      while j < rest.length() && rest[j] >= '0' && rest[j] <= '9' {
        j = j + 1
      }
      if j > 0 &&
        j < rest.length() &&
        (
          rest[j] == '.' ||
          rest[j] == ':' ||
          rest[j] == '：' ||
          rest[j] == ')' ||
          rest[j] == ' '
        ) {
        return Some(
          (parse_int(rest[0:j].to_owned()), trim_ws(rest[j + 1:].to_owned())),
        )
      }
    }
  }
  // Q7. 题干 / Q7：题干
  let body = if (s.has_prefix("Q") || s.has_prefix("q")) &&
    s.length() > 1 &&
    s[1] >= '0' &&
    s[1] <= '9' {
    s[1:].to_owned()
  } else {
    s
  }
  let mut i = 0
  for c in body {
    if c.is_ascii_digit() {
      i = i + 1
    } else {
      break
    }
  }
  if i > 0 && i < body.length() {
    let sep = body[i]
    if sep == '.' || sep == '．' || sep == '、' || sep == ')' || sep == '）' {
      if (sep == '.' || sep == '．') &&
        i + 1 < body.length() &&
        body[i + 1] >= '0' &&
        body[i + 1] <= '9' {
        return None
      }
      let tail = trim_ws(body[i + 1:].to_owned())
      // 年份续行："2024. 年我国…" 不是第 2024 题
      if i == 4 &&
        (
          tail.has_prefix("年") ||
          tail.has_prefix("月") ||
          tail.has_prefix("日")
        ) {
        return None
      }
      return Some((parse_int(body[0:i].to_owned()), tail))
    }
    if sep == ':' || sep == '：' {
      let tail = trim_ws(body[i + 1:].to_owned())
      // 比例续行 "1：2 的…" 不是题号
      if !tail.is_empty() && tail[0] >= '0' && tail[0] <= '9' {
        return None
      }
      return Some((parse_int(body[0:i].to_owned()), tail))
    }
    return None
  }
  // 中文编号题目：一、题干（章节标题除外）
  if s.length() >= 3 && is_chinese_numeral(s[0].to_int().unsafe_to_char()) {
    let mut j = 0
    while j < s.length() && is_chinese_numeral(s[j].to_int().unsafe_to_char()) {
      j = j + 1
    }
    if j < s.length() && s[j] == '、' {
      let rest = trim_ws(s[j + 1:].to_owned())
      if !rest.is_empty() && !is_heading_text(rest) {
        return Some((-1, rest))
      }
    }
  }
  None
}

///|
/// 解析非负整数串（题号用），空串返回 -1。
fn parse_int(s : String) -> Int32 {
  if s.is_empty() {
    return -1
  }
  let mut n = 0
  for c in s {
    if c >= '0' && c <= '9' {
      // 防溢出回绕：超大题号（如 4294967297）不得绕回成小题号
      if n > 100000000 {
        return -1
      }
      n = n * 10 + (c.to_int() - '0'.to_int())
    } else {
      return -1
    }
  }
  n
}

///|
/// 章节标题行，如 "一、单项选择题"、"第二部分 多选题"、单独的 "多选题"。
fn is_section_heading(line : String) -> Bool {
  let s = trim_ws(line)
  if s.is_empty() || s.length() > 40 {
    return false
  }
  if is_heading_text(s) {
    return true
  }
  // 罗马数字章节：Ⅰ、单选题 / Ⅱ. 多选题（U+2160..U+216B）
  if s[0] >= 0x2160 && s[0] <= 0x216B {
    let mut j = 0
    while j < s.length() && s[j] >= 0x2160 && s[j] <= 0x216B {
      j = j + 1
    }
    if j < s.length() &&
      (
        s[j] == '、' ||
        s[j] == '.' ||
        s[j] == '．' ||
        s[j] == '：' ||
        s[j] == ':'
      ) {
      return is_heading_text(trim_ws(s[j + 1:].to_owned()))
    }
    return false
  }
  if is_chinese_numeral(s[0].to_int().unsafe_to_char()) {
    let mut j = 0
    while j < s.length() && is_chinese_numeral(s[j].to_int().unsafe_to_char()) {
      j = j + 1
    }
    if j < s.length() && s[j] == '、' {
      return is_heading_text(trim_ws(s[j + 1:].to_owned()))
    }
    return false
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
  // 英文章节：Part I: … / Section A / Chapter 2 … / Unit 3 …
  for pre in ["Part ", "Section ", "Chapter ", "Unit ", "PART ", "SECTION "] {
    if s.has_prefix(pre) {
      let rest = trim_ws(s[pre.length():].to_owned())
      if !rest.is_empty() &&
        (
          (rest[0] >= '0' && rest[0] <= '9') ||
          (rest[0] >= 'A' && rest[0] <= 'Z') ||
          (rest[0] >= 0x2160 && rest[0] <= 0x216B)
        ) {
        return true
      }
    }
  }
  false
}

///|
/// 选项/答案字母转下标：A-Z、a-z、全角字母均可，其余返回 -1。
fn letter_index(c : Char) -> Int32 {
  if c >= 'A' && c <= 'Z' {
    c.to_int() - 'A'.to_int()
  } else if c >= 'a' && c <= 'z' {
    c.to_int() - 'a'.to_int()
  } else if c >= 'Ａ' && c <= 'Ｚ' {
    c.to_int() - 'Ａ'.to_int()
  } else if c >= 'ａ' && c <= 'ｚ' {
    c.to_int() - 'ａ'.to_int()
  } else {
    -1
  }
}

///|
/// 下标转大写字母。
fn index_letter(idx : Int32) -> String {
  ('A'.to_int() + idx).unsafe_to_char().to_string()
}

///|
/// 选项分隔符（字母后）。
fn is_option_sep(c : UInt16) -> Bool {
  c == '.' ||
  c == '、' ||
  c == ':' ||
  c == '：' ||
  c == ')' ||
  c == '）' ||
  c == '．'
}

///|
/// 判断一行是否为选项行，如 "A. 文本"、"B、文本"、"C: 文本"、
/// "(D) 文本"、"【E】文本"；expected 为下一个期望字母下标时，
/// 也接受空格分隔的 "A 文本"（避免误判英文题干续行）。
/// 是则返回 (字母下标, 选项文本)，否则返回 None。
fn option_line(line : String, expected : Int32) -> (Int32, String)? {
  let s = trim_ws(line)
  if s.length() < 2 {
    return None
  }
  if s.length() >= 3 &&
    (s[0] == '(' || s[0] == '（' || s[0] == '【' || s[0] == '[') {
    let idx = letter_index(s[1].to_int().unsafe_to_char())
    if idx >= 0 &&
      (s[2] == ')' || s[2] == '）' || s[2] == '】' || s[2] == ']') {
      return Some((idx, trim_ws(s[3:].to_owned())))
    }
    return None
  }
  let idx = letter_index(s[0].to_int().unsafe_to_char())
  if idx < 0 {
    return None
  }
  if is_option_sep(s[1]) {
    return Some((idx, trim_ws(s[2:].to_owned())))
  }
  if (s[1] == ' ' || s[1] == '\t' || s[1] == '\u{3000}') && idx == expected {
    let text = trim_ws(s[2:].to_owned())
    if !text.is_empty() {
      return Some((idx, text))
    }
  }
  None
}

///|
/// 罗马数字 token 值（i/ii/iii/iv/v/vi/vii/viii/ix/x，不分大小写，
/// 及 Unicode Ⅰ-Ⅻ/ⅰ-ⅻ）；非罗马 token 返回 0。
fn roman_value(token : String) -> Int32 {
  if token.length() == 1 {
    let v = token[0].to_int()
    if v >= 0x2160 && v <= 0x216B {
      return v - 0x2160 + 1
    }
    if v >= 0x2170 && v <= 0x217B {
      return v - 0x2170 + 1
    }
  }
  let lower_parts : Array[String] = []
  for c in token {
    if c >= 'A' && c <= 'Z' {
      lower_parts.push((c.to_int() + 32).unsafe_to_char().to_string())
    } else {
      lower_parts.push(c.to_string())
    }
  }
  match lower_parts.join("") {
    "i" => 1
    "ii" => 2
    "iii" => 3
    "iv" => 4
    "v" => 5
    "vi" => 6
    "vii" => 7
    "viii" => 8
    "ix" => 9
    "x" => 10
    _ => 0
  }
}

///|
/// 从 s[start:] 读罗马 token，返回 (值, token 结束下标)；无则 (0, start)。
/// ASCII token 要求全小写或全大写（"Iv" 这类混合不算，避免误判英文词）。
fn roman_token_at(s : String, start : Int32) -> (Int32, Int32) {
  if start >= s.length() {
    return (0, start)
  }
  let v0 = s[start].to_int()
  if (v0 >= 0x2160 && v0 <= 0x216B) || (v0 >= 0x2170 && v0 <= 0x217B) {
    return (roman_value(s[start:start + 1].to_owned()), start + 1)
  }
  let mut end = start
  let mut has_lower = false
  let mut has_upper = false
  while end < s.length() &&
        (
          s[end] == 'i' ||
          s[end] == 'I' ||
          s[end] == 'v' ||
          s[end] == 'V' ||
          s[end] == 'x' ||
          s[end] == 'X'
        ) {
    if s[end] >= 'a' && s[end] <= 'z' {
      has_lower = true
    } else {
      has_upper = true
    }
    end = end + 1
  }
  if end == start || (has_lower && has_upper) {
    return (0, start)
  }
  let value = roman_value(s[start:end].to_owned())
  if value == 0 {
    (0, start)
  } else {
    (value, end)
  }
}

///|
/// 罗马选项行："i. 甲"、"II、乙"、"(iii) 丙"、"Ⅳ. 丁"。
/// 返回 (下标, 文本)，下标为罗马值-1（i 对应 A 位）。
/// 是否真作选项由调用方按期望下标与后续序列把关
/// （材料中的 i/ii/iii 枚举、(i)(ii) 子题不得误拆）。
fn roman_option_line(line : String) -> (Int32, String)? {
  let s = trim_ws(line)
  if s.length() < 2 {
    return None
  }
  if s[0] == '(' || s[0] == '（' || s[0] == '【' || s[0] == '[' {
    let (value, end) = roman_token_at(s, 1)
    if value > 0 &&
      end < s.length() &&
      (s[end] == ')' || s[end] == '）' || s[end] == '】' || s[end] == ']') {
      return Some((value - 1, trim_ws(s[end + 1:].to_owned())))
    }
    return None
  }
  let (value, end) = roman_token_at(s, 0)
  if value > 0 && end < s.length() && is_option_sep(s[end]) {
    return Some((value - 1, trim_ws(s[end + 1:].to_owned())))
  }
  None
}

///|
/// 拆同行后续罗马选项："甲 ii. 乙 iii. 丙"（顺序递增、前置空格/分号）。
fn split_inline_roman(
  first_idx : Int32,
  text : String,
) -> Array[(Int32, String)] {
  let result : Array[(Int32, String)] = []
  let mut cur_idx = first_idx
  let mut cur_start = 0
  let mut i = 1
  while i < text.length() {
    let prev = text[i - 1]
    let (value, end) = roman_token_at(text, i)
    if value == cur_idx + 2 &&
      (
        prev == ' ' ||
        prev == '\t' ||
        prev == '\u{3000}' ||
        prev == '；' ||
        prev == ';'
      ) &&
      end < text.length() &&
      is_option_sep(text[end]) {
      result.push((cur_idx, trim_ws(text[cur_start:i - 1].to_owned())))
      cur_idx = value - 1
      cur_start = end + 1
      i = end + 1
    } else {
      i = i + 1
    }
  }
  result.push((cur_idx, trim_ws(text[cur_start:].to_owned())))
  result
}

///|
/// 题干行内嵌罗马选项："正确的是 i. 甲 ii. 乙 iii. 丙 iv. 丁"
/// 至少 i/ii/iii 三项才拆；调用方还须确认后续没有 A/B 字母选项
/// （材料枚举 i/ii/iii 后跟字母选项时不拆）。
fn split_stem_inline_roman(stem : String) -> (String, Array[(Int32, String)]) {
  let mut i = 1
  while i < stem.length() {
    let prev = stem[i - 1]
    let (value, end) = roman_token_at(stem, i)
    if value == 1 &&
      (
        prev == ' ' ||
        prev == '\t' ||
        prev == '\u{3000}' ||
        prev == '：' ||
        prev == ':'
      ) &&
      end < stem.length() &&
      is_option_sep(stem[end]) {
      let opts = split_inline_roman(0, trim_ws(stem[end + 1:].to_owned()))
      if opts.length() >= 3 {
        let mut prefix = trim_ws(stem[0:i].to_owned())
        while prefix.has_suffix("：") || prefix.has_suffix(":") {
          prefix = trim_ws(prefix[0:prefix.length() - 1].to_owned())
        }
        return (prefix, opts)
      }
      return (stem, [])
    }
    i = i + 1
  }
  (stem, [])
}

///|
/// 罗马答案转字母："ii"->"B"、"III"->"C"、"Ⅱ"->"B"。
/// 单字母 i/v/x 不转（可能是第 9/22/24 个字母选项），返回 ""。
fn roman_answer_letter(s : String) -> String {
  let t = trim_ws(s)
  if t.length() == 1 {
    let v = t[0].to_int()
    if (v >= 0x2160 && v <= 0x216B) || (v >= 0x2170 && v <= 0x217B) {
      return index_letter(roman_value(t) - 1)
    }
    return ""
  }
  let value = roman_value(t)
  if value >= 2 {
    index_letter(value - 1)
  } else {
    ""
  }
}

///|
/// 题干填空空数：____/＿＿＿ 下划线组与空括号（ ）/( ) 各算一空。
fn count_blanks(stem : String) -> Int32 {
  let mut count = 0
  let mut i = 0
  while i < stem.length() {
    if stem[i] == '_' || stem[i] == '＿' {
      let start = i
      while i < stem.length() && (stem[i] == '_' || stem[i] == '＿') {
        i = i + 1
      }
      if i - start >= 2 {
        count = count + 1
      }
      continue
    }
    if stem[i] == '（' || stem[i] == '(' {
      let mut j = i + 1
      while j < stem.length() &&
            (stem[j] == ' ' || stem[j] == '\t' || stem[j] == '\u{3000}') {
        j = j + 1
      }
      if j < stem.length() && (stem[j] == '）' || stem[j] == ')') && j > i + 1 {
        count = count + 1
        i = j + 1
        continue
      }
    }
    i = i + 1
  }
  count
}

///|
/// 多空答案段数：优先按 ；; 分段，其次 、，,，最后 /。
/// （"1/2；3/4" 按分号计 2 段，不被分数斜杠误拆）
fn answer_segment_count(answer : String) -> Int32 {
  let t = trim_ws(answer)
  if t.is_empty() {
    return 0
  }
  for seps in [["；", ";"], ["、", "，", ","], ["/"]] {
    let mut norm = t
    for sep in seps {
      norm = replace_all(norm, sep, "\u{1}")
    }
    let mut n = 0
    for seg in norm.split("\u{1}") {
      if !trim_ws(seg.to_owned()).is_empty() {
        n = n + 1
      }
    }
    if n >= 2 {
      return n
    }
  }
  1
}

///|
/// 拆同行后续选项："上海 B. 北京 C. 广州"（首选项文本中含
/// 顺序递增的后续字母标记，前置空格/分号）拆为多个选项。
fn split_inline_options(
  first_idx : Int32,
  text : String,
) -> Array[(Int32, String)] {
  let result : Array[(Int32, String)] = []
  let mut cur_idx = first_idx
  let mut cur_start = 0
  let mut i = 1
  while i + 1 < text.length() {
    let prev = text[i - 1]
    let idx = letter_index(text[i].to_int().unsafe_to_char())
    if idx == cur_idx + 1 &&
      (
        prev == ' ' ||
        prev == '\t' ||
        prev == '\u{3000}' ||
        prev == '；' ||
        prev == ';'
      ) &&
      is_option_sep(text[i + 1]) {
      result.push((cur_idx, trim_ws(text[cur_start:i - 1].to_owned())))
      cur_idx = idx
      cur_start = i + 2
      i = i + 2
    } else {
      i = i + 1
    }
  }
  result.push((cur_idx, trim_ws(text[cur_start:].to_owned())))
  result
}

///|
/// 题干行内嵌选项："首都是：A.上海 B.北京 C.广州 D.深圳"
/// 拆为 (题干, 选项数组)；至少含 A、B 两个标记才拆，避免误判。
fn split_stem_inline(stem : String) -> (String, Array[(Int32, String)]) {
  let mut i = 1
  while i + 1 < stem.length() {
    let prev = stem[i - 1]
    if letter_index(stem[i].to_int().unsafe_to_char()) == 0 &&
      (
        prev == ' ' ||
        prev == '\t' ||
        prev == '\u{3000}' ||
        prev == '：' ||
        prev == ':'
      ) &&
      is_option_sep(stem[i + 1]) {
      let opts = split_inline_options(0, trim_ws(stem[i + 2:].to_owned()))
      if opts.length() >= 2 {
        let mut prefix = trim_ws(stem[0:i].to_owned())
        while prefix.has_suffix("：") || prefix.has_suffix(":") {
          prefix = trim_ws(prefix[0:prefix.length() - 1].to_owned())
        }
        return (prefix, opts)
      }
      return (stem, [])
    }
    i = i + 1
  }
  (stem, [])
}

///|
/// 归一化答案串：只保留 A-Z 字母并转大写（小写/全角/空格/标点均容错）。
fn normalize_answer(answer : String) -> String {
  let parts : Array[String] = []
  for c in answer {
    let idx = letter_index(c)
    if idx >= 0 {
      parts.push(index_letter(idx))
    }
  }
  parts.join("")
}

///|
/// 判断/填空的文本答案词（对/错/√/×/True/False 等）。
fn is_judge_word(s : String) -> Bool {
  s == "对" ||
  s == "错" ||
  s == "正确" ||
  s == "错误" ||
  s == "是" ||
  s == "否" ||
  s == "√" ||
  s == "×" ||
  s == "✓" ||
  s == "✗" ||
  s == "True" ||
  s == "False" ||
  s == "true" ||
  s == "false" ||
  s == "TRUE" ||
  s == "FALSE" ||
  s == "Yes" ||
  s == "No" ||
  s == "yes" ||
  s == "no" ||
  s == "YES" ||
  s == "NO" ||
  s == "T" ||
  s == "F" ||
  s == "Y" ||
  s == "N"
}

///|
/// 编号多空答案："(1)H2O (2)CO2"、"（1）北京 （2）上海"、
/// "1.北京 2.上海"、"①北京 ②上海"、"空1：北京；空2：上海"
/// 归一为 "H2O；CO2" 式分段文本；不足两段或编号不从 1 递增返回 ""。
fn parse_numbered_answer(s : String) -> String {
  let markers : Array[(Int32, Int32, Int32)] = []
  let mut expected = 1
  let mut i = 0
  while i < s.length() {
    let at_boundary = i == 0 ||
      s[i - 1] == ' ' ||
      s[i - 1] == '\t' ||
      s[i - 1] == '\u{3000}' ||
      s[i - 1] == '；' ||
      s[i - 1] == ';' ||
      s[i - 1] == '，' ||
      s[i - 1] == ','
    if at_boundary {
      let mut num = 0
      let mut end = i
      if (s[i] == '(' || s[i] == '（') &&
        i + 2 < s.length() &&
        s[i + 1] >= '0' &&
        s[i + 1] <= '9' {
        let mut j = i + 1
        while j < s.length() && s[j] >= '0' && s[j] <= '9' {
          j = j + 1
        }
        if j < s.length() && (s[j] == ')' || s[j] == '）') {
          num = parse_int(s[i + 1:j].to_owned())
          end = j + 1
        }
      } else if s[i].to_int() >= 0x2460 && s[i].to_int() <= 0x2473 {
        num = s[i].to_int() - 0x2460 + 1
        end = i + 1
      } else if s[i] == '空' &&
        i + 1 < s.length() &&
        s[i + 1] >= '0' &&
        s[i + 1] <= '9' {
        let mut j = i + 1
        while j < s.length() && s[j] >= '0' && s[j] <= '9' {
          j = j + 1
        }
        if j < s.length() && (s[j] == '：' || s[j] == ':' || s[j] == '、') {
          num = parse_int(s[i + 1:j].to_owned())
          end = j + 1
        }
      } else if s[i] >= '0' && s[i] <= '9' {
        let mut j = i
        while j < s.length() && s[j] >= '0' && s[j] <= '9' {
          j = j + 1
        }
        if j < s.length() &&
          (s[j] == '.' || s[j] == '、' || s[j] == ')' || s[j] == '）') &&
          j + 1 < s.length() &&
          !(s[j + 1] >= '0' && s[j + 1] <= '9') {
          num = parse_int(s[i:j].to_owned())
          end = j + 1
        }
      }
      if num == expected && num > 0 {
        markers.push((num, i, end))
        expected = expected + 1
        i = end
        continue
      }
    }
    i = i + 1
  }
  if markers.length() < 2 || markers[0].1 != 0 {
    return ""
  }
  let parts : Array[String] = []
  for k, marker in markers {
    let seg_end = if k + 1 < markers.length() {
      markers[k + 1].1
    } else {
      s.length()
    }
    let mut seg = trim_ws(s[marker.2:seg_end].to_owned())
    while !seg.is_empty() &&
          (
            seg[seg.length() - 1] == '；' ||
            seg[seg.length() - 1] == ';' ||
            seg[seg.length() - 1] == '，' ||
            seg[seg.length() - 1] == ',' ||
            seg[seg.length() - 1] == '、'
          ) {
      seg = trim_ws(seg[0:seg.length() - 1].to_owned())
    }
    if seg.is_empty() {
      return ""
    }
    parts.push(seg)
  }
  parts.join("；")
}

///|
/// 图片答案提取字母："![B图](b.png)"、"![图B](x.png)"、"![](b.png)" -> "B"；
/// alt/文件名无明确字母返回 ""（整串按文本答案处理）。
fn image_answer_letter(s : String) -> String {
  if !s.has_prefix("![") {
    return ""
  }
  let mut alt_end = -1
  let mut i = 2
  while i + 1 < s.length() {
    if s[i] == ']' && s[i + 1] == '(' {
      alt_end = i
      break
    }
    i = i + 1
  }
  if alt_end < 0 {
    return ""
  }
  let alt = trim_ws(s[2:alt_end].to_owned())
  if alt.length() >= 1 &&
    letter_index(alt[0].to_int().unsafe_to_char()) >= 0 &&
    (alt.length() == 1 || letter_index(alt[1].to_int().unsafe_to_char()) < 0) {
    return index_letter(letter_index(alt[0].to_int().unsafe_to_char()))
  }
  if alt.length() >= 2 &&
    alt[0] == '图' &&
    letter_index(alt[1].to_int().unsafe_to_char()) >= 0 {
    return index_letter(letter_index(alt[1].to_int().unsafe_to_char()))
  }
  let rest = s[alt_end + 2:].to_owned()
  let mut name_end = rest.length()
  let mut j = 0
  while j < rest.length() {
    if rest[j] == '.' || rest[j] == ')' || rest[j] == ' ' {
      name_end = j
      break
    }
    j = j + 1
  }
  let name = rest[0:name_end].to_owned()
  let base = match name.split("/").last() {
    Some(b) => b.to_owned()
    None => name
  }
  if base.length() == 1 && letter_index(base[0].to_int().unsafe_to_char()) >= 0 {
    return index_letter(letter_index(base[0].to_int().unsafe_to_char()))
  }
  ""
}

///|
/// 解析答案行冒号后的值：字母答案返回大写字母串（"B"、"AB"、"B、D"、
/// "B. 北京" 取 B）；判断/填空文本答案原样返回（"对"、"北京"、"Beijing"）。
fn parse_answer_value(rest : String) -> String {
  let mut s = trim_ws(rest)
  // 去掉包裹括号与尾部标点
  if s.length() >= 2 &&
    (
      (s[0] == '（' && s[s.length() - 1] == '）') ||
      (s[0] == '(' && s[s.length() - 1] == ')') ||
      (s[0] == '【' && s[s.length() - 1] == '】')
    ) {
    s = trim_ws(s[1:s.length() - 1].to_owned())
  }
  while !s.is_empty() &&
        (
          s[s.length() - 1] == '。' ||
          s[s.length() - 1] == '；' ||
          s[s.length() - 1] == ';'
        ) {
    s = trim_ws(s[0:s.length() - 1].to_owned())
  }
  if s.is_empty() {
    return ""
  }
  if is_judge_word(s) {
    return s
  }
  // LaTeX 包裹的答案："$B$"、"\\(B\\)"、"\\[B\\]"
  if s.length() >= 3 && s[0] == '$' && s[s.length() - 1] == '$' {
    return parse_answer_value(trim_ws(s[1:s.length() - 1].to_owned()))
  }
  if s.length() >= 5 &&
    s[0] == '\\' &&
    (s[1] == '(' || s[1] == '[') &&
    s[s.length() - 2] == '\\' &&
    (s[s.length() - 1] == ')' || s[s.length() - 1] == ']') {
    return parse_answer_value(trim_ws(s[2:s.length() - 2].to_owned()))
  }
  // 图片答案："![B图](b.png)" 取字母
  let img_letter = image_answer_letter(s)
  if !img_letter.is_empty() {
    return img_letter
  }
  // 罗马答案："ii"->B、"III"->C、"Ⅱ"->B（单字母 i/v/x 不转）
  let roman_letter = roman_answer_letter(s)
  if !roman_letter.is_empty() {
    return roman_letter
  }
  // 编号多空答案："(1)H2O (2)CO2" 归一为分段文本
  let numbered = parse_numbered_answer(s)
  if !numbered.is_empty() {
    return numbered
  }
  // "(B) Paris"：括号字母 + 文本
  if s.length() >= 3 &&
    (s[0] == '(' || s[0] == '（') &&
    letter_index(s[1].to_int().unsafe_to_char()) >= 0 &&
    (s[2] == ')' || s[2] == '）') {
    return index_letter(letter_index(s[1].to_int().unsafe_to_char()))
  }
  // "Option B" / "Choice (B) Paris" / "选项B" / 双语 "Answer: B"
  for
    pre in [
      "Option ", "option ", "Choice ", "choice ", "选项", "Answer:", "answer:",
      "答案:", "答案：",
    ] {
    if s.has_prefix(pre) {
      let rest = trim_ws(s[pre.length():].to_owned())
      if !rest.is_empty() {
        return parse_answer_value(rest)
      }
    }
  }
  // 逗号/&/and 分隔多选："A, B"、"A and C"、"A & C"
  {
    let norm = replace_all(
      replace_all(replace_all(s, " and ", " "), " & ", " "),
      ",",
      " ",
    )
    let segs2 : Array[String] = []
    for seg in norm.split(" ") {
      let t = trim_ws(seg.to_owned())
      if !t.is_empty() {
        segs2.push(t)
      }
    }
    if segs2.length() >= 2 {
      let mut all_single = true
      let mut letters = ""
      for t in segs2 {
        if t.length() == 1 && letter_index(t[0].to_int().unsafe_to_char()) >= 0 {
          letters = letters +
            index_letter(letter_index(t[0].to_int().unsafe_to_char()))
        } else {
          all_single = false
        }
      }
      if all_single && letters.length() >= 2 {
        return letters
      }
    }
  }
  // 空格分隔多选："a c d"、"A C"（每段都是单个字母才成立，
  // "Beijing City" 这类文本答案不误拆）
  let segs : Array[String] = []
  for seg in s.split(" ") {
    segs.push(seg.to_owned())
  }
  if segs.length() >= 2 {
    let mut all_single = true
    let mut letters = ""
    for seg in segs {
      let t = trim_ws(seg)
      if t.length() == 1 && letter_index(t[0].to_int().unsafe_to_char()) >= 0 {
        letters = letters +
          index_letter(letter_index(t[0].to_int().unsafe_to_char()))
      } else if !t.is_empty() {
        all_single = false
      }
    }
    if all_single && letters.length() >= 2 {
      return letters
    }
  }
  // 首个空格前的 token
  let mut token_end = s.length()
  let mut i = 0
  while i < s.length() {
    if s[i] == ' ' || s[i] == '\t' || s[i] == '\u{3000}' {
      token_end = i
      break
    }
    i = i + 1
  }
  let token = s[0:token_end].to_owned()
  // token 全由字母与分隔符组成，且不是大小写混合的英文单词
  let mut all_letters = token.length() > 0
  let mut has_upper = false
  let mut has_lower = false
  for c in token {
    if letter_index(c) >= 0 {
      if (c >= 'A' && c <= 'Z') || (c >= 'Ａ' && c <= 'Ｚ') {
        has_upper = true
      } else {
        has_lower = true
      }
    } else if c != '、' && c != ',' && c != '，' && c != '/' && c != '+' {
      all_letters = false
    }
  }
  if all_letters && !(has_upper && has_lower && token.length() > 2) {
    return normalize_answer(token)
  }
  // "B. 北京" / "B、北京"：首字母 + 分隔符 + 文本
  if s.length() >= 2 &&
    letter_index(s[0].to_int().unsafe_to_char()) >= 0 &&
    is_option_sep(s[1]) {
    return index_letter(letter_index(s[0].to_int().unsafe_to_char()))
  }
  // "B 北京"：首字母 + 空格 + 文本
  if token.length() == 1 &&
    letter_index(token[0].to_int().unsafe_to_char()) >= 0 {
    return normalize_answer(token)
  }
  s
}

///|
/// 判断一行是否为答案行，如 "答案：A"、"【答案】C"、"正确答案：B"、
/// "参考答案：B"、"答案是B"、"答案为B"、"故选：B"、"答：B"、"Answer: B"。
/// 是则返回答案值（字母串或文本答案），否则返回 None。
fn answer_line(line : String) -> String? {
  let s = trim_ws(line)
  let prefixes = [
    "正确答案是", "参考答案是", "正确答案：", "正确答案:", "参考答案：",
    "参考答案:", "【正确答案】", "【参考答案】", "答案是", "答案为",
    "答案：", "答案:", "答案 ", "【答案】", "故选：", "故选:", "故选",
    "应选：", "应选:", "选：", "选:", "答：", "答:", "Correct answer:",
    "Correct Answer:", "correct answer:", "The answer is ", "the answer is ", "Correct choice:",
    "Correct Choice:", "Correct:", "correct:", "Answers:", "answers:", "Answer:",
    "answer:", "ANSWER:", "Answer：", "Ans:", "ans:", "Key:", "key:", "答案 Answer:",
    "答案Answer:",
  ]
  for pre in prefixes {
    if s.has_prefix(pre) {
      return Some(parse_answer_value(s[pre.length():].to_owned()))
    }
  }
  None
}

///|
/// 判断一行是否为解析行，如 "解析：…"、"【解析】…"、"答案解析：…"、
/// "【详解】…"、"详解：…"、"Explanation: …"。
/// 是则返回解析文本，否则返回 None。
fn explanation_line(line : String) -> String? {
  let s = trim_ws(line)
  let prefixes = [
    "答案解析：", "答案解析:", "【答案解析】", "解析：", "解析:",
    "【解析】", "【详解】", "详解：", "详解:", "【点评】", "Explanation:",
    "explanation:", "Rationale:", "rationale:", "Reasoning:", "Expl:", "解析 Explanation:",
  ]
  for pre in prefixes {
    if s.has_prefix(pre) {
      return Some(trim_ws(s[pre.length():].to_owned()))
    }
  }
  None
}

///|
/// 答案汇总行/段解析："1.B 2.C"、"1、B；2、C"、"第1题 B 第2题 C"、
/// 压缩式 "1-3：BAC"。返回 (题号, 答案) 数组，无匹配返回空数组。
fn parse_summary_pairs(s : String) -> Array[(Int32, String)] {
  let pairs : Array[(Int32, String)] = []
  let mut i = 0
  while i < s.length() {
    if s[i] < '0' || s[i] > '9' {
      i = i + 1
      continue
    }
    let start = i
    while i < s.length() && s[i] >= '0' && s[i] <= '9' {
      i = i + 1
    }
    // 带符号的 -1/+1 不是题号（符号前是分隔符时）
    let signed = start >= 1 &&
      (s[start - 1] == '-' || s[start - 1] == '+') &&
      (
        start == 1 ||
        s[start - 2] == ' ' ||
        s[start - 2] == '：' ||
        s[start - 2] == ':' ||
        s[start - 2] == '；' ||
        s[start - 2] == ';' ||
        s[start - 2] == '，' ||
        s[start - 2] == ','
      )
    let first = parse_int(s[start:i].to_owned())
    // 可选范围 1-3
    let mut last = first
    if i + 1 < s.length() &&
      (s[i] == '-' || s[i] == '—' || s[i] == '~') &&
      s[i + 1] >= '0' &&
      s[i + 1] <= '9' {
      i = i + 1
      let rstart = i
      while i < s.length() && s[i] >= '0' && s[i] <= '9' {
        i = i + 1
      }
      last = parse_int(s[rstart:i].to_owned())
    }
    if i < s.length() && s[i] == '题' {
      i = i + 1
    }
    // 分隔符（"1-B" 式汇总连字符：其后是字母才算分隔）
    if i + 1 < s.length() &&
      s[i] == '-' &&
      letter_index(s[i + 1].to_int().unsafe_to_char()) >= 0 {
      i = i + 1
    }
    while i < s.length() &&
          (
            s[i] == '.' ||
            s[i] == '、' ||
            s[i] == ':' ||
            s[i] == '：' ||
            s[i] == ')' ||
            s[i] == '）' ||
            s[i] == ' ' ||
            s[i] == '\t' ||
            s[i] == '\u{3000}'
          ) {
      i = i + 1
    }
    // 答案字母串或判断符号
    let astart = i
    while i < s.length() &&
          (
            letter_index(s[i].to_int().unsafe_to_char()) >= 0 ||
            s[i] == '√' ||
            s[i] == '×' ||
            s[i] == '对' ||
            s[i] == '错'
          ) {
      i = i + 1
    }
    if i == astart || signed || first <= 0 || last < first {
      continue
    }
    let raw = s[astart:i].to_owned()
    if last > first && raw.length() == last - first + 1 {
      let mut k = 0
      while k < raw.length() {
        pairs.push(
          (
            first + k,
            parse_answer_value(raw[k].to_int().unsafe_to_char().to_string()),
          ),
        )
        k = k + 1
      }
    } else if last == first {
      pairs.push((first, parse_answer_value(raw)))
    }
  }
  pairs
}

///|
/// 答案汇总标题行："参考答案"、"答案汇总"、"答案一览"、"试题答案"。
fn is_summary_heading(line : String) -> Bool {
  let s = trim_ws(line)
  s == "参考答案" ||
  s == "答案汇总" ||
  s == "答案一览" ||
  s == "试题答案" ||
  s == "答案表" ||
  s == "参考答案：" ||
  s == "答案汇总：" ||
  s == "【参考答案】" ||
  s == "【答案】" ||
  s == "【答案汇总】" ||
  s == "[参考答案]" ||
  s == "Answer Key" ||
  s == "Answer key" ||
  s == "ANSWER KEY" ||
  s == "Answers" ||
  s == "answers" ||
  s == "Answer Key:" ||
  s == "Answers:" ||
  s == "Solutions" ||
  s == "Solutions:"
}

///|
/// 一行是否纯答案汇总（只有题号/答案字母/分隔符），
/// 如 "1.B 2.C"、"第1题 B"；含题干文字的行不是汇总。
fn is_pure_summary_line(line : String) -> Bool {
  if parse_summary_pairs(line).is_empty() {
    return false
  }
  for c in line {
    let v = c.to_int()
    if (c >= '0' && c <= '9') ||
      letter_index(c) >= 0 ||
      c == '.' ||
      c == '、' ||
      c == ':' ||
      c == '：' ||
      c == ')' ||
      c == '）' ||
      c == '(' ||
      c == '（' ||
      c == '-' ||
      c == '—' ||
      c == '~' ||
      c == '；' ||
      c == ';' ||
      c == '，' ||
      c == ',' ||
      c == '题' ||
      c == '第' ||
      c == '√' ||
      c == '×' ||
      c == '对' ||
      c == '错' ||
      (v < 65536 && is_space_unit(v.to_uint16())) {
      continue
    }
    return false
  }
  true
}

///|
/// 题干内嵌答案："首都是（ B ）？"、"正确的是（A）。"、"地球是圆的（√）"
/// 返回字母/判断符号；括号在句中引用选项（如"选项（A）正确"）不提取。
fn embedded_answer(stem : String) -> String {
  let mut i = 0
  while i < stem.length() {
    if stem[i] == '（' || stem[i] == '(' {
      let mut j = i + 1
      let mut content = ""
      let mut spaced = false
      while j < stem.length() && stem[j] != '）' && stem[j] != ')' {
        if stem[j] == ' ' || stem[j] == '\u{3000}' {
          spaced = true
        } else if content.length() <= 4 {
          // 只保留前几个字符判长，超长括号内容不再逐字拼接
          content = content + stem[j].to_int().unsafe_to_char().to_string()
        }
        j = j + 1
      }
      if j < stem.length() && !content.is_empty() && content.length() <= 4 {
        let tail = trim_ws(stem[j + 1:].to_owned())
        let tail_ok = tail.is_empty() ||
          tail == "。" ||
          tail == "？" ||
          tail == "?" ||
          tail == "！" ||
          tail == "!"
        let mut letters_ok = true
        for c in content {
          if !(c >= 'A' && c <= 'Z') && c != '√' && c != '×' {
            letters_ok = false
          }
        }
        if letters_ok && (tail_ok || spaced) {
          return content
        }
      }
      i = j
    }
    i = i + 1
  }
  ""
}

///|
/// 从解析文本提取明确结论式答案："故选B"、"因此选C"、"答案为D"、
/// "正确选项是B"。只认强结论短语，逐项分析（"A选项错误"）不提取；
/// 多处结论不一致时取最后一处（解析结论通常在末尾）。
fn explanation_answer(expl : String) -> String {
  let markers = [
    "故选", "因此选", "所以选", "答案为", "答案是", "正确选项是",
    "正确选项为", "应选",
  ]
  let mut found = ""
  let mut i = 0
  while i < expl.length() {
    for m in markers {
      if i + m.length() <= expl.length() && expl[i:i + m.length()] == m {
        let mut j = i + m.length()
        while j < expl.length() &&
              (expl[j] == '：' || expl[j] == ':' || expl[j] == ' ') {
          j = j + 1
        }
        let mut letters = ""
        while j < expl.length() &&
              letter_index(expl[j].to_int().unsafe_to_char()) >= 0 &&
              letters.length() < 8 {
          letters = letters +
            index_letter(letter_index(expl[j].to_int().unsafe_to_char()))
          j = j + 1
        }
        // 字母后紧跟汉字且不是句末标点时多半是英文单词，不提取
        if !letters.is_empty() &&
          (
            j >= expl.length() ||
            expl[j] == '。' ||
            expl[j] == '，' ||
            expl[j] == ',' ||
            expl[j] == '；' ||
            expl[j] == ';' ||
            expl[j] == ' ' ||
            expl[j] == '）' ||
            expl[j] == ')'
          ) {
          found = letters
        }
      }
    }
    i = i + 1
  }
  found
}

///|
/// 解析汇总分发："解析：1.甲正确。2.乙正确。" 一行含多题解析时，
/// 按题号拆分返回 (题号, 解析)；不是汇总式返回空数组。
/// 要求从 1 或连续递增题号开始且至少两段，避免误拆单题解析枚举。
fn explanation_summary_parts(text : String) -> Array[(Int32, String)] {
  let parts : Array[(Int32, String)] = []
  let mut i = 0
  let mut expect = -1
  let mut cur_num = -1
  let mut cur_start = 0
  while i < text.length() {
    if text[i] >= '0' &&
      text[i] <= '9' &&
      (
        i == 0 ||
        text[i - 1] == '。' ||
        text[i - 1] == '；' ||
        text[i - 1] == ';' ||
        text[i - 1] == ' '
      ) {
      let start = i
      while i < text.length() && text[i] >= '0' && text[i] <= '9' {
        i = i + 1
      }
      if i < text.length() &&
        (
          text[i] == '.' ||
          text[i] == '、' ||
          text[i] == '：' ||
          text[i] == ':'
        ) &&
        !(i + 1 < text.length() && text[i + 1] >= '0' && text[i + 1] <= '9') {
        let num = parse_int(text[start:i].to_owned())
        if num > 0 && (expect < 0 || num == expect) {
          if cur_num > 0 {
            parts.push((cur_num, trim_ws(text[cur_start:start].to_owned())))
          } else if start > 0 {
            // 题号前有正文：不是纯汇总
            return []
          }
          cur_num = num
          expect = num + 1
          cur_start = i + 1
          i = i + 1
          continue
        }
      }
      continue
    }
    i = i + 1
  }
  if cur_num > 0 {
    parts.push((cur_num, trim_ws(text[cur_start:].to_owned())))
  }
  if parts.length() >= 2 {
    parts
  } else {
    []
  }
}

///|
/// 解析题库文本为题目数组。容错处理：BOM、CRLF、Markdown/HTML 标记、
/// 题干多行续写、同行多个选项（"A. 甲 B. 乙"）、题干内嵌选项、
/// 选项乱序到达时按字母归位、判断/填空文本答案、文末答案汇总
/// （"参考答案：1.B 2.C"、压缩式 "1-3：BAC"）、Markdown 表格题库。
/// 首道题号前的标题/说明（前言）不生成幻影题；章节标题行跳过；
/// 解析中枚举的选项行/编号行不误拆题。
/// 同一选项字母重复出现时保留先到的一行，字母记入 duplicate_labels；
/// 同一题出现不同答案时保留先到的，后到的记入 conflicting_answers。

///|
/// Moodle GIFT 单行题："::标题:: 题干 {~错 =对 ~错}"、
/// 判断题 "题干 {TRUE}" / "{FALSE}"、多选多个 =。
/// 是 GIFT 行返回题目，否则 None。反馈 #… 忽略。
fn gift_line(line : String) -> Question? {
  let s = trim_ws(line)
  let mut open = -1
  let mut close = -1
  let mut i = 0
  while i < s.length() {
    if s[i] == '{' && open < 0 {
      open = i
    }
    if s[i] == '}' {
      close = i
    }
    i = i + 1
  }
  if open < 0 || close <= open {
    return None
  }
  let mut stem = trim_ws(s[0:open].to_owned())
  // ::标题:: 前缀去掉
  if stem.has_prefix("::") {
    let rest = stem[2:].to_owned()
    let mut j = 0
    let mut found = -1
    while j + 1 < rest.length() {
      if rest[j] == ':' && rest[j + 1] == ':' {
        found = j
        break
      }
      j = j + 1
    }
    if found >= 0 {
      stem = trim_ws(rest[found + 2:].to_owned())
    }
  }
  let inner = trim_ws(s[open + 1:close].to_owned())
  if stem.is_empty() || inner.is_empty() {
    return None
  }
  if inner == "TRUE" ||
    inner == "True" ||
    inner == "FALSE" ||
    inner == "False" ||
    inner == "T" ||
    inner == "F" {
    let ans = if inner == "TRUE" || inner == "True" || inner == "T" {
      "A"
    } else {
      "B"
    }
    return Some({
      index: 0,
      stem,
      options: ["True", "False"],
      answer: ans,
      explanation: "",
      duplicate_labels: "",
      conflicting_answers: "",
    })
  }
  if !inner.contains("=") && !inner.contains("~") {
    return None
  }
  let options : Array[String] = []
  let mut answer = ""
  let mut k = 0
  while k < inner.length() {
    if inner[k] == '=' || inner[k] == '~' {
      let correct = inner[k] == '='
      let start = k + 1
      let mut j = start
      while j < inner.length() && inner[j] != '=' && inner[j] != '~' {
        j = j + 1
      }
      let mut text = trim_ws(inner[start:j].to_owned())
      // 去掉 %50% 权重与 #反馈
      if text.has_prefix("%") {
        let mut m = 1
        while m < text.length() && text[m] != '%' {
          m = m + 1
        }
        if m < text.length() {
          text = trim_ws(text[m + 1:].to_owned())
        }
      }
      let mut hash = -1
      let mut m = 0
      while m < text.length() {
        if text[m] == '#' {
          hash = m
          break
        }
        m = m + 1
      }
      if hash >= 0 {
        text = trim_ws(text[0:hash].to_owned())
      }
      if correct {
        answer = answer + index_letter(options.length())
      }
      options.push(text)
      k = j
    } else {
      k = k + 1
    }
  }
  if options.length() < 2 {
    return None
  }
  Some({
    index: 0,
    stem,
    options,
    answer,
    explanation: "",
    duplicate_labels: "",
    conflicting_answers: "",
  })
}

///|
pub fn parse_quiz(content : String) -> Array[Question] {
  let questions : Array[Question] = []
  let summary : Array[(Int32, String)] = []
  let mut stem_parts : Array[String] = []
  let mut options : Array[String] = []
  let mut answer = ""
  let mut explanation_parts : Array[String] = []
  let mut duplicate_labels = ""
  let mut conflicting_answers = ""
  let mut started = false
  // committed：当前题已由题号/选项/答案/解析确认；
  // 未确认的暂存题干在题号到达时按前言丢弃。
  let mut committed = false
  let mut in_explanation = false
  let mut skipping_section = false
  let mut in_summary = false
  let mut blank_before = true
  let mut answer_before_options = false
  let mut marked_answer = ""
  let mut in_code = false
  // Markdown 表格列映射（-1 表示未识别表头）
  let mut table_stem_col = -1
  let mut table_answer_col = -1
  let mut table_exp_col = -1
  let mut table_header_cells : Array[String] = []
  let lines = split_lines(content)
  let mut li = 0
  while li < lines.length() {
    let line = lines[li]
    li = li + 1
    let trimmed = trim_ws(line)
    if trimmed.is_empty() {
      blank_before = true
      continue
    }
    let had_blank = blank_before
    blank_before = false
    // 代码围栏：围栏内行原样并入当前字段，不作结构解析
    // （编号代码行/选项样式代码行不得拆题）
    if trimmed == "```" {
      in_code = !in_code
      continue
    }
    if in_code {
      if in_explanation {
        explanation_parts.push(trimmed)
      } else if !options.is_empty() && answer.is_empty() {
        let last = options.length() - 1
        options[last] = join_parts([options[last], trimmed])
      } else {
        stem_parts.push(trimmed)
        started = true
        committed = true
      }
      continue
    }
    // Moodle GIFT 单行题
    match gift_line(trimmed) {
      Some(gq) => {
        if committed {
          questions.push({
            index: questions.length() + 1,
            stem: join_parts(stem_parts),
            options,
            answer: if answer.is_empty() {
              marked_answer
            } else {
              answer
            },
            explanation: join_parts(explanation_parts),
            duplicate_labels,
            conflicting_answers,
          })
        }
        questions.push({
          index: questions.length() + 1,
          stem: gq.stem,
          options: gq.options,
          answer: gq.answer,
          explanation: gq.explanation,
          duplicate_labels: "",
          conflicting_answers: "",
        })
        stem_parts = []
        options = []
        answer = ""
        marked_answer = ""
        marked_answer = ""
        explanation_parts = []
        duplicate_labels = ""
        conflicting_answers = ""
        started = false
        committed = false
        in_explanation = false
        continue
      }
      None => ()
    }
    // 答案汇总段：逐行解析 (题号, 答案)
    if in_summary {
      let pairs = parse_summary_pairs(trimmed)
      if !pairs.is_empty() && is_pure_summary_line(trimmed) {
        for pair in pairs {
          summary.push(pair)
        }
        continue
      }
      in_summary = false
    }
    // Markdown 表格行
    if trimmed.has_prefix("|") {
      let cells = table_cells(trimmed)
      if is_table_separator(cells) {
        continue
      }
      let header = table_header(cells)
      if header.0 >= 0 {
        table_stem_col = header.0
        table_answer_col = header.1
        table_exp_col = header.2
        table_header_cells = cells
        continue
      }
      if table_stem_col >= 0 && cells.length() > table_stem_col {
        // 行比表头长：多出的单元格多半是题干中未转义的竖线拆出来的，
        // 并回题干列，保持答案/解析列对齐，不冒充额外选项
        let mut cells = cells
        if cells.length() > table_header_cells.length() &&
          !table_header_cells.is_empty() {
          let surplus = cells.length() - table_header_cells.length()
          let merged : Array[String] = []
          let mut mi = 0
          while mi < cells.length() {
            if mi == table_stem_col {
              let seg : Array[String] = []
              for t in 0..<=surplus {
                seg.push(cells[mi + t])
              }
              merged.push(seg.join("|"))
              mi = mi + surplus + 1
            } else {
              merged.push(cells[mi])
              mi = mi + 1
            }
          }
          cells = merged
        }
        if committed {
          questions.push({
            index: questions.length() + 1,
            stem: join_parts(stem_parts),
            options,
            answer: if answer.is_empty() {
              marked_answer
            } else {
              answer
            },
            explanation: join_parts(explanation_parts),
            duplicate_labels,
            conflicting_answers,
          })
        }
        // 选项列可位于答案列之前或之后：除题干/答案/解析/元数据列外
        // 的单元格按顺序作选项
        let row_options : Array[String] = []
        let mut ci = 0
        while ci < cells.length() {
          let header_name = if ci < table_header_cells.length() {
            table_header_cells[ci]
          } else {
            ""
          }
          if ci != table_stem_col &&
            ci != table_answer_col &&
            ci != table_exp_col &&
            !is_table_meta_col(header_name) &&
            (
              !is_table_recognized_col(header_name) ||
              header_name == "Options" ||
              header_name == "Choices" ||
              header_name == "选项"
            ) {
            row_options.push(cells[ci])
          }
          ci = ci + 1
        }
        while !row_options.is_empty() &&
              trim_ws(row_options[row_options.length() - 1]).is_empty() {
          ignore(row_options.pop())
        }
        // 单个 Options/选项 列内以 ; 分隔多选项时拆开
        let mut row_options = row_options
        if row_options.length() == 1 && row_options[0].contains(";") {
          let split_opts : Array[String] = []
          for seg in row_options[0].split(";") {
            let t = trim_ws(seg.to_owned())
            if !t.is_empty() {
              split_opts.push(t)
            }
          }
          if split_opts.length() >= 2 {
            row_options = split_opts
          }
        }
        questions.push({
          index: questions.length() + 1,
          stem: cells[table_stem_col],
          options: row_options,
          answer: if table_answer_col >= 0 && table_answer_col < cells.length() {
            parse_answer_value(cells[table_answer_col])
          } else {
            ""
          },
          explanation: if table_exp_col >= 0 && table_exp_col < cells.length() {
            cells[table_exp_col]
          } else {
            ""
          },
          duplicate_labels: "",
          conflicting_answers: "",
        })
        stem_parts = []
        options = []
        answer = ""
        marked_answer = ""
        explanation_parts = []
        duplicate_labels = ""
        conflicting_answers = ""
        started = false
        committed = false
        in_explanation = false
        continue
      }
    }
    // 答案汇总标题（已有题目时）：收尾当前题后进入汇总段
    if is_summary_heading(trimmed) {
      if committed {
        questions.push({
          index: questions.length() + 1,
          stem: join_parts(stem_parts),
          options,
          answer: if answer.is_empty() {
            marked_answer
          } else {
            answer
          },
          explanation: join_parts(explanation_parts),
          duplicate_labels,
          conflicting_answers,
        })
      }
      stem_parts = []
      options = []
      answer = ""
      marked_answer = ""
      explanation_parts = []
      duplicate_labels = ""
      conflicting_answers = ""
      started = false
      committed = false
      in_explanation = false
      in_summary = true
      continue
    }
    // 答案汇总单行："参考答案：1.B 2.C"、"答案：1.B 2.C"、
    // "【参考答案】1.A 2.B"（真实试卷文末汇总常用这几种写法）。
    // 要求至少两对、或一对且题号不等于当前题序，避免把本题
    // 「答案：1.B」式单题答案误当汇总；冒号后纯汇总才成立。
    let summary_prefix_len = if trimmed.has_prefix("参考答案：") ||
      trimmed.has_prefix("参考答案:") ||
      trimmed.has_prefix("答案汇总：") ||
      trimmed.has_prefix("答案汇总:") {
      5
    } else if trimmed.has_prefix("【参考答案】") {
      6
    } else if trimmed.has_prefix("【答案】") {
      4
    } else if trimmed.has_prefix("Answer Key:") {
      11
    } else if trimmed.has_prefix("Answer key:") {
      11
    } else if trimmed.has_prefix("Solutions:") {
      10
    } else if trimmed.has_prefix("Answers:") {
      8
    } else if trimmed.has_prefix("答案：") || trimmed.has_prefix("答案:") {
      3
    } else {
      0
    }
    if summary_prefix_len > 0 {
      let rest = trim_ws(trimmed[summary_prefix_len:].to_owned())
      let pairs = parse_summary_pairs(rest)
      if (
          pairs.length() >= 2 ||
          (pairs.length() == 1 && summary_prefix_len >= 5)
        ) &&
        is_pure_summary_line(rest) &&
        !rest.has_prefix("(") &&
        !rest.has_prefix("（") {
        for pair in pairs {
          summary.push(pair)
        }
        continue
      }
      if summary_prefix_len >= 5 {
        // 畸形汇总（如范围与答案个数不符 1-999：AAAA、倒序 3-1：ABC）：
        // 冒号后以数字开头的是汇总尝试，整行丢弃，不当作本题文本答案
        if !rest.is_empty() &&
          (
            (rest[0] >= '0' && rest[0] <= '9') ||
            (
              (rest[0] == '-' || rest[0] == '+') &&
              rest.length() > 1 &&
              rest[1] >= '0' &&
              rest[1] <= '9'
            )
          ) {
          continue
        }
      }
    }
    // 章节标题：跳过标题及其后说明，直到下一题号
    if is_section_heading(trimmed) {
      skipping_section = true
      continue
    }
    match question_line(line) {
      Some((number, s)) => {
        // 解析中无空行的编号枚举（"1. 首先…2. 其次…"）是解析续写，不拆题；
        // 向后看不到选项/答案行时按枚举处理，看到则为下一题
        if in_explanation && !had_blank && number >= 0 {
          let mut looks_like_question = false
          let mut saw_option_a = false
          let mut peek = li
          let mut scanned = 0
          while peek < lines.length() && scanned < 10 {
            let ahead = trim_ws(lines[peek])
            peek = peek + 1
            if ahead.is_empty() {
              continue
            }
            scanned = scanned + 1
            match option_line(ahead, 0) {
              Some((0, _)) => saw_option_a = true
              Some((idx, _)) =>
                if saw_option_a && idx > 0 {
                  looks_like_question = true
                }
              None => ()
            }
            match answer_line(ahead) {
              // 判断/填空题没有选项，答案行本身即下一题证据
              Some(_) => looks_like_question = true
              None => ()
            }
            match explanation_line(ahead) {
              Some(_) => if saw_option_a { looks_like_question = true }
              None => ()
            }
            if is_summary_heading(ahead) {
              looks_like_question = true
            }
            match question_line(ahead) {
              Some(_) => break
              None => ()
            }
            if looks_like_question {
              break
            }
          }
          if !looks_like_question {
            explanation_parts.push(trimmed)
            continue
          }
        }
        // 无围栏编号代码行："1. Consider:" 后 "2. int a = 1;" 这类
        // 带代码符号的编号行是题干续写，不是新题（当前题尚无选项/答案）
        if options.is_empty() &&
          answer.is_empty() &&
          explanation_parts.is_empty() &&
          !stem_parts.is_empty() &&
          number > 0 &&
          (
            s.contains("=") ||
            s.contains(";") ||
            s.contains("print") ||
            s.contains("println")
          ) &&
          !s.contains("?") &&
          !s.contains("？") {
          stem_parts.push(trimmed)
          continue
        }
        // 材料/母题：当前只有题干、无选项无答案无解析时，
        // 它是下一题的材料前缀，并入下一题题干，不单独成幻影题，
        // 也不丢弃（阅读材料题的题干完整性）。
        // 首题前言（started 但未 committed）仍按前言丢弃。
        let mut material_prefix : Array[String] = []
        let stem_joined = join_parts(stem_parts)
        let looks_material = stem_joined.contains("材料") ||
          stem_joined.contains("Passage") ||
          stem_joined.contains("passage") ||
          stem_joined.contains("Reading") ||
          stem_joined.contains("Directions") ||
          stem_joined.contains("阅读") ||
          stem_joined.contains("根据") ||
          stem_joined.contains("下文") ||
          stem_joined.contains("短文") ||
          stem_joined.contains("完成下列") ||
          (stem_joined.contains("回答") && stem_joined.contains("题"))
        if options.is_empty() &&
          answer.is_empty() &&
          explanation_parts.is_empty() &&
          !stem_parts.is_empty() &&
          (
            looks_material ||
            (
              committed &&
              (trimmed.has_prefix("(") || trimmed.has_prefix("（"))
            )
          ) {
          material_prefix = stem_parts
        } else if committed {
          questions.push({
            index: questions.length() + 1,
            stem: join_parts(stem_parts),
            options,
            answer: if answer.is_empty() {
              marked_answer
            } else {
              answer
            },
            explanation: join_parts(explanation_parts),
            duplicate_labels,
            conflicting_answers,
          })
        }
        let (stem_text0, inline_opts0) = split_stem_inline(s)
        // 题干内嵌罗马选项；后续若有 A/B 字母选项则是材料枚举，不拆
        let (stem_text, inline_opts) = if inline_opts0.is_empty() {
          let (rprefix, ropts) = split_stem_inline_roman(s)
          let mut letter_ahead = false
          let mut saw_a = false
          let mut peek = li
          let mut scanned = 0
          while peek < lines.length() && scanned < 6 {
            let ahead = trim_ws(lines[peek])
            peek = peek + 1
            if ahead.is_empty() {
              continue
            }
            scanned = scanned + 1
            if answer_line(ahead) is Some(_) ||
              explanation_line(ahead) is Some(_) ||
              question_line(ahead) is Some(_) {
              break
            }
            match option_line(ahead, 0) {
              Some((0, _)) => saw_a = true
              Some((idx2, _)) =>
                if saw_a && idx2 > 0 && roman_option_line(ahead) is None {
                  letter_ahead = true
                }
              None => ()
            }
            if letter_ahead {
              break
            }
          }
          if letter_ahead {
            (stem_text0, inline_opts0)
          } else {
            (rprefix, ropts)
          }
        } else {
          (stem_text0, inline_opts0)
        }
        stem_parts = material_prefix
        if !stem_text.is_empty() {
          stem_parts.push(stem_text)
        }
        options = []
        answer = ""
        marked_answer = ""
        explanation_parts = []
        duplicate_labels = ""
        conflicting_answers = ""
        started = true
        committed = true
        in_explanation = false
        skipping_section = false
        answer_before_options = false
        for opt in inline_opts {
          while options.length() <= opt.0 {
            options.push("")
          }
          options[opt.0] = opt.1
        }
        continue
      }
      None => ()
    }
    // 选项行：解析开始后、或已有答案且已有选项时，
    // 选项样式的行是解析枚举，不再当选项
    let expected = options.length()
    // ✓ B. 正确项 / ✔ B. … 前缀标记正确答案
    let mut opt_line_text = line
    let mut line_marked = false
    if trimmed.has_prefix("✓") ||
      trimmed.has_prefix("✔") ||
      trimmed.has_prefix("☑") {
      let rest = trim_ws(trimmed[1:].to_owned())
      match option_line(rest, expected) {
        Some(_) => {
          opt_line_text = rest
          line_marked = true
        }
        None => ()
      }
    }
    // 罗马选项行：下标须等于期望位置（i 在 A 位、ii 在 B 位…）；
    // 首项 i 还须后续确有 ii/iii 序列且其后不是 A 字母选项
    // （材料枚举 i/ii/iii、(i)(ii) 子题不误拆为选项）
    match roman_option_line(opt_line_text) {
      Some((ridx, rtext)) =>
        if !in_explanation &&
          (answer.is_empty() || options.is_empty() || answer_before_options) &&
          ridx == expected {
          let mut roman_ok = expected > 0
          if expected == 0 {
            if split_inline_roman(0, rtext).length() >= 3 {
              roman_ok = true
            } else {
              let mut seq = 1
              let mut peek = li
              let mut scanned = 0
              while peek < lines.length() && scanned < 8 && seq < 3 {
                let ahead = trim_ws(lines[peek])
                peek = peek + 1
                if ahead.is_empty() {
                  continue
                }
                scanned = scanned + 1
                match roman_option_line(ahead) {
                  Some((aidx, atext)) =>
                    if aidx == seq {
                      seq = seq +
                        1 +
                        (split_inline_roman(aidx, atext).length() - 1)
                    } else {
                      break
                    }
                  None => break
                }
              }
              if seq >= 3 {
                roman_ok = true
                // 序列后紧跟 A 字母选项：是材料枚举 + 字母选项，不拆
                let mut peek2 = peek
                let mut scanned2 = 0
                while peek2 < lines.length() && scanned2 < 4 {
                  let ahead = trim_ws(lines[peek2])
                  peek2 = peek2 + 1
                  if ahead.is_empty() {
                    continue
                  }
                  scanned2 = scanned2 + 1
                  match option_line(ahead, 0) {
                    Some((0, _)) =>
                      if roman_option_line(ahead) is None {
                        roman_ok = false
                      }
                    _ => ()
                  }
                  break
                }
              }
            }
          }
          if !roman_ok && ridx == 0 && expected == 0 {
            // i/(i) 开头但无 ii/iii 选项序列：是子题/材料枚举，
            // 并入题干，不能按字母 I 生成 9 个选项
            stem_parts.push(trimmed)
            started = true
            continue
          }
          if roman_ok {
            if !started {
              started = true
            }
            committed = true
            skipping_section = false
            for opt in split_inline_roman(ridx, rtext) {
              while options.length() <= opt.0 {
                options.push("")
              }
              let mut opt_text = trim_ws(opt.1)
              if opt_text.has_suffix(" *") ||
                opt_text.has_suffix(" ✓") ||
                opt_text.has_suffix(" ✔") {
                marked_answer = index_letter(opt.0)
                opt_text = trim_ws(opt_text[0:opt_text.length() - 2].to_owned())
              }
              if line_marked && opt.0 == ridx {
                marked_answer = index_letter(opt.0)
              }
              if trim_ws(options[opt.0]).is_empty() {
                options[opt.0] = opt_text
              } else if !duplicate_labels.contains(index_letter(opt.0)) {
                duplicate_labels = duplicate_labels + index_letter(opt.0)
              }
            }
            continue
          }
        }
      None => ()
    }
    match option_line(opt_line_text, expected) {
      Some((idx, text)) =>
        if !in_explanation &&
          (answer.is_empty() || options.is_empty() || answer_before_options) {
          // 题干续行以 C. 开头且下一行是 A. 选项时，是题干不是选项
          let mut stem_continuation = false
          if options.is_empty() && idx > 0 {
            // 题干续行 "C. 语言…" 后面会出现真正的 A/B/C/D 选项序列
            // （同字母再次出现）；乱序选项 C/A/B/D 中 C 不再出现
            let mut peek = li
            let mut scanned = 0
            while peek < lines.length() && scanned < 8 {
              let ahead = trim_ws(lines[peek])
              peek = peek + 1
              if ahead.is_empty() {
                continue
              }
              scanned = scanned + 1
              match option_line(ahead, 0) {
                Some((next_idx, _)) =>
                  if next_idx == idx {
                    stem_continuation = true
                  }
                None => break
              }
              if stem_continuation {
                break
              }
            }
          }
          if !stem_continuation {
            if !started {
              started = true
            }
            committed = true
            skipping_section = false
            for opt in split_inline_options(idx, text) {
              while options.length() <= opt.0 {
                options.push("")
              }
              let mut opt_text = trim_ws(opt.1)
              // 尾部标记正确答案："4 *" / "Paris ✓"（孤星/对勾）
              if opt_text.has_suffix(" *") ||
                opt_text.has_suffix(" ✓") ||
                opt_text.has_suffix(" ✔") {
                marked_answer = index_letter(opt.0)
                opt_text = trim_ws(opt_text[0:opt_text.length() - 2].to_owned())
              }
              if line_marked && opt.0 == idx {
                marked_answer = index_letter(opt.0)
              }
              if trim_ws(options[opt.0]).is_empty() {
                options[opt.0] = opt_text
              } else if !duplicate_labels.contains(index_letter(opt.0)) {
                duplicate_labels = duplicate_labels + index_letter(opt.0)
              }
            }
            continue
          }
        }
      None => ()
    }
    if trimmed.has_prefix("Solution:") || trimmed.has_prefix("solution:") {
      let rest = trim_ws(trimmed[9:].to_owned())
      let a = parse_answer_value(rest)
      if !a.is_empty() && a.length() <= 8 {
        if answer.is_empty() {
          answer = a
        } else if a != answer {
          conflicting_answers = add_conflict(conflicting_answers, a)
        }
        // "B. Because …" 后半作解析
        if rest.length() >= 2 &&
          letter_index(rest[0].to_int().unsafe_to_char()) >= 0 &&
          is_option_sep(rest[1]) {
          let expl = trim_ws(rest[2:].to_owned())
          if expl.length() > 2 {
            explanation_parts.push(expl)
            in_explanation = true
          }
        }
        committed = true
        skipping_section = false
        continue
      }
    }
    match answer_line(line) {
      Some(a) => {
        if options.is_empty() {
          answer_before_options = true
        }
        if answer.is_empty() {
          answer = a
        } else if a != answer && !a.is_empty() {
          conflicting_answers = add_conflict(conflicting_answers, a)
        }
        committed = true
        skipping_section = false
        continue
      }
      None => ()
    }
    match explanation_line(line) {
      Some(e) => {
        // 多段解析拼接保留，不覆盖先到的
        explanation_parts.push(e)
        in_explanation = true
        committed = true
        skipping_section = false
        continue
      }
      None => ()
    }
    if trimmed.has_prefix("解析 ") && !options.is_empty() {
      explanation_parts.push(trim_ws(trimmed[3:].to_owned()))
      in_explanation = true
      committed = true
      continue
    }
    if skipping_section {
      continue
    }
    // Aiken 格式：无题号题干 + 选项 + ANSWER: X，下一题题干
    // 无题号直接跟在答案后；向后看到 A/B 选项序列才拆新题，
    // 否则按解析续写（不误拆英文解析段落）
    if !answer.is_empty() && !options.is_empty() && !in_explanation {
      let mut looks_new = false
      let mut saw_a = false
      let mut peek = li
      let mut scanned = 0
      while peek < lines.length() && scanned < 6 {
        let ahead = trim_ws(lines[peek])
        peek = peek + 1
        if ahead.is_empty() {
          continue
        }
        scanned = scanned + 1
        match option_line(ahead, 0) {
          Some((0, _)) => saw_a = true
          Some((idx2, _)) => if saw_a && idx2 > 0 { looks_new = true }
          None => ()
        }
        if looks_new {
          break
        }
      }
      if looks_new {
        questions.push({
          index: questions.length() + 1,
          stem: join_parts(stem_parts),
          options,
          answer: if answer.is_empty() {
            marked_answer
          } else {
            answer
          },
          explanation: join_parts(explanation_parts),
          duplicate_labels,
          conflicting_answers,
        })
        stem_parts = [trimmed]
        options = []
        answer = ""
        marked_answer = ""
        explanation_parts = []
        duplicate_labels = ""
        conflicting_answers = ""
        started = true
        committed = true
        in_explanation = false
        answer_before_options = false
        continue
      }
    }
    // 无题号题干行内嵌选项："首都是？ A. 上海 B. 北京 …"
    if options.is_empty() && !in_explanation && answer.is_empty() {
      let (prefix0, inline_opts0) = split_stem_inline(trimmed)
      let (prefix, inline_opts) = if inline_opts0.is_empty() {
        split_stem_inline_roman(trimmed)
      } else {
        (prefix0, inline_opts0)
      }
      if inline_opts.length() >= 2 {
        if !prefix.is_empty() {
          stem_parts.push(prefix)
          started = true
        }
        committed = true
        for opt in inline_opts {
          while options.length() <= opt.0 {
            options.push("")
          }
          options[opt.0] = opt.1
        }
        continue
      }
    }
    // 无法识别的行：选项出现前并入题干；解析开始后并入解析；
    // 选项之后、答案之前视为最后一个选项的续写
    if !answer.is_empty() &&
      options.is_empty() &&
      !in_explanation &&
      count_blanks(join_parts(stem_parts)) >= 2 &&
      answer_segment_count(answer) < count_blanks(join_parts(stem_parts)) {
      // 多空填空答案逐行续写："答案：北京" 后一行 "上海" 是第二空
      answer = answer + "；" + trimmed
      committed = true
    } else if options.is_empty() && !in_explanation {
      stem_parts.push(trimmed)
      started = true
    } else if in_explanation {
      explanation_parts.push(trimmed)
    } else if answer.is_empty() {
      let last = options.length() - 1
      options[last] = join_parts([options[last], trimmed])
    } else {
      explanation_parts.push(trimmed)
      in_explanation = true
    }
  }
  if committed || (started && !options.is_empty()) {
    questions.push({
      index: questions.length() + 1,
      stem: join_parts(stem_parts),
      options,
      answer: if answer.is_empty() {
        marked_answer
      } else {
        answer
      },
      explanation: join_parts(explanation_parts),
      duplicate_labels,
      conflicting_answers,
    })
  }
  // 解析汇总分发：最后一题解析里含 "1.…2.…" 多题解析时拆回各题
  if !questions.is_empty() {
    let last_q = questions[questions.length() - 1]
    let parts = explanation_summary_parts(last_q.explanation)
    if parts.length() >= 2 &&
      parts[0].0 == 1 &&
      parts.length() <= questions.length() {
      let mut applied = true
      for part in parts {
        if part.0 - 1 >= questions.length() {
          applied = false
        }
      }
      if applied {
        for part in parts {
          let q = questions[part.0 - 1]
          questions[part.0 - 1] = {
            index: q.index,
            stem: q.stem,
            options: q.options,
            answer: q.answer,
            explanation: if q.explanation.is_empty() ||
              part.0 == questions.length() {
              part.1
            } else {
              q.explanation
            },
            duplicate_labels: q.duplicate_labels,
            conflicting_answers: q.conflicting_answers,
          }
        }
      }
    }
  }
  // 题干内嵌答案（（ B ）式）/ 解析结论（故选B）填空缺
  let mut qi = 0
  while qi < questions.length() {
    let q = questions[qi]
    if q.answer.is_empty() {
      let embedded0 = embedded_answer(q.stem)
      let embedded = if embedded0.is_empty() {
        explanation_answer(q.explanation)
      } else {
        embedded0
      }
      if !embedded.is_empty() {
        questions[qi] = {
          index: q.index,
          stem: q.stem,
          options: q.options,
          answer: embedded,
          explanation: q.explanation,
          duplicate_labels: q.duplicate_labels,
          conflicting_answers: q.conflicting_answers,
        }
      }
    }
    qi = qi + 1
  }
  // 应用答案汇总：按题序填空缺，冲突记入 conflicting_answers
  for pair in summary {
    let pos = pair.0 - 1
    if pos >= 0 && pos < questions.length() {
      let q = questions[pos]
      if q.answer.is_empty() {
        questions[pos] = {
          index: q.index,
          stem: q.stem,
          options: q.options,
          answer: pair.1,
          explanation: q.explanation,
          duplicate_labels: q.duplicate_labels,
          conflicting_answers: q.conflicting_answers,
        }
      } else if q.answer != pair.1 {
        questions[pos] = {
          index: q.index,
          stem: q.stem,
          options: q.options,
          answer: q.answer,
          explanation: q.explanation,
          duplicate_labels: q.duplicate_labels,
          conflicting_answers: add_conflict(q.conflicting_answers, pair.1),
        }
      }
    }
  }
  questions
}

///|
/// Markdown 表格行拆单元格："| 1 | 题干 | A |" -> ["1", "题干", "A"]。
/// 转义竖线 \| 是单元格内容的一部分，不作分隔。
fn table_cells(line : String) -> Array[String] {
  let cells : Array[String] = []
  let parts : Array[String] = []
  let mut i = 0
  while i < line.length() {
    if line[i] == '\\' && i + 1 < line.length() && line[i + 1] == '|' {
      parts.push("|")
      i = i + 2
    } else if line[i] == '|' {
      cells.push(trim_ws(parts.join("")))
      parts.clear()
      i = i + 1
    } else {
      parts.push(line[i].to_int().unsafe_to_char().to_string())
      i = i + 1
    }
  }
  cells.push(trim_ws(parts.join("")))
  if !cells.is_empty() && cells[0].is_empty() {
    ignore(cells.remove(0))
  }
  if !cells.is_empty() && cells[cells.length() - 1].is_empty() {
    ignore(cells.pop())
  }
  cells
}

///|
/// 表格元数据列（序号/难度/分值等），不作选项收集。
fn is_table_meta_col(header : String) -> Bool {
  header == "序号" ||
  header == "编号" ||
  header == "题号" ||
  header == "#" ||
  header == "ID" ||
  header == "id" ||
  header == "难度" ||
  header == "分值" ||
  header == "分数" ||
  header == "类型" ||
  header == "题型" ||
  header == "知识点" ||
  header == "来源" ||
  header == "No." ||
  header == "Number" ||
  header == "Difficulty" ||
  header == "Points" ||
  header == "Point" ||
  header == "Score" ||
  header == "Type" ||
  header == "Category" ||
  header == "Topic" ||
  header == "Source"
}

///|
/// 表格分隔行（|---|---|）。
fn is_table_separator(cells : Array[String]) -> Bool {
  if cells.is_empty() {
    return false
  }
  for cell in cells {
    let mut only_dash = !cell.is_empty()
    for c in cell {
      if c != '-' && c != ':' && c != ' ' {
        only_dash = false
      }
    }
    if !only_dash {
      return false
    }
  }
  true
}

///|
/// 识别表格表头，返回 (题干列, 答案列, 解析列)，无题干列返回 (-1,-1,-1)。
fn is_table_recognized_col(header : String) -> Bool {
  header == "题干" ||
  header == "题目" ||
  header == "问题" ||
  header == "试题" ||
  header == "答案" ||
  header == "正确答案" ||
  header == "参考答案" ||
  header == "解析" ||
  header == "详解" ||
  header == "说明" ||
  header == "Question" ||
  header == "Stem" ||
  header == "Problem" ||
  header == "Answer" ||
  header == "Correct Answer" ||
  header == "Key" ||
  header == "Explanation" ||
  header == "Rationale" ||
  header == "Options" ||
  header == "Choices" ||
  header == "选项"
}

///|
fn table_header(cells : Array[String]) -> (Int32, Int32, Int32) {
  let mut stem_col = -1
  let mut answer_col = -1
  let mut exp_col = -1
  let mut i = 0
  while i < cells.length() {
    let cell = cells[i]
    // 重复表头列以先到为准，后到的同名列不作选项收集
    if stem_col < 0 &&
      (
        cell == "题干" ||
        cell == "题目" ||
        cell == "问题" ||
        cell == "试题" ||
        cell == "Question" ||
        cell == "Stem" ||
        cell == "Problem"
      ) {
      stem_col = i
    } else if answer_col < 0 &&
      (
        cell == "答案" ||
        cell == "正确答案" ||
        cell == "参考答案" ||
        cell == "Answer" ||
        cell == "Correct Answer" ||
        cell == "Key"
      ) {
      answer_col = i
    } else if exp_col < 0 &&
      (
        cell == "解析" ||
        cell == "详解" ||
        cell == "说明" ||
        cell == "Explanation" ||
        cell == "Rationale"
      ) {
      exp_col = i
    }
    i = i + 1
  }
  (stem_col, answer_col, exp_col)
}

///|
/// Latin-1 预组合字母分解为小写基字母+组合记号，
/// 使 Café（预组合）与 Cafe+组合重音归一化后相同。
/// 无分解返回空串。
fn decompose_latin(c : Char) -> String {
  let v = c.to_int()
  // 每组：基字母 + 组合记号序列（0300 0301 0302 0303 0308 030A 等）
  let grave = "\u{300}"
  let acute = "\u{301}"
  let circ = "\u{302}"
  let tilde = "\u{303}"
  let umlaut = "\u{308}"
  if v == 0xC6 || v == 0xE6 {
    return "ae"
  }
  if v == 0xDF {
    return "ss"
  }
  if v == 0xD0 || v == 0xF0 {
    return "\u{F0}"
  }
  if v == 0xDE || v == 0xFE {
    return "\u{FE}"
  }
  let lower = if v >= 0xC0 && v <= 0xDE { v + 32 } else { v }
  if lower >= 0xE0 && lower <= 0xE5 {
    return "a" + [grave, acute, circ, tilde, umlaut, "\u{30A}"][lower - 0xE0]
  }
  if lower == 0xE7 {
    return "c\u{327}"
  }
  if lower >= 0xE8 && lower <= 0xEB {
    return "e" + [grave, acute, circ, umlaut][lower - 0xE8]
  }
  if lower >= 0xEC && lower <= 0xEF {
    return "i" + [grave, acute, circ, umlaut][lower - 0xEC]
  }
  if lower == 0xF1 {
    return "n" + tilde
  }
  if lower >= 0xF2 && lower <= 0xF6 {
    return "o" + [grave, acute, circ, tilde, umlaut][lower - 0xF2]
  }
  if lower == 0xF8 {
    return "o\u{338}"
  }
  if lower >= 0xF9 && lower <= 0xFC {
    return "u" + [grave, acute, circ, umlaut][lower - 0xF9]
  }
  if lower == 0xFD {
    return "y" + acute
  }
  if lower == 0xFF {
    return "y" + umlaut
  }
  ""
}

///|
/// 归一化题干用于查重：去 Unicode 空白/不可见字符与常见标点，
/// 全角转半角、大小写统一、Latin 预组合字母分解。
fn normalize_stem(stem : String) -> String {
  let parts : Array[String] = []
  for c in stem {
    let v = c.to_int()
    if is_space_unit((v % 65536).to_uint16()) && v < 65536 {
      continue
    }
    if v == 0xFE0F || v == 0x00AD {
      continue
    }
    if c == '。' ||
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
      c == '"' ||
      c == '\'' ||
      c == '“' ||
      c == '”' {
      // 只去句读标点；负号/分数斜杠/乘号/括号/下划线等数学符号保留，
      // 否则 1 与 -1、(1,2) 与 1,2、x_1 与 x1 会误判重复
      continue
    }
    // 数学符号等价归一：减号/乘号/除号/上标/下标/ vulgar 分数
    let math_norm = match v {
      0x2212 => "-"
      0x00D7 | 0x00B7 | 0x22C5 => "*"
      0x00F7 => "/"
      0x00B2 => "^2"
      0x00B3 => "^3"
      0x2074 => "^4"
      0x207B => "^-"
      0x2081 => "_1"
      0x2082 => "_2"
      0x2083 => "_3"
      0x00BD => "1/2"
      0x2153 => "1/3"
      0x2154 => "2/3"
      0x00BC => "1/4"
      0x00BE => "3/4"
      0x215B => "1/8"
      _ => ""
    }
    if !math_norm.is_empty() {
      parts.push(math_norm)
      continue
    }
    let decomposed = decompose_latin(c)
    if !decomposed.is_empty() {
      parts.push(decomposed)
    } else if c >= 'A' && c <= 'Z' {
      parts.push((v + 32).unsafe_to_char().to_string())
    } else if c >= 'Ａ' && c <= 'Ｚ' {
      parts.push(
        (v - 'Ａ'.to_int() + 'a'.to_int()).unsafe_to_char().to_string(),
      )
    } else if c >= 'ａ' && c <= 'ｚ' {
      parts.push(
        (v - 'ａ'.to_int() + 'a'.to_int()).unsafe_to_char().to_string(),
      )
    } else if c >= '０' && c <= '９' {
      parts.push(
        (v - '０'.to_int() + '0'.to_int()).unsafe_to_char().to_string(),
      )
    } else {
      parts.push(c.to_string())
    }
  }
  parts.join("")
}

///|
/// 题目有效答案：返回 (字母串, 是否文本答案)。
/// 文本答案（对/错/北京/Beijing）若与某选项文本相同、或为判断同义组
/// （对/正确/是/√ 与选项 正确/是 等），映射为对应字母；
/// 无法映射时字母串为空、文本标记为 true（判断/填空题不算缺答案）。
fn effective_answer(q : Question) -> (String, Bool) {
  let raw = trim_ws(q.answer)
  if raw.is_empty() {
    return ("", false)
  }
  let mut has_cjk_or_symbol = false
  let mut has_upper = false
  let mut has_lower = false
  for c in raw {
    if c.to_int() > 127 {
      has_cjk_or_symbol = true
    } else if c >= 'A' && c <= 'Z' {
      has_upper = true
    } else if c >= 'a' && c <= 'z' {
      has_lower = true
    }
  }
  // 纯标点答案（如 "!!!"、"。"）不算文本答案，按缺答案处理；
  // 数字填空（"123"）与 emoji 答案是合法文本答案
  let mut has_content = false
  for c in raw {
    let v = c.to_int()
    if (c >= '0' && c <= '9') ||
      letter_index(c) >= 0 ||
      (
        v >= 0x00C0 &&
        !(v >= 0x2000 && v <= 0x206F) &&
        !(v >= 0x3000 && v <= 0x303F) &&
        !(v >= 0xFF01 && v <= 0xFF0F) &&
        !(v >= 0xFF1A && v <= 0xFF20) &&
        !(v >= 0xFF3B && v <= 0xFF40) &&
        !(v >= 0xFF5B && v <= 0xFF65)
      ) {
      has_content = true
    }
  }
  if !has_content {
    return ("", false)
  }
  // 数字答案指选项序号："答案：2" 且有选项时映射为 B
  // （无选项的填空数字答案仍按文本处理）
  if !q.options.is_empty() {
    let mut all_digits = raw.length() > 0
    for c in raw {
      if c < '0' || c > '9' {
        all_digits = false
      }
    }
    if all_digits {
      let n = parse_int(raw)
      if n >= 1 && n <= q.options.length() {
        return (index_letter(n - 1), false)
      }
    }
    // 单字母罗马答案超出字母选项范围时按罗马值映射：
    // 5 个罗马选项答案 "v" 是第 5 项 E，不是第 22 个字母选项
    if raw.length() == 1 {
      let li = letter_index(raw[0].to_int().unsafe_to_char())
      let rv = roman_value(raw)
      if li >= q.options.length() && rv >= 1 && rv <= q.options.length() {
        return (index_letter(rv - 1), false)
      }
    }
  }
  let is_text = is_judge_word(raw) ||
    has_cjk_or_symbol ||
    (has_upper && has_lower && raw.length() > 2)
  if !is_text {
    let letters = normalize_answer(raw)
    if !letters.is_empty() {
      return (letters, false)
    }
    return ("", true)
  }
  // 文本答案映射到选项
  let positive = [
    "对", "正确", "是", "√", "✓", "True", "true", "TRUE", "Yes", "yes", "YES",
    "T", "Y",
  ]
  let negative = [
    "错", "错误", "否", "×", "✗", "False", "false", "FALSE", "No", "no", "NO",
    "F", "N",
  ]
  let raw_key = normalize_stem(raw)
  let mut i = 0
  while i < q.options.length() {
    let opt = trim_ws(q.options[i])
    if normalize_stem(opt) == raw_key ||
      (positive.contains(raw) && positive.contains(opt)) ||
      (negative.contains(raw) && negative.contains(opt)) {
      return (index_letter(i), true)
    }
    i = i + 1
  }
  ("", true)
}

///|
/// 判断题选项对（对/错、正确/错误、是/否、True/False），
/// 这类题不按 min_options 要求 4 个选项。
fn is_judge_options(options : Array[String]) -> Bool {
  if options.length() != 2 {
    return false
  }
  let a = trim_ws(options[0])
  let b = trim_ws(options[1])
  (a == "对" && b == "错") ||
  (a == "正确" && b == "错误") ||
  (a == "是" && b == "否") ||
  (a == "True" && b == "False") ||
  (a == "true" && b == "false") ||
  (a == "TRUE" && b == "FALSE") ||
  (a == "Yes" && b == "No") ||
  (a == "yes" && b == "no") ||
  (a == "YES" && b == "NO") ||
  (a == "T" && b == "F") ||
  (a == "Y" && b == "N")
}

///|
/// 对题目数组做质检，返回报告。
pub fn check_questions(
  questions : Array[Question],
  options : Options,
) -> Report {
  let issues : Array[Issue] = []
  // 重复题预计算：归一化题干排序后同组标记，O(n log n)，
  // 大题库不再逐题线性扫描已见题干
  let stem_keys : Array[String] = []
  for q in questions {
    stem_keys.push(normalize_stem(q.stem))
  }
  let order : Array[Int32] = []
  for i in 0..<questions.length() {
    order.push(i)
  }
  order.sort_by(fn(a, b) {
    if stem_keys[a] < stem_keys[b] {
      -1
    } else if stem_keys[a] > stem_keys[b] {
      1
    } else {
      a - b
    }
  })
  let duplicate_pos : Array[Bool] = []
  for _ in 0..<questions.length() {
    duplicate_pos.push(false)
  }
  let mut oi = 1
  while oi < order.length() {
    if !stem_keys[order[oi]].is_empty() &&
      stem_keys[order[oi]] == stem_keys[order[oi - 1]] {
      duplicate_pos[order[oi]] = true
    }
    oi = oi + 1
  }
  // min_options 钳制到 0..26，避免负数/超 A-Z 上限的配置误报
  let min_options = if options.min_options < 0 {
    0
  } else if options.min_options > 26 {
    26
  } else {
    options.min_options
  }
  if questions.is_empty() {
    issues.push({
      question_index: 0,
      question_position: 0,
      kind: EmptyQuizBank,
      message: "题库为空，没有解析到任何题目",
    })
  }
  for pos, q in questions {
    if trim_ws(q.stem).is_empty() {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: EmptyStem,
        message: "第 \{q.index} 题题干为空",
      })
    }
    let (answer, is_text_answer) = effective_answer(q)
    // 判断/填空文本答案且无选项、或判断题选项对，不按选择题要求选项数
    let skip_min_options = (q.options.is_empty() && is_text_answer) ||
      is_judge_options(q.options)
    if !skip_min_options && q.options.length() < min_options {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: TooFewOptions,
        message: "第 \{q.index} 题只有 \{q.options.length()} 个选项，少于要求的 \{min_options} 个",
      })
    }
    // 选项重复（忽略空选项，归一化每选项只算一次）
    let option_keys : Array[String] = []
    for opt in q.options {
      option_keys.push(normalize_stem(opt))
    }
    // 排序后查相邻，选项再多也不平方级
    option_keys.sort_by(fn(a, b) {
      if a < b {
        -1
      } else if a > b {
        1
      } else {
        0
      }
    })
    let mut dup_option = false
    for i in 1..<option_keys.length() {
      if !option_keys[i].is_empty() && option_keys[i] == option_keys[i - 1] {
        dup_option = true
      }
    }
    if dup_option {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: DuplicateOption,
        message: "第 \{q.index} 题存在文本相同的选项",
      })
    }
    if answer.is_empty() && !is_text_answer {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: MissingAnswer,
        message: "第 \{q.index} 题没有答案",
      })
    } else if answer.is_empty() && is_text_answer && !q.options.is_empty() {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: AnswerNotInOptions,
        message: "第 \{q.index} 题答案 \{truncate_field(trim_ws(q.answer))} 不在已有选项中",
      })
    } else {
      let checked : Array[Bool] = []
      for _ in 0..<26 {
        checked.push(false)
      }
      for c in answer {
        let ci = c.to_int() - 'A'.to_int()
        if ci >= 0 && ci < 26 {
          if checked[ci] {
            continue
          }
          checked[ci] = true
        }
        let idx = c.to_int() - 'A'.to_int()
        if idx < 0 ||
          idx >= q.options.length() ||
          trim_ws(q.options[idx]).is_empty() {
          issues.push({
            question_index: q.index,
            question_position: pos + 1,
            kind: AnswerNotInOptions,
            message: "第 \{q.index} 题答案 \{c} 不在已有选项中",
          })
        }
      }
    }
    // 空选项（如跳过 B 直接写 C，B 为空）
    let mut has_empty_option = false
    for opt in q.options {
      if trim_ws(opt).is_empty() {
        has_empty_option = true
      }
    }
    if has_empty_option {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: EmptyOption,
        message: "第 \{q.index} 题存在空选项（可能漏写或编号跳号）",
      })
    }
    // 答案字母重复（如 AA）
    let seen_letter : Array[Bool] = []
    for _ in 0..<26 {
      seen_letter.push(false)
    }
    let mut dup_answer = false
    for c in answer {
      let ci = c.to_int() - 'A'.to_int()
      if ci >= 0 && ci < 26 {
        if seen_letter[ci] {
          dup_answer = true
        }
        seen_letter[ci] = true
      }
    }
    if dup_answer {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: DuplicateAnswer,
        message: "第 \{q.index} 题答案 \{truncate_field(answer)} 中有重复字母",
      })
    }
    // 手工构造的 duplicate_labels/conflicting_answers 先归一化：
    // 只保留唯一字母 / 非空且与答案不同的冲突项，纯标点不误报
    let dup_label_parts : Array[String] = []
    for c in q.duplicate_labels {
      let li = letter_index(c)
      if li >= 0 && !dup_label_parts.contains(index_letter(li)) {
        dup_label_parts.push(index_letter(li))
      }
    }
    if !dup_label_parts.is_empty() {
      let dup_labels_text = dup_label_parts.join("")
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: DuplicateOptionLabel,
        message: "第 \{q.index} 题选项字母 \{dup_labels_text} 重复出现",
      })
    }
    let conflict_parts : Array[String] = []
    for part in q.conflicting_answers.split(",") {
      let t = trim_ws(part.to_owned())
      if !t.is_empty() && t != trim_ws(q.answer) && !conflict_parts.contains(t) {
        conflict_parts.push(t)
      }
    }
    if !conflict_parts.is_empty() {
      let conflict_text = truncate_field(conflict_parts.join(","))
      let answer_text = truncate_field(q.answer)
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: ConflictingAnswer,
        message: "第 \{q.index} 题答案 \{answer_text} 与后续答案 \{conflict_text} 冲突",
      })
    }
    // 多空填空：题干空数与答案段数不符（无选项的文本答案题）
    if q.options.is_empty() && is_text_answer && !trim_ws(q.answer).is_empty() {
      let blanks = count_blanks(q.stem)
      if blanks >= 2 && answer_segment_count(q.answer) != blanks {
        issues.push({
          question_index: q.index,
          question_position: pos + 1,
          kind: BlankAnswerMismatch,
          message: "第 \{q.index} 题题干有 \{blanks} 个空，答案只有 \{answer_segment_count(q.answer)} 个",
        })
      }
    }
    if options.require_explanation && trim_ws(q.explanation).is_empty() {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: MissingExplanation,
        message: "第 \{q.index} 题没有解析",
      })
    }
    if duplicate_pos[pos] {
      issues.push({
        question_index: q.index,
        question_position: pos + 1,
        kind: DuplicateQuestion,
        message: "第 \{q.index} 题与前面某题题干重复",
      })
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
  let qc = if report.question_count < 0 { 0 } else { report.question_count }
  let parts : Array[String] = [
    "题库质检报告：共 \{qc} 题，发现 \{report.issues.length()} 个问题\n",
  ]
  if report.issues.is_empty() {
    parts.push("全部通过，没有发现问题。\n")
    return parts.join("")
  }
  for issue in report.issues {
    parts.push(
      "- [\{issue.kind.label()}] \{strip_controls(issue.message)}；建议：\{issue.kind.suggestion()}\n",
    )
  }
  parts.join("")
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
/// answer_counts 下标 0..25 对应答案字母 A..Z（多选每字母各计一次）。
/// 判断/填空文本答案计入 single_choice，能映射到选项时也计入分布。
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
  let counts : Array[Int32] = []
  for _ in 0..<26 {
    counts.push(0)
  }
  for q in questions {
    let (letters, is_text_answer) = effective_answer(q)
    let unique : Array[Char] = []
    let seen_u : Array[Bool] = []
    for _ in 0..<26 {
      seen_u.push(false)
    }
    for c in letters {
      let ci = c.to_int() - 'A'.to_int()
      if ci >= 0 && ci < 26 && !seen_u[ci] {
        seen_u[ci] = true
        unique.push(c)
      }
    }
    if unique.is_empty() && !is_text_answer {
      missing = missing + 1
    } else if unique.length() <= 1 {
      single = single + 1
    } else {
      multiple = multiple + 1
    }
    for c in unique {
      let idx = c.to_int() - 'A'.to_int()
      if idx >= 0 && idx < 26 {
        counts[idx] = counts[idx] + 1
      }
    }
    if !trim_ws(q.explanation).is_empty() {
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
  // 按题目位置计零问题数，O(n + issues)：index 重复时不混淆；
  // 手工报告 position=0（未知）时保守地按 index 匹配全部同号题
  let dirty : Array[Bool] = []
  for _ in 0..<questions.length() {
    dirty.push(false)
  }
  for issue in report.issues {
    if issue.question_position >= 1 &&
      issue.question_position <= questions.length() {
      dirty[issue.question_position - 1] = true
    } else if issue.question_index != 0 {
      // position 未知/越界（手工报告）时按 index 保守匹配
      for pos, q in questions {
        if q.index == issue.question_index {
          dirty[pos] = true
        }
      }
    }
  }
  let mut clean = 0
  for d in dirty {
    if !d {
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
/// JSON 字符串转义（引号、反斜杠、控制字符、DEL 与 U+2028/U+2029，
/// 后两者转义后可安全嵌入 JS 字符串）。无特殊字符时原样返回。
fn json_escape(s : String) -> String {
  let mut needs = false
  for c in s {
    let v = c.to_int()
    if c == '"' ||
      c == '\\' ||
      v < 32 ||
      (v >= 0x7F && v <= 0x9F) ||
      (v >= 0xD800 && v <= 0xDFFF) ||
      v == 0x2028 ||
      v == 0x2029 {
      needs = true
      break
    }
  }
  if !needs {
    return s
  }
  let parts : Array[String] = []
  for c in s {
    let v = c.to_int()
    if c == '"' {
      parts.push("\\\"")
    } else if c == '\\' {
      parts.push("\\\\")
    } else if c == '\n' {
      parts.push("\\n")
    } else if c == '\r' {
      parts.push("\\r")
    } else if c == '\t' {
      parts.push("\\t")
    } else if v < 32 ||
      (v >= 0x7F && v <= 0x9F) ||
      (v >= 0xD800 && v <= 0xDFFF) ||
      v == 0x2028 ||
      v == 0x2029 {
      let hex = "0123456789abcdef"
      parts.push(
        "\\u" +
        hex[v / 4096 % 16].to_int().unsafe_to_char().to_string() +
        hex[v / 256 % 16].to_int().unsafe_to_char().to_string() +
        hex[v / 16 % 16].to_int().unsafe_to_char().to_string() +
        hex[v % 16].to_int().unsafe_to_char().to_string(),
      )
    } else {
      parts.push(c.to_string())
    }
  }
  parts.join("")
}

///|
/// 把质检报告导出为 JSON，方便 CI / 脚本消费：
/// {"question_count":N,"issue_count":M,"issues":[{...}]}
pub fn report_to_json(report : Report) -> String {
  let qc = if report.question_count < 0 { 0 } else { report.question_count }
  let parts : Array[String] = [
    "{\"question_count\":\{qc},\"issue_count\":\{report.issues.length()},\"issues\":[",
  ]
  let mut first = true
  for issue in report.issues {
    if !first {
      parts.push(",")
    }
    first = false
    parts.push(
      "{\"question_index\":\{issue.question_index},\"question_position\":\{issue.question_position},\"kind\":\"\{issue.kind.name()}\",\"label\":\"\{json_escape(issue.kind.label())}\",\"severity\":\"\{issue.kind.severity()}\",\"message\":\"\{json_escape(issue.message)}\",\"suggestion\":\"\{json_escape(issue.kind.suggestion())}\"}",
    )
  }
  parts.push("]}")
  parts.join("")
}

///|
/// 把解析后的题目导出为 JSON 数组，方便导入其他题库系统。
pub fn questions_to_json(questions : Array[Question]) -> String {
  let parts : Array[String] = ["["]
  let mut first_q = true
  for q in questions {
    if !first_q {
      parts.push(",")
    }
    first_q = false
    parts.push(
      "{\"index\":\{q.index},\"stem\":\"\{json_escape(q.stem)}\",\"options\":[",
    )
    let mut first_o = true
    for opt in q.options {
      if !first_o {
        parts.push(",")
      }
      first_o = false
      parts.push("\"\{json_escape(opt)}\"")
    }
    parts.push(
      "],\"answer\":\"\{json_escape(q.answer)}\",\"explanation\":\"\{json_escape(q.explanation)}\",\"duplicate_labels\":\"\{json_escape(q.duplicate_labels)}\",\"conflicting_answers\":\"\{json_escape(q.conflicting_answers)}\"}",
    )
  }
  parts.push("]")
  parts.join("")
}

///|
/// 把统计导出为 JSON。
pub fn stats_to_json(stats : Stats) -> String {
  fn clamp(n : Int32) -> Int32 {
    if n < 0 {
      0
    } else {
      n
    }
  }

  let count_parts : Array[String] = []
  for i in 0..<26 {
    let n = if i < stats.answer_counts.length() {
      clamp(stats.answer_counts[i])
    } else {
      0
    }
    count_parts.push("\{n}")
  }
  let counts = count_parts.join(",")
  "{\"question_count\":\{clamp(stats.question_count)},\"single_choice\":\{clamp(stats.single_choice)},\"multiple_choice\":\{clamp(stats.multiple_choice)},\"missing_answer\":\{clamp(stats.missing_answer)},\"with_explanation\":\{clamp(stats.with_explanation)},\"answer_counts\":[\{counts}],\"error_count\":\{clamp(stats.error_count)},\"warning_count\":\{clamp(stats.warning_count)},\"clean_questions\":\{clamp(stats.clean_questions)}}"
}

///|
/// 把报告渲染为 Markdown 表格，适合贴进 PR / Issue / 验收文档。
pub fn render_markdown(report : Report, stats : Stats) -> String {
  fn clamp(n : Int32) -> Int32 {
    if n < 0 {
      0
    } else {
      n
    }
  }

  let parts : Array[String] = [
    "# 题库质检报告\n\n",
    "- 题目总数：\{clamp(stats.question_count)}（单选 \{clamp(stats.single_choice)}，多选 \{clamp(stats.multiple_choice)}，缺答案 \{clamp(stats.missing_answer)}）\n",
    "- 零问题题目：\{clamp(stats.clean_questions)}，错误 \{clamp(stats.error_count)} 条，警告 \{clamp(stats.warning_count)} 条\n",
    "- 有解析题目：\{clamp(stats.with_explanation)}\n\n",
  ]
  if report.issues.is_empty() {
    parts.push("全部通过，没有发现问题。\n")
    return parts.join("")
  }
  parts.push(
    "| 题号 | 类型 | 严重程度 | 问题 | 修复建议 |\n|---|---|---|---|---|\n",
  )
  for issue in report.issues {
    parts.push(
      "| \{issue.question_index} | \{issue.kind.label()} | \{issue.kind.severity()} | \{md_escape(issue.message)} | \{md_escape(issue.kind.suggestion())} |\n",
    )
  }
  parts.join("")
}

///|
/// 转义 Markdown 表格中的竖线与换行，避免破坏表格结构。
fn md_escape(s : String) -> String {
  let mut needs = false
  for c in s {
    let v = c.to_int()
    if c == '|' ||
      c == '\\' ||
      c == '\n' ||
      c == '\r' ||
      (v < 65536 && is_control_unit(v.to_uint16())) {
      needs = true
      break
    }
  }
  if !needs {
    return s
  }
  let parts : Array[String] = []
  for c in s {
    let v = c.to_int()
    if c == '\\' {
      parts.push("\\\\")
    } else if c == '|' {
      parts.push("\\|")
    } else if c == '\n' || c == '\r' {
      parts.push(" ")
    } else if v < 65536 && is_control_unit(v.to_uint16()) {
      // 控制字符去掉，避免终端转义注入
    } else {
      parts.push(c.to_string())
    }
  }
  parts.join("")
}
