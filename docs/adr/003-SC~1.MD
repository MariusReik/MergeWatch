# ADR-003: Scoring engine — versioned, configurable, re-runnable

- **Status:** accepted
- **Date:** 2026-07-21

## Context

Signal weights will change. They are guesses at the outset, and Sprint 5 exists specifically to
replace those guesses with measurements. If a weight change invalidates every stored evaluation,
that sprint is impossible and every past decision becomes unauditable.

A second constraint comes from ADR-004: the API budget is 4 REST + 3 GraphQL per evaluation. If
each signal fetched its own data, that budget would be unenforceable — it would be a property of
whichever signals happened to run, discovered in production.

## Decision

### Signals are pure functions over a prefetched context

```ts
type Confidence = 'high' | 'medium' | 'low' | 'unavailable';

interface SignalResult {
  id: string;
  value: unknown;          // raw observation, persisted
  contribution: number;    // normalised [-1, 1], negative = concerning
  confidence: Confidence;
  explanation: string;     // shown to the maintainer verbatim
}

type Signal = (ctx: SignalContext) => SignalResult;
```

`SignalContext` is built once per evaluation, before any signal runs, and contains everything any
signal might need: PR metadata, diff statistics, check runs, author activity, contributor
history, repo configuration.

**A signal never makes a network call.** This is the mechanism that makes the ADR-004 budget
enforceable: all fetching happens in one place, so it can be counted in one place. A signal that
needs new data requires a deliberate change to context construction — and to the budget
assertion.

### Failure is isolated

A signal that throws is caught, logged, and recorded as `confidence: 'unavailable'`,
`contribution: 0`. One broken signal degrades the evaluation; it does not fail it. Tested with a
deliberately throwing signal.

### Aggregation: weighted sum, with its limitation documented

```
score = Σ (contribution_i × weight_i × confidenceMultiplier(confidence_i))
```

- Weights live in configuration, never in code
- `confidenceMultiplier` down-weights uncertain signals: high 1.0, medium 0.6, low 0.3,
  unavailable 0.0
- `unavailable` contributes exactly zero — **a missing signal never lowers a score**
- Thresholds map score to tier: trusted / review with care / needs a closer look

**Known limitation.** A weighted sum assumes signals are independent. They are not. Good Egg's
regression found merge rate carries a *negative* coefficient once graph score is included — not
because a high merge rate is bad, but because contributors working broadly attempt more ambitious
PRs and have naturally lower merge rates. Conditional on strong history, a very high merge rate
is weak evidence of *narrower* scope.

A weighted sum cannot express that. v1 ships with it anyway: an explainable model that is
slightly wrong beats a subtle one nobody can reason about, and explainability is a stated
principle rather than a nicety. Persisting raw signals means a better model can be fitted later
against real data — which is the point of Sprint 5.

### Versioning

`engine_version` is recorded with every evaluation. It is a **hash of the resolved weight
configuration plus the signal registry**, not a hand-maintained semver — hand-maintained version
constants drift the moment someone tweaks a weight without thinking about it.

Because `evaluations.signals` stores raw values, scoring can be re-run over historical
evaluations with new weights **without any API calls**. This is what makes the validation dataset
tractable: fit weights, re-score everything, compare — offline, in seconds.

### Configuration layering

```
built-in defaults  →  .mergewatch.yml in the target repo  →  installation overrides
```

Invalid configuration falls back to defaults and surfaces the error to the maintainer. It never
fails silently, and it never blocks evaluation.

## Consequences

**Positive.** Signals are trivially unit-testable — no mocking, no network. The API budget is
enforceable because fetching is centralised. Re-scoring is free. Weight changes are auditable
through `engine_version`.

**Negative.** Context construction becomes a coordination point: every signal's data needs must
be known up front, and adding a signal that needs new data touches the context builder, the
budget, and the test. That friction is deliberate — it is what stops the budget eroding — but it
is friction.

**Negative.** The context is built in full even when a signal is disabled, so some fetching may
be wasted. Acceptable at current volumes; revisit only if the budget becomes tight.

**Open.** The confidence multipliers (1.0 / 0.6 / 0.3) are invented. They are a starting point to
be replaced by measurement in Sprint 5, and should be treated as such rather than as a tuned
model.
