///|
/// quiz-doctor CLI 示例：对内嵌的示例题库做质检并输出中文报告。
/// 运行：moon run cmd/main
/// 核心逻辑在库包中（parse_quiz / check_quiz / render_report），
/// 宿主程序读入文件文本后调用同一组 API 即可处理真实题库。
fn main {
  let sample = "1. 中国的首都是哪里？\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：北京是中国的首都。\n\n2. 下面哪项是偶数？\nA. 1\nB. 3\n答案：C\n\n3. 中国的首都是哪里\nA. 上海\nB. 北京\nC. 广州\nD. 深圳\n答案：B\n解析：同第一题。\n"
  println("=== 输入题库 ===")
  println(sample)
  let report = @lib.check_quiz(sample, @lib.default_options())
  println("=== 质检报告 ===")
  println(@lib.render_report(report))
  let questions = @lib.parse_quiz(sample)
  let stats = @lib.compute_stats(questions, report)
  println("=== Markdown 报告 ===")
  println(@lib.render_markdown(report, stats))
  println("=== JSON 导出（供 CI 消费）===")
  println(@lib.report_to_json(report))
  println(@lib.stats_to_json(stats))
}
