# Changelog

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
