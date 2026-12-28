# Changelog

## 0.2.0 (2026-12-28)
- 新增规则 empty-option（空选项/编号跳号）、duplicate-answer（答案字母重复），共 9 条规则
- 新增严重程度分级 IssueKind::severity（warning/error）
- 新增 compute_stats：单选/多选/缺答案、A-H 答案分布、解析覆盖、零问题题目数
- 新增 JSON 导出 report_to_json / questions_to_json / stats_to_json
- 新增 Markdown 报告 render_markdown
- 测试 16 -> 23

## 0.1.0 (2026-12-24)
- 首版：解析纯文本题库，7 条质检规则，中文报告与修复建议
