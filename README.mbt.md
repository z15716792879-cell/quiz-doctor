# quiz-doctor — 题库质检工具（MoonBit）

解析纯文本题库，自动检出缺答案、选项不足、重复题、答案不在选项、
空题干、解析缺失、选项重复等问题，输出中文报告和逐条修复建议。

## 为什么做这个 / 与现有库的区别

在 mooncakes.io 搜索 `quiz`、`question bank`、`flashcard` 均无相关模块，
MoonBit 生态里题库/教育类工具是空白领域。本项目为原创实现，不复用、
不移植任何现有字幕、文本处理库；解析器与质检规则均为从零设计，
面向教师、教资/公务员备考资料整理者、在线教育题库运营的真实痛点：
题库导入系统前先自查，避免缺答案、重复题流入学员端。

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

容错：BOM、CRLF、题号分隔符 `.` `、` `)`、选项分隔符 `.` `、` `:` `：`、
多选答案 `答案：AB`、题干多行续写、【答案】【解析】写法。

## 质检规则

| 规则 | 说明 |
|---|---|
| empty-stem | 题干为空 |
| too-few-options | 选项少于要求（默认 4，判断题可设 2） |
| missing-answer | 没有答案行 |
| answer-not-in-options | 答案字母超出已有选项 |
| duplicate-question | 题干归一化后与前面题目重复 |
| duplicate-option | 同题选项文本相同 |
| missing-explanation | 没有解析（可关闭） |

## 使用

```bash
moon run cmd/main   # 内嵌示例：质检并输出中文报告
moon test           # 运行全部测试
```

库 API：`parse_quiz` / `check_questions` / `check_quiz` /
`render_report` / `default_options`，纯函数、零第三方依赖，
宿主读入文件文本后调用即可，可嵌入 CLI、Web（Wasm）与 CI。

示例题库见 `examples/sample.txt`。

## License

MIT
