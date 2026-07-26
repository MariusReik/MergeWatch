# ADR-005: Contributor history — integrate, don't rebuild

- **Status:** accepted
- **Date:** 2026-07-21
- **Context:** the single most consequential decision in the project so far.

## Context

The original plan made cross-repository contributor reputation the differentiator: build a
weighted contribution graph from a user's merged pull requests, aggregate across installations,
and use it as a heavily weighted signal. Roughly two weeks of the build.

Sprint 0 research found [Good Egg](https://github.com/2ndSetAI/good-egg) (MIT, Python) already
does exactly this, with a published methodology and a validation study across 5,129 pull requests
in 49 repositories. It ships as a CLI, a GitHub Action, a Python library, and an MCP server.

Two findings from their work matter more than the existence of the tool itself.

**First, they measured which signals actually carry information.** Merge rate is highly
significant (LRT p < 10⁻¹²). Account age is significant but weak (p = 1.2 × 10⁻⁵). Self-
contribution penalties, language multipliers, and diversity adjustments were all investigated and
**dropped as inert**. Text dissimilarity behaved backwards — PR text resembling the project
README correlated with *lower* merge probability.

**Second, and decisively: they have since replaced the graph with something far simpler.** The
current default model, v3 "Diet Egg", uses **all-time merge rate as its sole signal**. The graph
models (v1, v2) are retained as legacy options. The elaborate approach did not earn its
complexity against the simple one.

That second point is the finding. Had we built the graph, we would have spent two weeks
reimplementing something its own authors had already concluded was over-engineered.

## Decision

**MergeWatch does not build a contributor reputation system.**

Contributor history enters the engine as ordinary signals — `merge_rate`, `account_age` — behind
a `ContributorHistoryProvider` interface, so the source is replaceable.

### Implementation: reimplement v3 semantics, credit the research

Good Egg is Python; MergeWatch is TypeScript. The integration options were:

| Option | Assessment |
| --- | --- |
| Shell out to the CLI | Requires Python in the container, subprocess handling, error translation. Heavy for what it returns. |
| Consume the MCP server | Another running service for one number. Disproportionate. |
| Run the GitHub Action alongside | Posts its own PR comment — publicly visible, which conflicts with the maintainer-only decision in `design.md` §4. |
| **Reimplement v3 semantics in TypeScript** | **Chosen.** |

v3 is `merged / (merged + closed)` over a user's all-time pull requests. In TypeScript, against
GraphQL, that is on the order of fifty lines.

This is not a dodge of the "don't rebuild" decision — it is that decision. What we are declining
to build is the *graph*: the bipartite structure, personalised ranking, recency decay, repo
quality weighting, anti-gaming heuristics. That is the two weeks. What we implement is a ratio,
which we would need regardless of provenance.

**We take the finding, not the code.** `docs/methodology.md` must credit Good Egg explicitly for
the validation work that told us the graph was unnecessary. Their research saved this project
roughly two weeks and is the reason `merge_rate` is weighted the way it is.

If a heavier model is ever justified, the interface makes swapping in Good Egg proper — via CLI
or MCP — a contained change.

### Conventions adopted from their design

Three details worth copying outright:

- **`EXISTING_CONTRIBUTOR` short-circuit.** If the author already has merged PRs in *this* repo,
  skip history scoring entirely. Cheap, and prevents the most embarrassing false positive
  available: flagging a known regular.
- **Advisory, not penalty, for new accounts.** Good Egg surfaces accounts under 365 days as an
  advisory that is explicitly informational and does not move the score. This is our
  "missing signal is neutral" principle, already implemented by someone else.
- **`UNKNOWN` as a distinct outcome.** No data is its own state, not a low score. A brand-new
  account and a suspicious one must not look alike in the output.

### What MergeWatch builds instead

The freed effort goes to the behavioural signals in `design.md` §5.1 — `test_tampering`,
`stacked_prs`, `first_interaction`, `velocity` — and to the validation dataset in Sprint 5.

Good Egg's own future-work list names pre-PR activity patterns, issue engagement, and
contribution velocity as things they have **not** done. That is unclaimed ground, and it is where
this project can contribute something that does not already exist.

## Consequences

**Positive.** Sprint 4 shrinks from roughly two weeks to roughly two days. The project stops
competing with a validated model it has no data to beat. Signal weights are informed by someone
else's measurements rather than by intuition.

**Negative.** The project loses its stated differentiator, and the README must be rewritten
accordingly. No claim of a reputation network — the numbers would not support it.

**Risk.** Good Egg is a small project: 50 stars, three contributors. But since we are taking the
methodology rather than a runtime dependency, project abandonment does not affect us. The
interface exists for the reverse case — if they grow into something we want to depend on.

**On the interview value.** Reimplementing a graph walk someone else validated demonstrates
little. Surveying the landscape, finding the overlap, noticing the authors had themselves
abandoned the complex approach, and redirecting effort to unclaimed ground is an engineering
judgement — and a better answer to "tell me about a technical decision you made" than any amount
of graph code would have been.
