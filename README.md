# quiz-doctor

A MoonBit CLI that checks the health of a quiz/question-bank text file and
reports line-numbered issues. It is a small, dependency-free checker for
teachers and course authors who keep questions in plain text.

## Input format

One question per block, blocks separated by a blank line:

```
Q: What is 2 + 2?
A: 3
B: 4
C: 5
D: 6
ANSWER: B

Q: Capital of France?
A: London
B: Paris
ANSWER: B
```

Rules checked:

- Every block needs a `Q:` line with non-empty text (error).
- Every block needs an `ANSWER:` line whose letter (A-D) matches an option
  that exists in the block (error).
- At least two options are required (warning if fewer).
- Duplicate option text inside one block is flagged (warning).
- Unknown lines (not Q:/A:/B:/C:/D:/ANSWER:) are flagged (warning).
- Empty input / no question blocks is an error.

## Usage

```bash
moon run cmd/main -- examples/sample.txt
# or read from stdin:
cat examples/sample.txt | moon run cmd/main
```

Output: one issue per line (`line N: [error|warning] message`), then a
summary `N error(s), M warning(s), K question(s)`. Exit code is 1 when any
error is found, 0 otherwise (warnings do not fail).

## Library API

```moonbit
let report = @quiz_doctor.check(text)   // Report { issues, questions }
println(report.render())                // issues + summary, one per line
if report.has_errors() { /* fail */ }
```

`Issue { line : Int, severity : Severity, message : String }`,
`Severity` is `Error` or `Warning`.

## Development

```bash
moon check
moon test
moon run cmd/main -- examples/sample.txt
```

## License

MIT. See [LICENSE](LICENSE).
