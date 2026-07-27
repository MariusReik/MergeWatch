# MergeWatch

**Behavioural triage signals for GitHub pull requests.**
Not an AI detector. Not a gate. A fast, explainable read on _what happened around a
pull request_, so a maintainer can decide what to look at first.

![CI](https://github.com/MariusReik/MergeWatch/actions/workflows/ci.yml/badge.svg)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)

> **Status:** early development (Sprint 0 — foundation). Not yet usable. The design is
> settled; the code is just beginning.

## The problem

Generating a plausible pull request now takes seconds. Reviewing one still takes the same
thirty minutes. AI agents opened roughly 17 million pull requests per month on GitHub as of
March 2026, up from about 4 million six months earlier. The damage lands in review time: a
low-quality PR only has to _look_ credible to cost a maintainer an hour.

The blunt responses — restrict PRs to collaborators, disable them, go invitation-only — also
shut out the first-time contributor acting in good faith. MergeWatch aims at a narrower
intervention.

## What it does

On each incoming pull request, MergeWatch evaluates deterministic behavioural signals — did the
PR weaken existing tests, how many unanswered PRs does this author already have open here, how
large is the diff relative to the author's history in this repo — and surfaces a triage summary
**to the maintainer only**.

What it deliberately is **not**:

- **Not an AI detector.** It never claims to know how code was written. Reliable AI detection
  is not possible, and AI-assisted code from a careful contributor is legitimate.
- **Not a content reviewer.** It does not judge whether the code is correct.
- **Not a reputation system.** It consumes contributor history (via
  [Good Egg](https://github.com/2ndSetAI/good-egg)) but does not build one.
- **Not a gate.** It blocks nothing unless a maintainer explicitly opts in.

## Why not AI detection?

Because it does not work, and trying does harm. Any detector good enough to identify AI is a
training target for evading it, and every false positive lands on a real person — usually a
newcomer. MergeWatch reports observable facts about a pull request and leaves the judgement to a
human. False positives are treated as the cardinal sin; a missing signal is neutral, never
negative.

## Documentation

- [`docs/design.md`](./docs/design.md) — what MergeWatch does and why
- [`docs/research-notes.md`](./docs/research-notes.md) — the research the design rests on
- [`docs/adr/`](./docs/adr/) — architecture decision records

## Development

```bash
npm install
npm run lint       # ESLint
npm run typecheck  # tsc --noEmit
npm test           # Vitest
npm run build      # tsc
```

Node 22+ (see `.nvmrc`).

## License

[MIT](./LICENSE) © 2026 Marius Reikerås
