# quiz-doctor — 题库质检工具（MoonBit）

[![check](https://github.com/z15716792879-cell/quiz-doctor/actions/workflows/stable_check.yml/badge.svg)](https://github.com/z15716792879-cell/quiz-doctor/actions/workflows/stable_check.yml)

解析纯文本题库，自动检出空题库、缺答案、选项不足、重复题、
答案不在选项、空题干、解析缺失、选项重复、空选项、答案字母重复、
选项字母重复、答案冲突、填空答案个数不符等问题，输出中文报告与逐条修复建议，并提供统计、JSON 与
Markdown 导出。纯函数、零第三方依赖，可嵌入 CLI、Web（Wasm）与 CI。

> A dependency-free MoonBit library that lints plain-text quiz /
> question-bank files (missing answers, duplicate questions, too few
> options, …) and renders Chinese reports, stats, JSON and Markdown.

## 为什么做这个 / 与现有库的区别

立项时（2026-12-24）在 mooncakes.io 搜索 `quiz`、`question bank`、
`flashcard` 均无相关模块，MoonBit 生态里题库/教育类工具是空白领域。本项目为原创实现，不复用、
不移植任何现有字幕、文本处理库；解析器与质检规则均为从零设计，
面向教师、教资/公务员备考资料整理者、在线教育题库运营的真实痛点：
题库导入系统前先自查，避免缺答案、重复题流入学员端。

## 安装

```bash
moon add z15716792879-cell/quiz-doctor
```

## 输入格式

```text
1. 中国的首都是哪里？
A. 上海
B. 北京
C. 广州
D. 深圳
答案：B
解析：北京是中国的首都。
```

容错处理：

- BOM、CRLF 与旧 Mac 单独 `\r` 换行、控制字符/终端转义清理、Markdown 标记（`###` 标题、`-` 列表、`>` 引用、加粗/斜体/
  代码/删除线/链接）、HTML 实体（`&amp;`、`&lt;`、`&quot;`、`&#65;` 等）、
  Unicode 空白（NBSP、全角空格、零宽空格）
- 题号 `1.` `1、` `1)` `1：` `(1)` `【1】` `Q1.` `Question 1:` `No.1` `#1` `第1题：` `第一题` `一、题干` `①` 圈号 `１．` 全角数字
  （`一、单选题`、`Part I:`、`Section A` 这类章节标题不算题目）；Aiken 无题号题干、Moodle GIFT 单行题（`::标题:: 题干 {~错 =对}`、`{TRUE}`）
- 选项分隔符 `.` `、` `:` `：` `)`、括号式 `(A)` `【A】`、空格分隔，
  字母 A–Z、大小写与全角（`a.` `Ｂ.`）；同行多选项
  `A. 甲 B. 乙 C. 丙 D. 丁` 与题干内嵌选项均可拆；
  罗马数字选项 `i. 甲 ii. 乙 iii. 丙 iv. 丁`（含大写/括号/Unicode Ⅰ-Ⅳ、同行内嵌）
  按序映射 A/B/C/D，罗马答案 `答案：ii`、数字答案 `答案：2` 同步映射，
  材料枚举 i/ii/iii 与 (i)(ii) 子题不误拆为选项
- 数学公式题：LaTeX 行内/行间 `$x^2$`、`$$…$$`、`\(…\)`、上标/分数/根号选项，
  查重保留负号/斜杠/括号等数学符号（1 与 -1、(1,2) 与 1,2 不误判重复），
  ½ 与 1/2、x² 与 x^2 等价判重；`答案：$B$` 可识别
- 图片题：Markdown 图片 `![图](1.png)`、HTML `<img>`、`【图片】` 占位
  在题干/选项中保留文件名区分不同图（同文案不同图不误判重复），
  图片答案 `答案：![B图](b.png)` 提取字母
- 多空填空：`____`/`（ ）` 多空，编号答案 `(1)H2O (2)CO2`、`空1：北京；空2：上海`、
  `①北京 ②上海` 与逐行续写答案均可解析；空数与答案段数不符报
  `blank-answer-mismatch`
- 多选答案 `答案：AB`、`答案：a c d` 空格分隔、`Answer: A, B`、`Answers: A and C`，以及 `答案是B`、`答案为B`、`【答案】B`、
  `正确答案：B`、`参考答案：B`、`故选：B`、`Answer: B`、`Correct answer: B`、`The answer is Option B`、`ANSWER: B`（Aiken）；
  解析前缀 `【解析】`、`答案解析：`、`【详解】`、`Explanation:`、`Rationale:`；`Solution: B. …` 答案解析合一
- 判断/填空文本答案 `答案：对`、`答案：北京`、`Answer: True/Yes/T/F` 不误报缺答案/选项不足，
  与选项文本相同或判断同义（对/正确/是/√、True/Yes/T）时映射到对应选项；Yes/No、T/F 选项对不按 4 选项要求
- 文末答案汇总 `参考答案：1.B 2.C`、`答案：1.B 2.C`、`Answer Key: 1.B 2-D`、`Answers:` 标题逐行、`【参考答案】` 标题/同行、汇总段逐行、压缩式 `1-3：BAC`；解析汇总 `解析：1.…2.…` 分发回各题；无答案行时从解析结论（故选B/因此选C/答案为D）提取
  按题序填答案；与题内答案冲突报 `conflicting-answer`（重复汇总去重；
  超大/带符号/倒序等畸形汇总不误填、不冒充文本答案）
- 题干内嵌答案 `首都是（ B ）？`；`✓ B. …`/`B. … *` 标记正确答案；Markdown 表格题库
  （中英文表头 Question/Stem/Answer/Explanation，答案列可在选项列前，`Options` 列以 `;` 分隔，转义竖线 `\|`、
  序号/难度等元数据列可识别，重复表头以先到为准，
  题干中未转义竖线拆出的多余单元格并回题干）可直接解析；代码围栏 ``` 内代码行原样并入题干不拆题，无围栏编号代码行同理；英文多行题干/解析拼接补空格不粘词
- 题干、选项、解析均可多行续写（小数/年份续行、解析中枚举的
  选项行与编号行不误拆题）；选项乱序到达时按字母归位，
  同一字母重复出现会报 `duplicate-option-label` 且不覆盖先到的一行
- 首道题号前的标题/说明不生成幻影题；章节标题（含 `Ⅰ、单选题` 罗马数字、`Part I`/`Section A`）及其后说明跳过；阅读材料/Passage/母题材料并入下一题题干，小题 `(1)(2)` 不产生幻影母题

完整示例题库见 [`examples/sample.txt`](examples/sample.txt)。

## 质检规则（13 条）

| 规则 | 说明 | 严重程度 |
|---|---|---|
| `empty-quiz-bank` | 题库为空/未解析到任何题目 | error |
| `empty-stem` | 题干为空 | error |
| `too-few-options` | 选项少于要求（默认 4，判断题可设 2） | error |
| `missing-answer` | 没有答案行 | error |
| `answer-not-in-options` | 答案字母超出已有选项或指向空选项 | error |
| `duplicate-question` | 题干归一化（去标点/空白/大小写）后与前面题目重复 | error |
| `duplicate-option` | 同题选项归一化后文本相同 | error |
| `missing-explanation` | 没有解析（可关闭） | warning |
| `empty-option` | 选项为空/编号跳号（如漏写 B） | error |
| `duplicate-answer` | 答案字母重复（如 AA） | error |
| `duplicate-option-label` | 选项字母重复（如两个 A） | error |
| `conflicting-answer` | 同一题多个不同答案（含与答案汇总冲突） | error |
| `blank-answer-mismatch` | 多空填空题干空数与答案个数不符 | error |

## 使用

```bash
moon run cmd/main   # 内嵌示例：质检并输出中文报告 + Markdown + JSON
moon test           # 运行全部测试（92 个）
```

示例输出（节选）：

```text
题库质检报告：共 3 题，发现 4 个问题
- [选项不足] 第 2 题只有 2 个选项，少于要求的 4 个；建议：…
- [答案不在选项中] 第 2 题答案 C 不在已有选项中；建议：…
- [解析缺失] 第 2 题没有解析；建议：…
- [重复题] 第 3 题与前面某题题干重复；建议：…
```

## 库 API

| 函数 | 说明 |
|---|---|
| `parse_quiz(content)` | 解析题库文本为 `Array[Question]` |
| `check_questions(questions, options)` | 对题目数组质检，返回 `Report` |
| `check_quiz(content, options)` | 一步到位：解析 + 质检 |
| `default_options()` | 默认选项：至少 4 个选项、要求解析 |
| `render_report(report)` | 中文文本报告，每条问题附修复建议 |
| `render_markdown(report, stats)` | Markdown 报告，适合贴进 PR/验收文档 |
| `compute_stats(questions, report)` | 单选/多选/缺答案（三者之和=总题数）、A–Z 答案分布（判断/填空文本答案计入单选，超出选项的错误字母也计入便于发现）、解析覆盖、error/warning、零问题题目数（按位置计，序号重复不混淆） |
| `report_to_json(report)` | 报告 JSON（含 `question_position` 位置字段），供 CI 脚本消费 |
| `questions_to_json(questions)` | 题目 JSON 数组，供导入其他题库系统 |
| `stats_to_json(stats)` | 统计 JSON |
| `Report::has_errors()` / `error_count()` / `warning_count()` | CI 拦截判断与计数 |
| `IssueKind::name()` / `label()` / `severity()` / `suggestion()` | 规则英文标识、中文名、严重程度、修复建议 |

在你的包的 `moon.pkg` 中导入（别名即 `@quiz-doctor`）：

```text
import {
  "z15716792879-cell/quiz-doctor",
}
```

```moonbit nocheck
let questions = @quiz-doctor.parse_quiz(content)
let report = @quiz-doctor.check_questions(questions, @quiz-doctor.default_options())
if report.has_errors() {
  // CI 中拦截导入，并把 Markdown 报告贴到 PR
  println(@quiz-doctor.render_markdown(report, @quiz-doctor.compute_stats(questions, report)))
}
println(@quiz-doctor.report_to_json(report))
```

大题库与畸形输入均线性扩展（查重/选项查重排序预计算、
报告/JSON 拼接不平方增长，超长答案/括号行/引用前缀不平方级）；
宿主程序读入文件文本后调用同一组 API 即可处理真实题库；
`cmd/main` 是可直接运行的完整示例。

## 开发

```bash
moon check --deny-warn
moon fmt
moon test
moon run cmd/main
```

CI 在 ubuntu / macos / windows 三系统上跑 check、format diff 与
debug/release 测试。版本变更见 [CHANGELOG.md](CHANGELOG.md)。

## License

MIT，见 [LICENSE](LICENSE)。
