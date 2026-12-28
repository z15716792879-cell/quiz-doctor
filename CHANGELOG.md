# Changelog

## 0.7.0 (2026-12-28)
- 对抗性输入修正：答案汇总超大题号溢出回绕（4294967297 绕回第 1 题）、带符号题号（-1/+1）误填、畸形汇总（1-999999999：AAAA、倒序 3-1：ABC）冒充文本答案，现均不误填；重复汇总冲突去重且最多保留 8 条
- 畸形表格：重复表头列以先到为准不再冒充选项；行比表头长时多余单元格（题干未转义竖线）并回题干保持答案/解析对齐，不再冒充额外选项
- 控制字符：解析时清理 NUL/ESC/DEL/C1 等控制字符与终端转义；JSON 另转义孤立代理与 C1 控制符；Markdown 转义反斜杠+竖线并去掉控制字符；报告消息超长字段截断
- API 误用归一化：手工 duplicate_labels 只保留唯一字母、conflicting_answers 过滤纯标点/与答案相同项，纯标点不再误报；stats_to_json/render 负数钳制、answer_counts 补齐/截断为 26 格；统计 position 越界时按 index 保守匹配
- 性能对抗：超长答案（5 万字母）20s、2 万选项查重 8s、2 万个 `[` 链接扫描、2 万层引用/列表前缀均平方级，现全部线性（同批样本合计约 35s -> 1s 内）
- 测试 63 -> 72

## 0.6.0 (2026-12-28)
- 性能：大题库不再平方级——查重排序预计算 O(n log n)、clean_questions 按位置 O(n+issues)、报告/Markdown/JSON 与归一化/转义改 parts 拼接、实体/标记清理快速路径；2 万题全流程（解析+质检+统计+JSON+坏题库 Markdown/JSON）约 105s -> 约 2s，10 万题约 9s
- Issue 新增 question_position 字段（题目位置，序号重复时统计不混淆），report_to_json 同步输出（破坏性变更，手工构造 Issue 需补字段）
- Unicode：NBSP/零宽空格/BOM 等空白统一修剪与查重归一化；Latin 预组合字母分解（Café 与 Cafe+组合重音判重）；emoji 文本答案映射选项；JSON 转义 DEL 与 U+2028/U+2029
- 解析修正：乱序选项（B/A/D/C、C/A/B/D）按字母归位不再误判题干续行；缺答案题后接判断题不再被解析枚举吞题；只有答案汇总不再造幻影题
- 解析增强：HTML 实体全解码（&amp;/&lt;/&quot;/数字实体，单趟不二次解码）、Markdown 斜体/代码/删除线/链接清理、表格答案列在选项前、转义竖线 \|、序号/难度等元数据列
- 质检修正：纯标点答案（!!!）按缺答案（数字填空 123 仍合法）；只有 Unicode 空白的题干/选项/解析按空处理
- 测试 52 -> 63

## 0.5.0 (2026-12-28)
- 新增规则 conflicting-answer：同一题多个不同答案不再静默覆盖（共 12 条）；Question 新增 conflicting_answers 字段，questions_to_json 同步输出（破坏性变更，手工构造 Question 需补字段）
- 解析增强：同行多选项/题干内嵌选项、Markdown 标记与表格题库、HTML 实体、全角空格、Q/【】/中文编号题号、【A】括号选项、空格分隔选项、故选/详解/Answer/Explanation 前缀、I-Z 选项（answer_counts 扩为 A-Z 26 格）
- 判断/填空文本答案（对/错/√/北京/Beijing）不再误报缺答案与选项不足，能映射选项文本/判断同义组时计入答案分布；文本答案不在选项时报 answer-not-in-options
- 文末答案汇总（参考答案：1.B 2.C、汇总段、压缩式 1-3：BAC）按题序填答案，冲突报 conflicting-answer；题干内嵌答案（（ B ）式）自动提取
- 解析修正：解析中枚举选项行/编号行不误拆题、章节标题在无答案时不污染上一题、答案在选项前可解析、多段解析拼接保留、年份续行不拆题、C. 语言式题干续行不误判选项
- 测试 40 -> 52

## 0.4.0 (2026-12-28)
- 新增规则 duplicate-option-label：选项字母重复（如两个 A）不再静默覆盖（共 11 条）；Question 新增 duplicate_labels 字段，questions_to_json 同步输出
- 解析修正：首题前标题/说明不生成幻影题；章节标题不污染上一题解析；小数续行（3.14）不误拆题
- 解析增强：中文题号（第一题）、括号题号 (1)、括号选项 (A)、正确答案/参考答案/答案解析前缀
- 质检/统计统一归一化答案（手工构造的小写/带空格答案也正确）；min_options 钳制 0..8；clean_questions 按位置计不被重复 index 高估
- 查重归一化扩展全角字母数字与更多标点
- README 修正外部导入别名为 @quiz-doctor 并补 moon.pkg 导入示例（旧版 @quiz_doctor 无法编译）
- 测试 31 -> 40

## 0.3.0 (2026-12-28)
- 新增规则 empty-quiz-bank：空题库报 error，不再误报「全部通过」（共 10 条规则）
- 解析增强：第N题题号、小写/全角选项字母、全角答案字母、选项与解析多行续写
- 解析修正：「解析几何」等以「解析」开头的题干不再被误判为解析行
- 查重归一化扩展（更多标点/全角空格/大小写），选项重复同样归一化比较
- 统计修正：重复答案字母按单选计、答案分布去重、clean_questions 不为负
- 新增 Report::has_errors / error_count / warning_count，方便 CI 拦截
- JSON 控制字符转义为 \u00XX；Markdown 表格转义竖线
- README 重写（安装/API 表/示例输出），README.md 与 README.mbt.md 同步
- 测试 23 -> 31

## 0.2.0 (2026-12-28)
- 新增规则 empty-option（空选项/编号跳号）、duplicate-answer（答案字母重复），共 9 条规则
- 新增严重程度分级 IssueKind::severity（warning/error）
- 新增 compute_stats：单选/多选/缺答案、A-H 答案分布、解析覆盖、零问题题目数
- 新增 JSON 导出 report_to_json / questions_to_json / stats_to_json
- 新增 Markdown 报告 render_markdown
- 测试 16 -> 23

## 0.1.0 (2026-12-24)
- 首版：解析纯文本题库，7 条质检规则，中文报告与修复建议
