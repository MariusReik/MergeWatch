# ADR-004: API budget and rate limit strategy

- **Status:** accepted
- **Date:** 2026-07-21
- **Supersedes:** the Sprint 0 concern that Search API limits might force an asynchronous
  architecture. They do not — provided we never use Search on the request path.

## Context

`merge_history` and `merge_rate` are the strongest positive signals available, and the obvious
way to fetch them is the GitHub Search API. During planning this looked like a serious
architectural risk: Search has a far tighter quota than the rest of the REST API, and if one PR
evaluation could exhaust it, the synchronous webhook design would not survive.

Verified against GitHub documentation, July 2026:

| Path | Limit |
| --- | --- |
| REST, GitHub App installation token | **5,000 req/hour**, +50/hr per repo above 20 repos, +50/hr per user above 20 users, capped at 12,500/hr |
| **Search REST** | **30 req/minute** (authenticated) |
| GraphQL | **5,000 points/hour** |
| Secondary — concurrency | 100 concurrent, shared REST + GraphQL |
| Secondary — points/min | 900 REST, 2,000 GraphQL |
| Secondary — CPU | 90s CPU per 60s wall time |
| Point cost | GET/HEAD/OPTIONS = 1; POST/PATCH/PUT/DELETE = 5; GraphQL query = 1, mutation = 5 |

Search tops out around 1,800 requests/hour. Everything else is an order of magnitude more
generous. **The constraint is Search specifically, not "the GitHub API".**

Good Egg, which solves the same data problem, fetches contributor history through **GraphQL** in
2–4 calls per user — not through Search.

## Decision

**Never call the Search REST API on the request path.**

Contributor history goes through GraphQL. Per-PR data comes from REST endpoints already scoped to
the repository. Search is permitted only in offline batch jobs — validation dataset construction
— never inside a webhook handler.

### API budget per evaluation

Fixed, and asserted by an integration test that fails CI when exceeded.

| Purpose | Calls | Points |
| --- | --- | --- |
| PR metadata | 0 — present in webhook payload | 0 |
| Changed files / diff stats | 1 REST GET | 1 |
| Check runs for `head_sha` | 1 REST GET | 1 |
| Linked issue verification | ≤1 REST GET | 1 |
| Fork metadata (`velocity`) | ≤1 REST GET | 1 |
| Author activity in this repo (`first_interaction`, `stacked_prs`) | 1 GraphQL | 1 |
| Contributor history (`merge_rate`) | ≤2 GraphQL | 2 |
| Repo config, PR template | 0 — cached with TTL | 0 |

**Budget: 4 REST + 3 GraphQL per evaluation.**

Headroom at that budget:

- REST primary: 5,000 / 4 ≈ **1,250 evaluations/hour** per installation
- GraphQL primary: 5,000 / 3 ≈ **1,600 evaluations/hour**
- REST secondary: 900 points/min ÷ 4 ≈ **225 evaluations/minute**

No plausible repository comes close. Rate limits are not the binding constraint on this design.

### Behaviour when the budget is exhausted

A signal that cannot fetch its data — quota exhausted, timeout, 404 — returns
`confidence: 'unavailable'` and `contribution: 0`.

**Degraded mode must never manufacture suspicion.** A contributor must not score worse because
our quota ran out. This follows directly from the "missing signal is neutral" principle and is
covered by an explicit test.

### Caching

- Contributor statistics: persisted with TTL, starting at 24h, tuned once there is data
- Repo config and PR template: cached per repo, invalidated on push to the default branch
- Conditional requests (ETag) where supported — a `304` does not count against the primary limit
- `x-ratelimit-remaining` is read from every response and recorded, so budget consumption is
  observable rather than assumed

### Rejected: async queue in Sprint 2

BullMQ + Redis was on the table as mitigation. Given the numbers above it is unjustified
complexity at this scale. Revisit only if a real installation demonstrates a problem — not
preemptively.

## Consequences

**Positive.** The synchronous webhook design survives. No queue, no Redis, no "evaluation
pending" state in Sprint 2. The budget is enforced mechanically rather than by discipline.

**Negative.** GraphQL point cost varies with query shape and is less predictable than REST's flat
count. If a query grows during implementation the budget assertion catches it, but the failure
surfaces as a CI break rather than a design-time constraint.

**Open.** The GraphQL point cost is estimated at 1–2 per query, not measured. The first
implementation task should measure it and replace the estimate here with the real figure.
