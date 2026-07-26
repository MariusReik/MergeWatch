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
