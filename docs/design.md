# MergeWatch — Design

> Status: draft, pre-implementation. This document is the source of truth for *what* MergeWatch
> does and *why*. Implementation decisions live in [`docs/adr/`](./adr/).
> Last revised: 2026-07-21, after the Sprint 0 research pass.

---

## 1. The problem

Generating a plausible pull request now takes seconds. Reviewing one still takes the same
thirty minutes it always did. AI agents opened roughly 17 million pull requests per month on
GitHub as of March 2026, up from about 4 million six months earlier.

The damage is not in what gets merged. It is in review time. A low-quality pull request only
has to *look* credible to cost a maintainer an hour.

The responses available today are blunt. Maintainers can restrict pull requests to
collaborators, disable them entirely, or move to invitation-only contribution. These work, and
they also close the door on the first-time contributor acting in good faith — the exact person
open source depends on.

MergeWatch is an attempt at a narrower intervention: give the maintainer a fast, explainable
signal about **what happened around a pull request**, so they can decide what to look at first.

## 2. What MergeWatch is

A GitHub App that evaluates each incoming pull request against deterministic behavioural
signals and surfaces a triage summary to the maintainer.

**Explicitly, it is not:**

- **Not an AI detector.** It never claims to know how the code was written. AI-assisted code
  from a conscientious contributor is legitimate, and any detector reliable enough to work
  would be a training target for evading it.
