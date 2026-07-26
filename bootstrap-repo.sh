#!/usr/bin/env bash
#
# MergeWatch — skriver alle Sprint 0-dokumenter ferdig plassert, med riktige navn.
# Kjør fra rota av MergeWatch-repoet:  bash bootstrap-repo.sh
# Trygt å kjøre flere ganger.

set -euo pipefail
mkdir -p docs/adr

# rydd bort ødelagte kortnavn fra forrige forsøk
rm -f docs/adr/*~1.MD 2>/dev/null || true

cat > "docs/design.md" <<'MERGEWATCH_EOF'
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
MERGEWATCH_EOF
echo '  skrev docs/design.md'

cat > "docs/research-notes.md" <<'MERGEWATCH_EOF'
# Research-notater — MergeWatch

> Leveranse for issue: *Research: kartlegg hvilke signaler maintainere faktisk etterspør* (Sprint 0)
> Dato: 21. juli 2026
> Status: ferdig. Konklusjonene her bør endre seksjon 3, 7 og 9 i prosjektdokumentet før Sprint 1 starter.

---

## 0. Kortversjon — les denne først

Tre funn som endrer prosjektet:

1. **Cross-repo-rykte er allerede bygget, av noen med en publisert valideringsstudie.**
   [Good Egg](https://github.com/2ndSetAI/good-egg) (MIT, 2ndSetAI) gjør nøyaktig det Sprint 4 beskriver:
   bygger en vektet bidragsgraf fra en brukers mergede PR-er og gir en tillitsscore relativt til
   et målrepo. De har testet modellen på 5 129 PR-er over 49 repos.
   → **Anbefaling: ikke bygg dette selv. Konsumer Good Egg som ett signal.**

2. **Valideringsstudien deres kalibrerer signallista vår gratis.** De har allerede målt hvilke av
   signalene i seksjon 7 som bærer informasjon — og hvilke som ikke gjør det. Se §4.

3. **Den faktiske ledige nisjen er per-PR-atferdssignaler**, ikke rykte. Verken Good Egg eller
   PR Triage ser på *hva som skjedde rundt denne PR-en*. Good Egg lister eksplisitt dette som
   fremtidig arbeid de ikke har gjort. Det er MergeWatch sin åpning. Se §6.

---

## 1. Verifisering av tallene i prosjektdokumentet

| Påstand i dok. | Status | Faktisk |
|---|---|---|
| ~17 mill. AI-genererte PR-er/mnd, mars 2026 | ✅ Bekreftet | Opp fra ~4 mill. i sept. 2025 — ca. **325 % økning på seks måneder**. Kilde: The Information, bekreftet av GitHub COO Kyle Daigle. |
| "4x økning på seks måneder" | ⚠️ Upresis | 4 → 17 er 4,25x. Bruk enten "4x" eller "325 %", ikke begge. |
| 60 % vil ha issue-triage, 5 % slop-deteksjon | ✅ Bekreftet | GitHub-undersøkelse av 500+ maintainere: **60 % issue-triage, 30 % duplikatdeteksjon, 10 % spam-beskyttelse, 5 % slop-deteksjon**. |

**Merk om 60 %-tallet:** det gjelder **issue**-triage, ikke PR-triage. Prosjektdokumentet bruker det
som argument for at produktet skal være "triage + tillit". Det holder som retningsargument, men
ikke siter det som om maintainere etterspør PR-triage — det gjør ikke undersøkelsen.
Dette er akkurat den typen presisjon som blir pinlig hvis en intervjuer sjekker kilden.

**Konsekvens for backlog:** issue-triage-modulen som ligger i seksjon 10 er det maintainere
faktisk sier de vil ha (60 % vs. 5 %). Verdt å flytte opp i vurdering.

---

## 2. Landskapet — hvem gjør hva allerede

### Good Egg — `2ndSetAI/good-egg` (MIT)
Direkte overlapp med **Sprint 4**. Bygger bipartitt graf bruker→repo fra mergede PR-er,
kjører personalisert graf-ranking (damping 0.85), gir score 0–1 + nivå.

- Kantvekt = `recency_decay × repo_quality × edge_type_weight`
- Recency: 180 dagers halveringstid, bidrag eldre enn 730 dager ekskluderes
- Repo-kvalitet: `log1p(stars)`, straff for arkiverte (0.5x) og forks (0.3x)
- Score er **kontekstavhengig** — samme person scorer ulikt mot ulike målrepos
- Anti-gaming: maks 20 PR-er per repo telles, recency-decay hindrer gammel polstring
- Distribueres som CLI, GitHub Action, Python-bibliotek **og MCP-server**

### Vouch — `mitchellh/vouch`
Mitchell Hashimoto. Eksplisitt web-of-trust: folk må vouches for av betrodde bidragsytere.
Flat fil, POSIX-parsbar, GitHub Actions-integrasjon. Brukes av Ghostty. Omtalt positivt i
GitHubs egen blogg.

**To ting:** (a) `Vouch` sto som navneforslag i prosjektdokumentet — det navnet er tatt, av en
svært synlig person. Godt at det ble MergeWatch. (b) Vouch løser **ikke** kaldstart — det er
manuelt og krever aktiv deltakelse. Good Egg og Vouch omtaler hverandre som komplementære.

### PR Triage — `Elifterminal/pr-triage`
Direkte overlapp med **Sprint 2 (innholdssignaler) og Sprint 6 (AI-laget)**.
LLM-basert, scorer PR mot lenket issue på seks dimensjoner: issue fit (30 %), substance (25 %),
pattern alignment (15 %), scope match (15 %), test signal (10 %), risk flags (5 %).
Allerede kommersialisert: gratis BYOK-nivå, Pro $19/mnd, Team $49/mnd. ~$0,002 per evaluering.

Merk formuleringen deres: *"Your triage assistant, not your decision-maker"* og *"helps maintainers
prioritize, not decide"*. Samme posisjonering som vår — den er altså ikke unik, den er
bransjestandard for kategorien.

### GitHub selv
Allerede sendt: repo-nivå PR-kontroller (begrens til collaborators / skru av helt), midlertidige
interaksjonsgrenser, pinned comments. Under utforskning, uttalt i blogg og i community-tråden:

- **Criteria-based gating** — krav om lenket issue før PR kan åpnes
- **Automatisert triage** mot repoets egen `CONTRIBUTING.md` (via `gh-aw`)

→ Dette er `issue_linkage`, `template_compliance` og `ci_status` fra vår seksjon 7.
**Regn med at de tre blir native GitHub-funksjonalitet.** Ikke bygg prosjektets verdi på dem.

---

## 3. Hva maintainere faktisk sier — sitater fra community-diskusjon #185387

> **Advarsel om kildekvalitet:** en av de mest erfarne deltakerne meldte seg av tråden midtveis
> med begrunnelsen at "the trolls came out to play", og anbefalte andre å gjøre det samme.
> Tråden er ikke et representativt utvalg. Signalene under er de som gjentas av folk som
> tydelig maintainer noe reelt.

### Det som validerer designet vårt

> *"A lot of the solutions people have raised here are some form of 'reputation system', which I find
> a bit uncomfortable because I think it will be wrong a lot of the time. And any rep system results
> in some people karma-farming. I'm definitely open to the idea that we might incorporate some tools
> which give us signals about contributors. e.g., **A comment bot that simply notes 'warning signs'
> without forcibly closing would let us continue to exercise our judgement.**"*

Dette er MergeWatch, ordrett, beskrevet av en maintainer som samtidig avviser "reputation system"
som konsept. **Lærdom: ikke kall det et ryktesystem. Kall det signaler.** Ordet "reputation"
utløser motstand hos akkurat den gruppen vi vil ha som brukere.

> *"AI-detection is a backwards approach to a human problem filled with false positives. Any system
> good enough to actually identify AI is a system that can be used to train undetectable AI and that
> would encourage MORE spam."*

Sterk validering av kjerneprinsipp 2. Argumentet er bedre enn vårt eget — verdt å bruke
(med kreditering) i "hvorfor ikke AI-deteksjon"-avsnittet.

### Konkrete signalønsker

> *"Anyone who has no interactions with a project prior to the last 48 hours seems like a good
> heuristic. The point is to catch such a user at submission time and limit the amount of maintainer
> attention they can take up."*

→ Validerer `first_interaction`. Merk 48-timersvinduet som konkret forslag.

> *"If you open your 5th PR and **there aren't even comments on your other 4**, it's a near certainty
> that something is wrong."*

→ **Nytt signal, ikke i seksjon 7.** Antall åpne, ubesvarte PR-er fra samme bruker i *dette* repoet.
Billig å beregne, ingen Search API, og maintaineren beskriver det selv som nær sikkert.
Sterkere enn `shotgun` og langt billigere. **Foreslår: legg til som `stacked_prs`.**

> *"Perhaps maintainers could set a 'minimum age' for the issue/discussion (e.g. 12 hours) to prevent
> creating fake issues to support a spammy PR."*

→ Forfining av `issue_linkage`: sjekk at issuen er eldre enn PR-en med margin, ellers er
koblingen trivielt gameable.

### Det som utfordrer designet vårt

> *"People who don't like LLMs will absolutely flip out any time such a tool erroneously gives them a
> failing grade and 'penalizes' them. [...] A disclaimer/disclosure will do nothing because the victim
> knows that the project chose to impersonally act without knowledge. **An appeal button will not help**
> because people have a natural aversion to challenging authority."*

Dette treffer en antakelse i prosjektdokumentet. Vi planlegger ansvarsfraskrivelsen
*"These are behavioral signals, not a verdict"* som løsningen på framing-problemet.
Denne maintaineren sier rett ut at ansvarsfraskrivelser ikke virker.

**Konsekvens:** vurder om vurderingen i det hele tatt skal være **offentlig synlig for
bidragsyteren**. En check run er synlig for alle. Et alternativ er maintainer-only-visning
(dashbordet), der bidragsyteren aldri ser en "karakter". Det halverer skademulighetene ved
falske positiver. Fortjener en egen ADR.

> *"[AI validation against CONTRIBUTING.md] is promising, but only if it's deterministic in
> enforcement. **If the output is advisory rather than blocking, maintainers still carry the review
> burden.**"*

Direkte spenning mot kjerneprinsipp 3 (aldri auto-close som default). Én maintainer vil ha
rådgivende, en annen sier rådgivende ikke løser noe. **Begge har rett for sitt repo.**
Dette er argumentet for at auto-handlinger må være opt-in konfig fra dag én, ikke backlog —
ellers er produktet ubrukelig for halve målgruppen.

---

## 4. Signallista i seksjon 7, revidert mot empiri

Good Eggs studie (5 129 PR-er, 49 repos, logistisk regresjon med likelihood ratio-tester)
gir oss målte svar på flere av signalene våre.

| Vårt signal | Empirisk status | Handling |
|---|---|---|
| `merge_history` | ✅ Bærer mest signal av alt (grafscore, vekt 1.91) | Behold — men **hent fra Good Egg**, ikke egen Search API |
| `merge_rate` | ✅ Høysignifikant (LRT p < 10⁻¹²) | Behold. Merk kontraintuitivt fortegn, se under |
| `account_age` | ✅ Signifikant (LRT p = 1,2 × 10⁻⁵), men svak vekt (0.15) | Behold, lav vekt |
| `profile_signal` | ❌ Beslektede features falt ut som redundante | **Drop.** Bekrefter mistanken i issuen |
| `diff_shape` | ⚠️ Tekstlikhet mot README ga **omvendt** effekt av forventet | Redesign, se under |
| `velocity` | ❓ Ikke testet av noen. Good Egg lister det som fremtidig arbeid | **Vår mulighet** |
| `shotgun` | ❓ Ikke testet | Vår mulighet, men dyr (Search API) |
| `first_interaction` | ❓ Ikke testet. Good Egg: "richer signals exist in pre-PR activity patterns, issue engagement" | **Vår mulighet** |
| `test_tampering` | ❓ Ikke testet av noen | **Vår sterkeste mulighet** |
| `issue_linkage` | ⚠️ GitHub bygger dette natively | Behold, lav vekt, forvent å bli overflødig |
| `template_compliance` | ⚠️ Samme | Samme |
| `ci_status` | ⚠️ Samme | Samme |

### To funn som fortjener egen omtale

**Merge rate har negativ koeffisient (−0.78) i den kombinerte modellen.** Ikke fordi høy merge
rate er dårlig, men fordi den er *betinget* på grafscoren: bidragsytere som jobber bredt på tvers
av mange repos tar mer ambisiøse PR-er og har naturlig lavere merge rate. Gitt allerede høy
grafscore er svært høy merge rate svakt bevis på *smalere* virkefelt.

→ Lærdom for vår scoring-motor: **signaler kan ikke vektes uavhengig av hverandre.** ADR-003
antar en enkel vektet sum. Det er sannsynligvis for naivt. Verdt å nevne eksplisitt i ADR-en,
selv om v1 beholder den enkle modellen.

**Tekstlikhet gikk feil vei.** Høyere likhet mellom PR-beskrivelse og README korrelerte med
*lavere* merge-sannsynlighet. Hypotesen deres: lavinnsats-PR-er papegøyer prosjektets eget språk,
mens erfarne bidragsytere skriver mer målrettede beskrivelser.

→ Direkte relevant for `diff_shape` sin "docs vs. kode"-komponent. Vår intuisjon om hva som ser
mistenkelig ut kan være systematisk feil. Behandle `diff_shape` som en hypotese som må måles,
ikke som et etablert signal.

### Realistisk takhøyde

Good Eggs grafscore alene gir **AUC 0,647** som prediktor for merge. Deres egen kommentar:

> *"Moderate, but appropriate. A score with AUC 0.95 would mean code review is a formality."*

Dette er et nyttig anker. Forvent ikke at MergeWatch blir treffsikkert — forvent at det
sorterer køen litt bedre enn tilfeldig. Det er nok til å spare tid, og det er en langt
ærligere påstand å ta med i et intervju enn "verktøyet finner slop".

---

## 5. Ordbruk — hva som provoserer

**Unngå:**
- "AI slop detected", "AI-generated", eller noe som helst som påstår hvordan koden ble til
- **"Reputation" / "rykte" / "score" som produktbeskrivelse** — utløser motstand selv hos
  maintainere som ellers vil ha verktøyet
- "Trust level", "grade", "rating" — alt som ligner en karakter på et menneske
- Rangering av *personer*. Rangering av *PR-er i en kø* er greit

**Bruk:**
- "Signals", "warning signs", "triage", "what to look at first"
- "Limited history" / "New to this repo" — beskrivende, ikke vurderende
- Formuleringer om PR-en, ikke om bidragsyteren:
  "This PR touches 47 unrelated files" er trygt.
  "This contributor has low trust" er ikke.

**Åpent spørsmål å avgjøre i ADR:** skal vurderingen være synlig for bidragsyteren i det hele
tatt? Se sitatet i §3 om at ansvarsfraskrivelser ikke virker.

---

## 6. Anbefalt endring av prosjektets scope

Prosjektdokumentet seksjon 3 sier at cross-repo-rykte er hullet ingen dekker. **Det stemmer ikke
lenger.** Men konklusjonen er ikke at prosjektet er dødt — den er at det bør bli smalere og
skarpere.

### Ny posisjonering

> MergeWatch er en GitHub App som kjører automatisk på hver PR og rapporterer
> **deterministiske atferdssignaler om hva som skjedde rundt PR-en** — ikke om hvem
> bidragsyteren er, og ikke om hva koden inneholder.
> Bidragsyterhistorikk hentes fra Good Egg. Innholdsvurdering overlates til andre.

### Hva det betyr konkret

| Sprint | Endring |
|---|---|
| Sprint 2 | Behold `velocity`, `shotgun`, `first_interaction`, `test_tampering`, nytt `stacked_prs`. Nedprioriter `issue_linkage`/`template_compliance`/`ci_status` (GitHub bygger dem). Drop `profile_signal`. |
| **Sprint 4** | **Skrives om fra "bygg ryktesystem" til "integrer Good Egg"**. Fra ~2 ukers arbeid til ~2 dager. Frigjort tid går til signalkvalitet og valideringsdatasett. |
| Sprint 6 | AI-laget overlapper med PR Triage som allerede er kommersialisert. Fortsatt OPTIONAL — men nå med enda svakere begrunnelse. Vurder å droppe helt. |
| Ny | **Valideringsdatasett.** Good Egg publiserte studien sin. Å gjøre det samme for atferdssignalene — merket datasett, målt AUC per signal — er det som ville gjort MergeWatch faglig interessant. Dette er også den naturlige koblingen til masteroppgave-vinkelen i seksjon 10. |

### Hvorfor dette er en bedre historie, ikke en dårligere

Å reimplementere en grafalgoritme noen andre har validert er ikke imponerende. Å kartlegge
landskapet, oppdage overlappet, integrere i stedet for å bygge, og så bygge det ingen andre
har bygget — det er en **ingeniørbeslutning**, og den typen beslutning er nøyaktig hva et
intervju leter etter. Notér denne avgjørelsen i en ADR slik at den er dokumentert og
etterprøvbar.

---

## 7. Åpne spørsmål til neste økt

1. Skal vurderingen være synlig for bidragsyteren, eller kun maintaineren? (egen ADR)
2. Skal auto-handlinger flyttes fra backlog til Sprint 2 som opt-in? Argument i §3.
3. Er `stacked_prs` verdt å legge til i seksjon 7? (Jeg mener ja — billig og høyt validert.)
4. Skal public-facing dokumentasjon (README, methodology) være på engelsk? Interne notater
   som dette kan gjerne forbli norsk, men målgruppen er internasjonale maintainere.
5. Bør issue-triage (60 %-behovet) inn i hovedscope i stedet for backlog?

## 8. Kilder

- [17M PR-er/mnd og GitHub-infrastrukturpress](https://www.danilchenko.dev/posts/2026-04-11-github-ai-agents-pull-requests/)
- [GitHub: Welcome to the Eternal September of open source](https://github.blog/open-source/maintainers/welcome-to-the-eternal-september-of-open-source-heres-what-we-plan-to-do-for-maintainers/) — Ashley Wolf, 12. feb 2026
- [GitHub: What to expect for open source in 2026](https://github.blog/open-source/maintainers/what-to-expect-for-open-source-in-2026/)
- [Community-diskusjon #185387: Exploring Solutions to Tackle Low-Quality Contributions](https://github.com/orgs/community/discussions/185387)
- [Good Egg: Scoring Open Source Contributors in the Age of AI Slop](https://neotenyai.substack.com/p/scoring-open-source-contributors) — metodikk og valideringsstudie
- [2ndSetAI/good-egg](https://github.com/2ndSetAI/good-egg)
- [mitchellh/vouch](https://github.com/mitchellh/vouch)
- [Elifterminal/pr-triage](https://github.com/Elifterminal/pr-triage) og [pr-triage-web.vercel.app](https://pr-triage-web.vercel.app/)
- [curl avslutter bug bounty](https://daniel.haxx.se/blog/2026/01/26/the-end-of-the-curl-bug-bounty/)
- [Ghostty CONTRIBUTING.md — invitasjonsbasert modell](https://github.com/ghostty-org/ghostty/blob/main/CONTRIBUTING.md)
MERGEWATCH_EOF
echo '  skrev docs/research-notes.md'

cat > "docs/adr/001-webhook-framework.md" <<'MERGEWATCH_EOF'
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
MERGEWATCH_EOF
echo '  skrev docs/adr/001-webhook-framework.md'

cat > "docs/adr/002-orm.md" <<'MERGEWATCH_EOF'
# ADR-002: ORM — Drizzle

- **Status:** accepted
- **Date:** 2026-07-21

## Context

The data model is small — five tables — but has one unusual property: `evaluations.signals` is a
JSONB column holding every raw signal value from every evaluation. It is the most-written column
in the schema and the foundation of the validation dataset in Sprint 5.

The requirements, in priority order:

1. **JSONB as a first-class citizen**, not an escape hatch. Reading and writing typed JSONB is a
   core operation, not an edge case.
2. **Analytical queries.** Sprint 5 computes per-signal AUC across all stored evaluations. That
   is aggregation over JSONB, and it will want raw SQL.
3. **Migrations that run in CI** without a separate toolchain step.
4. **A small container.** The app is deployed by Docker Compose to a single modest VPS.

## Decision

**Drizzle.**

## Rationale

**JSONB.** Drizzle's `jsonb<T>()` types the column against a TypeScript shape, which is exactly
what we want for `SignalResult[]`. The queries stay close to SQL, so JSONB operators are directly
reachable rather than mediated by an abstraction that has its own opinion about them.

**Analytical queries.** Drizzle's design assumption is that you will eventually write SQL, and it
does not punish you for it. Sprint 5 is explicitly a "write SQL" workload. An ORM that makes
dropping to raw queries feel like defeat is the wrong fit for a project whose most interesting
output is an aggregate analysis.

**Container footprint.** Drizzle is a query builder that compiles away. Prisma ships a separate
query engine binary and a generate step. On a €5/month VPS this is not decisive, but it is real,
and it makes the Docker build simpler.

**Against Prisma.** Prisma is the more mature, better-documented option with a genuinely nicer
developer experience for ordinary CRUD. If this project were mostly CRUD it would win. It is not:
it is one JSONB column and an analysis pass over it. Prisma's JSON handling is the weakest part
of its type story, and its schema DSL is another language to keep in sync.

The honest summary is that either would work and this is not a decision worth agonising over.
Drizzle fits the JSONB-heavy, SQL-forward shape of this specific workload slightly better.

## Consequences

**Positive.** JSONB is typed. Raw SQL is a normal thing to write rather than an escape.
Migrations are SQL files in the repo, reviewable in a diff. Small runtime.

**Negative.** Less mature ecosystem and thinner documentation than Prisma. More boilerplate for
relational queries — though with five tables there are not many. Fewer answers to search for when
something breaks.

**Verify before writing code.** This decision was made on durable architectural properties, not
on current release state. Confirm both libraries' current status before Sprint 3 — if something
has changed materially, this ADR should be superseded rather than quietly worked around.

**Follow-up.** Migrations run in CI as part of the Sprint 3 issue. A migration that has never run
in CI is not a migration.
MERGEWATCH_EOF
echo '  skrev docs/adr/002-orm.md'

cat > "docs/adr/003-scoring-engine.md" <<'MERGEWATCH_EOF'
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
MERGEWATCH_EOF
echo '  skrev docs/adr/003-scoring-engine.md'

cat > "docs/adr/004-rate-limits.md" <<'MERGEWATCH_EOF'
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
MERGEWATCH_EOF
echo '  skrev docs/adr/004-rate-limits.md'

cat > "docs/adr/005-contributor-history.md" <<'MERGEWATCH_EOF'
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
MERGEWATCH_EOF
echo '  skrev docs/adr/005-contributor-history.md'

echo
echo "Ferdig. Neste steg:"
echo "  git add -A && git commit -m \"Legg til design + research, rett opp ADR-filnavn\" && git push"
