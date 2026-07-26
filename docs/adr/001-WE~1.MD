# ADR-001: Probot vs. a custom webhook server

- **Status:** accepted
- **Date:** 2026-07-21

## Context

MergeWatch receives GitHub webhooks, authenticates as a GitHub App, and calls the GitHub API.
The framework choice locks in how authentication, testing, and deployment work.

One requirement shapes this more than the others: **the signal engine must be runnable outside a
webhook context.** Sprint 5 builds a validation dataset by re-scoring historical pull requests in
bulk, and the CLI (`mergewatch eval <pr-url>`) is the primary maintainer surface per
`design.md` §10. If the engine can only run inside a webhook handler, both are blocked.

## Options

**Probot.** The standard framework for GitHub Apps. Provides JWT signing, installation token
management and refresh, webhook signature verification, an authenticated Octokit per event, and a
local development story via Smee. Opinionated about application structure.

**Custom server (Fastify + `@octokit/app`).** Full control, no framework conventions, but
reimplements token lifecycle and signature verification — both of which are security-relevant and
easy to get subtly wrong.

## Decision

**Probot**, with a hard structural constraint: **Probot is a delivery mechanism only.**

```
src/
  engine/      # signals, scoring — no Probot imports, no Octokit construction
  github/      # API access behind an interface; Octokit lives here
  probot/      # webhook handlers: unwrap event → build context → call engine
  cli/         # same engine, different entry point
```

The `engine/` directory must not import Probot or construct an Octokit client. It receives a
prefetched `SignalContext` and returns results. This is enforced by an ESLint
`no-restricted-imports` rule so the boundary fails CI rather than eroding quietly.

The webhook handler's job is: unwrap the event, build the context, call the engine, persist the
result. Nothing else.

## Rationale

The security-sensitive parts — installation token refresh, webhook signature verification — are
exactly the parts worth not writing. They are unglamorous, subtly breakable, and a bug in either
is a real vulnerability rather than a bug.

The usual argument against Probot is testability and lock-in. The layering above answers both:
the engine, which is where all the interesting logic lives, has no Probot dependency and is
tested as pure functions. If Probot is later replaced, only `probot/` changes.

## Consequences

**Positive.** Auth and signature verification are solved. Local development via Smee is
documented rather than invented. Sprint 1 is mostly configuration. The CLI and the batch
re-scorer fall out of the layering for free rather than needing a refactor.

**Negative.** A dependency with its own conventions and release cadence. Probot's structure
assumes the webhook is the centre of the application, and ours is deliberately not — the layering
works against the framework's grain slightly. Acceptable.

**Follow-up.** The ESLint boundary rule is part of the Sprint 1 CI issue, not an afterthought.
Without it the layering will erode the first time something is convenient.