- **Not a content reviewer.** It does not assess whether the code is correct or good. Tools
  like [PR Triage](https://github.com/Elifterminal/pr-triage) do that with LLMs; MergeWatch
  does not compete there.
- **Not a contributor reputation system.** It consumes one, but it does not build one.
  See §7.
- **Not a gate.** It does not block, close, or reject anything unless a maintainer explicitly
  opts in.

The scope is deliberately one layer: *signals about the circumstances of a pull request*.
Everything above and below that layer is someone else's job.

## 3. Design principles

**1. False positives are the cardinal sin.**
Flagging a genuine newcomer as suspicious destroys trust in the tool immediately, and does real
harm to a person. Every design tradeoff resolves in favour of avoiding this. Missing a bad pull
request costs a maintainer some time. Insulting a good contributor costs them a contributor.

**2. A missing signal is neutral, never negative.**
No history is not evidence of bad faith. Cold start must be explicitly neutral. Only active
negative patterns move the score down.

**3. Deterministic first.**
Behavioural signals are explainable, cheap, and stable. Every signal must be able to state
plainly why it fired.

**4. The tool informs; it does not judge.**
Output goes to the maintainer as input to a human decision. Automatic actions are opt-in
configuration, never default.

**5. Public data only.**
Nothing beyond what the GitHub API exposes. No scraping, no data behind authentication.

**6. Explainability is not optional.**
Every score shows which signals contributed and why. A score with no explanation is a score
nobody should act on.

## 4. Who sees the assessment

**Default: the maintainer only.**

This is a deliberate departure from the obvious design. The natural implementation is a GitHub
check run on the pull request — but on a public repository, a check run is visible to everyone,
including the contributor being assessed.

During research, a maintainer made the argument that settled this:

> A disclaimer will do nothing, because the person knows the project chose to act
> impersonally, without knowledge. An appeal button will not help either, because people have a
> natural aversion to challenging authority — especially a first-time contributor who already
> feels slighted.

If that is right — and it is at least plausible — then a visible "grade" on someone's first
contribution causes harm that no amount of careful wording undoes. Making the assessment
maintainer-only removes that failure mode entirely rather than trying to soften it.

**Consequence:** the assessment cannot be delivered through the repository, because anything
posted to a public repository is public. It needs an out-of-band surface. This shapes the build
order — see §10.

**Configurable, but off by default.** A repository may opt into a public check run. Some
maintainers will want the transparency, and some will want the deterrent effect. That is their
call to make, not ours to make for them.

## 5. Signals

Each signal is a pure function over a prefetched context. Signals never make their own network
calls — all fetching happens once, in context construction, so the API budget is knowable and
enforceable.

```ts
type Confidence = 'high' | 'medium' | 'low' | 'unavailable';

interface SignalResult {
  id: string;
  value: unknown;        // raw observation, stored for re-scoring
  contribution: number;  // normalised, negative = concerning
  confidence: Confidence;
  explanation: string;   // human-readable, shown verbatim
}
```

A signal that cannot compute returns `confidence: 'unavailable'` and `contribution: 0`.
It never guesses.

### 5.1 Behavioural signals — the core of the project

These describe what happened around the pull request. As far as we can tell, nobody has built
or validated these, which is why they are where MergeWatch spends its effort.

| Signal | Description | Notes |
|---|---|---|
| `test_tampering` | Does the PR weaken or delete existing tests to make them pass? | **Highest priority.** Nearly unambiguous — unlike most signals here, there is rarely an innocent explanation. Distinguishes added (positive), modified (worth a look), and deleted (concerning) tests. Legitimate exception: the PR also changes the code the test covers. |
| `stacked_prs` | Open, unanswered pull requests from the same author in *this* repository | Cheap, no Search API. From a maintainer: *"If you open your 5th PR and there aren't even comments on your other 4, it's a near certainty that something is wrong."* |
| `first_interaction` | Has the author ever commented or opened an issue here before? | High false-positive risk. Weighted **only** in combination with diff size — never alone. A small, tidy first contribution must never reach the top tier of concern. |
| `velocity` | Time from fork or first interaction to PR opened, relative to diff size | Weaker than it looks. Fork timestamps are unreliable — people fork months ahead, and same-repo branch PRs have no fork at all. Returns `unavailable` rather than guessing. |
| `shotgun` | Pull requests from the same author across unrelated repositories in 24h | Expensive (Search API). Must not penalise legitimate high-volume work: dependency bumps, typo fixes, translations. |
| `diff_shape` | Diff proportions — docs vs. code, size, unrelated files touched | **Treat as an unvalidated hypothesis.** Good Egg's study found PR text resembling the project README correlated with *lower* merge probability — the opposite of intuition. Our instincts about what "looks wrong" may be systematically inverted. Measure before trusting. |

### 5.2 Contributor history — consumed, not built

| Signal | Source |
|---|---|
| `merge_history` | Good Egg graph score |
| `merge_rate` | Good Egg |
| `account_age` | Good Egg |

See §7.

`profile_signal` (empty profile, no own repositories) was **dropped**. It correlates with
employer and personality more than with quality, it targets precisely the group principle 1
exists to protect, and equivalent features were found redundant in Good Egg's validation study.

### 5.3 Convention signals — low weight, expected to become obsolete

| Signal | Description |
|---|---|
| `issue_linkage` | Does the PR reference an open issue in this repo? Also checks the issue predates the PR by a margin, since otherwise the link is trivially gamed. |
| `template_compliance` | Is the PR template filled in, where one exists? |
| `ci_status` | Do checks fail? Distinguishes failing, still running, and none configured. Excludes our own check run. |

GitHub has publicly stated it is exploring criteria-based gating — requiring a linked issue
before a PR can be opened, and validating pull requests against a project's `CONTRIBUTING.md`.
These three signals will likely become platform features. They are implemented because they are
cheap, and weighted low because they are borrowed time.

## 6. Scoring

Signals aggregate into a score, and the score maps to one of three tiers:
**trusted**, **review with care**, **needs a closer look**.

- Weights live in configuration, never in code
- `engine_version` is recorded with every evaluation
- Raw signal values are persisted so scoring can be re-run when weights change, without new
  API calls
- Low-confidence signals are automatically down-weighted
- Missing signals never lower a score

### A known limitation of v1

The v1 engine is a weighted sum, which assumes signals are independent. They are not.

Good Egg's regression found that merge rate carries a *negative* coefficient once the graph
score is included — not because a high merge rate is bad, but because contributors who work
broadly across many projects attempt more ambitious pull requests and have naturally lower merge
rates. Conditional on an already-strong graph score, a very high merge rate is weak evidence of
*narrower* scope.

A weighted sum cannot express that. v1 ships with it anyway, because a simple, explainable model
is worth more than a subtle one nobody can reason about — but the limitation is documented
rather than hidden, and the persisted raw signals mean a better model can be fitted later
against real data.

### Expected accuracy

Good Egg's graph score achieves AUC 0.647 as a standalone predictor of whether a pull request
gets merged. Their own framing is worth repeating:

> Moderate, but appropriate. A score with AUC 0.95 would mean code review is a formality.

MergeWatch should be expected to sort a queue somewhat better than random. That is enough to
save time. It is not enough to make decisions on, and the tool should never imply otherwise.

## 7. Contributor history: why we integrate rather than build

The original plan was to build cross-repository contributor reputation as the project's
differentiator. Research found that [Good Egg](https://github.com/2ndSetAI/good-egg) (MIT)
already does this, with a published methodology and a validation study across 5,129 pull
requests in 49 repositories. It ships as a library, a GitHub Action, and an MCP server.

Reimplementing a graph-walk someone else has already validated would produce a worse version of
an existing thing, and would consume the majority of the project's remaining effort.

So MergeWatch consumes it. Contributor history enters the engine as a signal like any other,
behind an interface, so the source can be swapped.

There is a second reason this is the right call. A cross-installation reputation network only
has value at scale, and MergeWatch will not have that scale. Claiming a network effect that the
numbers do not support is the fastest way to lose credibility — in a README or in an interview.

**What is genuinely unbuilt** is the behavioural layer in §5.1. Good Egg's own future-work list
names pre-PR activity patterns, issue engagement, and contribution velocity as things they have
not done. That is the gap MergeWatch fills.

## 8. Language and wording

The wording is part of the design, not a finishing touch.

**Never:**
- Any claim about how code was produced — "AI-generated", "AI slop"
- "Reputation", "trust level", "grade", "rating" — anything resembling a mark on a person.
  This wording provokes resistance even from maintainers who want the underlying tool.
- Statements about the contributor. Statements about the pull request are fine.

**Instead:**
- "Signals", "warning signs", "what to look at first"
- "Limited history", "new to this repo" — descriptive, not evaluative
- `This PR touches 47 unrelated files` — safe.
  `This contributor is low-trust` — not.

Every user-facing string is reviewed against this section before release.

## 9. Rate limits

Not an afterthought. `merge_history` depends on data derived from the GitHub Search API, whose
quota is far tighter than the 5,000/hour REST allowance for installation tokens.

- The per-evaluation API budget is fixed and asserted in an integration test. If a change pushes
  a PR evaluation over budget, CI fails.
- Contributor statistics are cached with a TTL; conditional requests (ETags) where they help.
- When the budget is exhausted, affected signals return `unavailable` — **never a negative
  contribution**. Degraded mode must not manufacture suspicion.

See [ADR-004](./adr/004-rate-limits.md).

## 10. Build order

Because the assessment is maintainer-only, it cannot be delivered through the repository. Rather
than block the core engine on building a web dashboard, the first maintainer-facing surface is a
CLI:

```
mergewatch eval <pr-url>
```

The webhook evaluates and persists; the CLI reads. This keeps the early sprints small, makes the
engine testable in isolation, and defers the dashboard until there is real data to put in it.

The web dashboard becomes the primary surface later.

## 11. Data model

```
contributors     id, github_id, login, account_created_at,
                 cached_stats (jsonb), first_seen_at

installations    id, github_installation_id, account_login, installed_at, config (jsonb)

repositories     id, installation_id → installations, github_repo_id, full_name

pull_requests    id, repository_id → repositories, contributor_id → contributors,
                 github_pr_number, opened_at, state, head_sha

evaluations      id, pull_request_id → pull_requests, evaluated_at,
                 signals (jsonb — all raw values), score, tier, engine_version
```

`evaluations.signals` stores everything raw. This is what makes re-scoring possible when weights
change, and it is the beginning of a validation dataset.

## 12. Open questions

1. Should MergeWatch publish its own validation study, the way Good Egg did? Measuring AUC per
   behavioural signal against a labelled dataset would be the most substantive contribution this
   project could make — and nobody has done it for these signals.
2. Should auto-actions move from backlog into the core, as opt-in configuration? Maintainers are
   split: some want advisory only, others argue advisory output leaves the review burden exactly
   where it was.
3. Issue triage — duplicate detection, missing reproduction steps — is what 60% of surveyed
   maintainers actually asked for, against 5% for slop detection. The same engine could serve it.
   Separate project, or natural extension?

## 13. Prior art

- [mitchellh/vouch](https://github.com/mitchellh/vouch) — explicit web-of-trust vouching.
  Complementary: high-signal human judgement, but manual and no help with cold start.
- [2ndSetAI/good-egg](https://github.com/2ndSetAI/good-egg) — contributor graph scoring.
  Consumed by MergeWatch.
- [Elifterminal/pr-triage](https://github.com/Elifterminal/pr-triage) — LLM content evaluation.
  Adjacent layer.
- GitHub's own repository pull request controls and interaction limits — blunter, and already
  shipped.
