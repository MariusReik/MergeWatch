# Contributing to MergeWatch

Thanks for considering a contribution. This project is small and early, so the process is light.

## Before you open a pull request

- **Open or link an issue first.** It saves you from building something that does not fit the
  direction. For anything non-trivial, a short discussion beats a surprise PR.
- **Keep it focused.** One concern per pull request. A large, sprawling diff is hard to review —
  which is, after all, the problem this project exists to help with.
- **Tests, please.** Signals are pure functions; each should be unit-tested, including the
  boring cases (no data, cold start, the legitimate high-volume contributor who must _not_ be
  flagged).

## AI-assisted contributions

We are, self-evidently, aware of the irony. AI-assisted contributions are welcome — this project
is not anti-AI, it is anti-slop. The bar is the same as for any other contribution: you
understand what you are submitting, it addresses a real issue, and you can respond to review.

Please do not open pull requests you have not read yourself. If a maintainer asks a question
about your change, "the model wrote it" is not an answer.

## Local setup

```bash
npm install
npm run lint && npm run typecheck && npm test
```

Node 22+ (`.nvmrc`).

## Found a false positive?

If MergeWatch ever flags a legitimate contribution, that is the most important bug we can
receive — false positives are the one failure this tool cannot afford. Please use the
**False positive report** issue template. It is not noise; it is the point.
