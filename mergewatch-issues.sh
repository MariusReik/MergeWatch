#!/usr/bin/env bash
#
# MergeWatch — bootstrap av labels, milestones og issues
# ------------------------------------------------------
# Krever: gh CLI, autentisert (`gh auth status`)
#
#   ./mergewatch-issues.sh --dry-run    # vis hva som ville blitt opprettet
#   ./mergewatch-issues.sh              # opprett for ekte
#
# Scriptet er idempotent: labels oppdateres, milestones og issues
# hoppes over hvis tittelen allerede finnes.

set -euo pipefail

REPO="${REPO:-MariusReik/MergeWatch}"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

C_OK=$'\033[32m'; C_SKIP=$'\033[33m'; C_HEAD=$'\033[1;36m'; C_OFF=$'\033[0m'

log()     { printf '%s\n' "$*"; }
section() { printf '\n%s==> %s%s\n' "$C_HEAD" "$*" "$C_OFF"; }
ok()      { printf '  %s+%s %s\n' "$C_OK" "$C_OFF" "$*"; }
skip() { printf '  %s=%s %s (finnes)\n' "$C_SKIP" "$C_OFF" "$*"; }

# --- forhåndssjekker ---------------------------------------------------------

command -v gh >/dev/null || { echo "gh CLI ikke funnet. Se https://cli.github.com"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Ikke autentisert. Kjør: gh auth login"; exit 1; }
gh repo view "$REPO" >/dev/null 2>&1 || { echo "Fant ikke repo: $REPO"; exit 1; }

log "Repo:    $REPO"
log "Modus:   $([[ $DRY_RUN == 1 ]] && echo 'DRY RUN (ingenting opprettes)' || echo 'LIVE')"

# --- eksisterende tilstand (hentes én gang) ----------------------------------

EXISTING_MILESTONES=""
EXISTING_ISSUES=""
if [[ $DRY_RUN == 0 ]]; then
  EXISTING_MILESTONES="$(gh api --paginate "repos/$REPO/milestones?state=all" --jq '.[].title' 2>/dev/null || true)"
  EXISTING_ISSUES="$(gh issue list --repo "$REPO" --state all --limit 500 --json title --jq '.[].title' 2>/dev/null || true)"
fi

# --- hjelpefunksjoner --------------------------------------------------------

mklabel() { # navn farge beskrivelse
  if [[ $DRY_RUN == 1 ]]; then ok "label: $1"; return; fi
  gh label create "$1" --repo "$REPO" --color "$2" --description "$3" --force >/dev/null
  ok "label: $1"
}

mkmilestone() { # tittel beskrivelse
  if grep -Fxq "$1" <<<"$EXISTING_MILESTONES"; then skip "milestone: $1"; return; fi
  if [[ $DRY_RUN == 1 ]]; then ok "milestone: $1"; return; fi
  gh api "repos/$REPO/milestones" -f title="$1" -f description="$2" >/dev/null
  ok "milestone: $1"
}

# mkissue <tittel> <milestone> <labels, komma> <body via stdin>
mkissue() {
  local title="$1" milestone="$2" labels="$3" body
  body="$(cat)"
  if grep -Fxq "$title" <<<"$EXISTING_ISSUES"; then skip "$title"; return; fi
  if [[ $DRY_RUN == 1 ]]; then ok "$title  [$milestone] {$labels}"; return; fi
  gh issue create --repo "$REPO" \
    --title "$title" \
    --body "$body" \
    --milestone "$milestone" \
    --label "$labels" >/dev/null
  ok "$title"
}

# =============================================================================
# LABELS
# =============================================================================
section "Labels"

mklabel "type:research"  "d4c5f9" "Undersøkelse og kartlegging, ikke kode"
mklabel "type:design"    "c5def5" "Designdokument, ADR, arkitekturvalg"
mklabel "type:feature"   "0e8a16" "Ny funksjonalitet"
mklabel "type:infra"     "5319e7" "Deploy, CI/CD, drift"
mklabel "type:test"      "fbca04" "Tester og fixtures"
mklabel "type:docs"      "1d76db" "Dokumentasjon"
mklabel "type:epic"      "3f0f5c" "Paraply-issue for en hel sprint"

mklabel "area:signals"   "006b75" "Signalimplementasjon"
mklabel "area:scoring"   "006b75" "Scoring-motor og vekting"
mklabel "area:webhook"   "006b75" "Probot, webhooks, GitHub API"
mklabel "area:db"        "006b75" "Skjema, migrasjoner, persistens"
mklabel "area:dashboard" "006b75" "React-frontend"
mklabel "area:ai"        "006b75" "LLM-laget"

mklabel "prio:must"      "b60205" "Blokkerer sprintmålet"
mklabel "prio:should"    "e99695" "Viktig, men ikke blokkerende"
mklabel "prio:optional"  "ededed" "[OPTIONAL] i prosjektdokumentet — kan hoppes over"

# =============================================================================
# MILESTONES
# =============================================================================
section "Milestones"

mkmilestone "Sprint 0 — Research og fundament"  "Vite nøyaktig hva som bygges og hvorfor, før én linje produksjonskode."
mkmilestone "Sprint 1 — Skjelett og infra"      "En deployet app som mottar webhooks. Infra først, ikke sist."
mkmilestone "Sprint 2 — Scoring-motor v1"       "Kjerneverdien. Appen vurderer PR-er og svarer."
mkmilestone "Sprint 3 — Persistens og historikk" "Appen husker. Grunnlaget for rykte."
mkmilestone "Sprint 4 — Cross-repo-rykte"       "Tillit som følger bidragsyteren."
mkmilestone "Sprint 5 — Dashbord"               "Utstillingsvindu. Lite og pent, ikke stort."
mkmilestone "Sprint 6 — AI-laget"               "OPTIONAL. LLM som topping, med hardt kostnadstak."
mkmilestone "Sprint 7 — Polish og lansering"    "Fra kjører til presentabelt og i bruk."

M0="Sprint 0 — Research og fundament"
M1="Sprint 1 — Skjelett og infra"
M2="Sprint 2 — Scoring-motor v1"
M3="Sprint 3 — Persistens og historikk"
M4="Sprint 4 — Cross-repo-rykte"
M5="Sprint 5 — Dashbord"
M6="Sprint 6 — AI-laget"
M7="Sprint 7 — Polish og lansering"

# =============================================================================
# SPRINT 0
# =============================================================================
section "Sprint 0 — Research og fundament"

mkissue "Research: kartlegg hvilke signaler maintainere faktisk etterspør" "$M0" "type:research,prio:must" <<'EOF'
## Hvorfor
Signallista i prosjektdokumentet er en hypotese. Før den støpes i kode må den
sjekkes mot hva maintainere selv sier de trenger — og mot hvilken ordbruk de
reagerer negativt på. Falske positiver er dødssynden; ordbruk er halve jobben.

## Oppgaver
- [ ] Les GitHub Community-diskusjonen om lavkvalitetsbidrag, noter konkrete signalønsker
- [ ] Gå gjennom relevante HN-tråder om AI-genererte PR-er
- [ ] Noter hvilke formuleringer som provoserer (f.eks. "AI slop detected") vs. hva som aksepteres
- [ ] Sjekk hva eksisterende verktøy allerede dekker, og hvor hullet faktisk er
- [ ] Verifiser statistikken i prosjektdokumentet (17M PR-er/mnd) mot primærkilde — den skal siteres i README og må ha en lenke

## Ferdig når
`docs/research-notes.md` er committet med: signalønsker sitert med kilde,
en liste over ord og formuleringer å unngå, og en kort vurdering av hvilke
av signalene i seksjon 7 som faktisk er etterspurt.
EOF

mkissue "Skriv docs/design.md" "$M0" "type:design,prio:must" <<'EOF'
## Hvorfor
Sannhetskilden som Claude Code og fremtidige bidragsytere jobber mot.
Skal ligge i repoet, ikke bare i Claude Project.

## Oppgaver
- [ ] Problem og målgruppe
- [ ] Løsningsskisse med avgrensning (hva dette IKKE er)
- [ ] Signaldefinisjoner, justert etter research-issuen
- [ ] Scoring-modell: hvordan signaler blir til score og tier
- [ ] Eksplisitt avsnitt: hvorfor ikke AI-deteksjon
- [ ] Kaldstart-prinsippet: ingen historikk er nøytralt, ikke negativt

## Ferdig når
`docs/design.md` er committet og lenket fra README.
EOF

mkissue "ADR-001: Probot vs. egen webhook-server" "$M0" "type:design,area:webhook,prio:must" <<'EOF'
## Hvorfor
Rammeverksvalget låser auth-, test- og deploy-oppsettet. Skal begrunnes skriftlig.

## Vurder
- Probot: auth, webhook-verifisering og Octokit gratis; mindre kontroll, egne konvensjoner
- Egen Express/Fastify + `@octokit/app`: full kontroll, mer boilerplate, lettere å teste isolert
- Testbarhet av begge alternativer
- Hvor lett det er å kjøre signal-logikken utenfor webhook-konteksten (viktig for backfill senere)

## Ferdig når
`docs/adr/001-webhook-framework.md` er committet med kontekst, alternativer,
beslutning og konsekvenser.
EOF

mkissue "ADR-002: ORM-valg (Drizzle vs. Prisma)" "$M0" "type:design,area:db,prio:must" <<'EOF'
## Hvorfor
Datamodellen bruker JSONB tungt (`evaluations.signals`). ORM-ene håndterer det ulikt.

## Vurder
- JSONB-støtte og typesikkerhet mot jsonb-kolonner
- Migrasjonsverktøy og hvordan migrasjoner kjøres i CI
- Kjøretidsavhengigheter i Docker-image (Prisma engine vs. Drizzle sin lettere profil)
- Hvor lett det er å skrive rå SQL når aggregering blir tung (Sprint 4)

## Ferdig når
`docs/adr/002-orm.md` er committet.
EOF

mkissue "ADR-003: Scoring-arkitektur — versjonert motor og vekter som konfig" "$M0" "type:design,area:scoring,prio:must" <<'EOF'
## Hvorfor
Vekter kommer til å endre seg. Hvis gamle evalueringer ikke kan reproduseres eller
re-kjøres, mister du både feilsøkbarhet og det beste intervjutemaet i prosjektet.

## Vurder
- `engine_version`: semver eller hash av vektkonfigurasjonen?
- Hvor vektene bor: fil i repo, DB, eller `.mergewatch.yml` per repo — og hvordan de flettes
- Signalkontrakten: `(context) => SignalResult`. Hva ligger i context, og hvordan unngår vi at hvert signal gjør egne API-kall ukontrollert?
- Re-scoring av lagrede råsignaler uten nye API-kall

## Ferdig når
`docs/adr/003-scoring-engine.md` er committet, med signalkontrakten skissert i TypeScript.
EOF

mkissue "ADR-004: Rate limit-strategi, særlig GitHub Search API" "$M0" "type:design,area:webhook,prio:must" <<'EOF'
## Hvorfor
`merge_history` er det sterkeste positive signalet, og det henter fra Search API —
som har en egen, langt strengere kvote enn REST (i størrelsesorden titalls
forespørsler per minutt, ikke 5000/t). Dette er ikke en cachedetalj som kan
utsettes; det kan diktere hele arkitekturen.

## Vurder
- Verifiser gjeldende Search API-kvote mot GitHub-dokumentasjonen (ikke gjett)
- Skal merge-historikk hentes synkront i webhooken, eller asynkront med "vurdering oppdateres"-mønster?
- TTL på bidragsyterstatistikk: hvor gammel kan den være før den er misvisende?
- Conditional requests (ETag) — hvor mye hjelper det faktisk på search?
- Degradert modus: hva poster appen når kvoten er brukt opp? (Må ikke bli et falskt negativt signal)
- Trengs kø (BullMQ + Redis) allerede fra Sprint 2, eller holder in-process?

## Ferdig når
`docs/adr/004-rate-limits.md` er committet med en konkret budsjettberegning:
forespørsler per PR-evaluering, og hvor mange PR-er/time det tåler per installasjon.
EOF

mkissue "Registrer GitHub App (dev-instans)" "$M0" "type:infra,area:webhook,prio:must" <<'EOF'
## Oppgaver
- [ ] Opprett GitHub App med minimale permissions: Pull requests (read/write), Checks (write), Issues (read), Contents (read), Metadata (read)
- [ ] Abonner på events: `pull_request`, `check_suite`, `installation`
- [ ] Generer private key, lagre trygt (aldri i repo)
- [ ] Dokumenter alle nødvendige env-variabler i `.env.example`
- [ ] Installer på eget testrepo

## Ferdig når
Appen finnes, `.env.example` er committet, og permissions er dokumentert i
`docs/design.md` med begrunnelse for hver enkelt.
EOF

mkissue "Repo-oppsett: lisens, README-skjelett og issue-templates" "$M0" "type:docs,prio:must" <<'EOF'
## Oppgaver
- [ ] MIT-lisens
- [ ] README-skjelett: hva, hvorfor, status (tydelig merket som under utvikling)
- [ ] `.github/ISSUE_TEMPLATE/` — bug, feature, false positive report
- [ ] CONTRIBUTING.md med egen AI-policy (litt selvironi er lov)
- [ ] `.gitignore`, `.editorconfig`, `.nvmrc`

## Merk
"False positive report" som egen issue-template er ikke pynt — det er den viktigste
tilbakemeldingskanalen prosjektet har, gitt kjerneprinsipp 1.

## Ferdig når
Alle filer er committet og issue-templates vises riktig i GitHub-UI.
EOF

mkissue "CI-skjelett som kjører grønt" "$M0" "type:infra,prio:must" <<'EOF'
## Hvorfor
CI skal være på plass før det finnes kode å bryte.

## Oppgaver
- [ ] TypeScript-prosjekt initialisert (strict mode)
- [ ] ESLint + Prettier
- [ ] Vitest eller Jest med én triviell test
- [ ] GitHub Actions: lint, typecheck, test ved push og PR
- [ ] Status badge i README

## Ferdig når
Workflow kjører grønt på main.
EOF

mkissue "Kontakt 3–5 maintainere for lettvekts validering" "$M0" "type:research,prio:optional" <<'EOF'
**[OPTIONAL]** — blokkerer ikke Sprint 1.

## Hvorfor
Ett konkret svar fra en ekte maintainer er mer verdt enn ti timer gjetting.
Disse personene er dessuten de mest sannsynlige første installasjonene i Sprint 7.

## Oppgaver
- [ ] Plukk maintainere fra research-notatene som har uttrykt frustrasjon offentlig
- [ ] Kort, konkret melding: "hvilke signaler ville spart deg mest tid?" — ikke pitch
- [ ] Noter svar i `docs/research-notes.md`
- [ ] Spør om de vil varsles når verktøyet er klart

## Ferdig når
Minst 3 er kontaktet og svar er notert (eller manglende svar er notert).
EOF

# =============================================================================
# SPRINT 1
# =============================================================================
section "Sprint 1 — Skjelett og infra"

mkissue "Probot-app som mottar pull_request.opened" "$M1" "type:feature,area:webhook,prio:must" <<'EOF'
## Oppgaver
- [ ] Probot-app i TypeScript per ADR-001
- [ ] Håndter `pull_request.opened` og logg payload strukturert
- [ ] Håndter `installation.created` / `.deleted` (logg foreløpig)
- [ ] Webhook-signaturverifisering bekreftet å fungere
- [ ] Unit-test av handleren med mocket payload-fixture

## Ferdig når
Lokal kjøring med Smee/ngrok viser at en PR i testrepoet trigger handleren.
EOF

mkissue "Strukturert logging og health-endpoint" "$M1" "type:infra,prio:must" <<'EOF'
## Oppgaver
- [ ] pino med JSON-output i produksjon, pretty lokalt
- [ ] Korrelasjons-ID per webhook-leveranse (bruk `X-GitHub-Delivery`)
- [ ] Aldri logg private key eller tokens — verifiser med en test
- [ ] `GET /health` som svarer 200 med versjon og uptime

## Ferdig når
Health-endepunktet svarer i produksjon og logger er lesbare med `jq`.
EOF

mkissue "Dockerfile og Docker Compose (app + Postgres)" "$M1" "type:infra,area:db,prio:must" <<'EOF'
## Oppgaver
- [ ] Multi-stage Dockerfile, non-root bruker, slankt sluttimage
- [ ] `docker-compose.yml`: app + Postgres med navngitt volum
- [ ] Postgres tas med selv om DB ikke brukes før Sprint 3 — infra skal være komplett
- [ ] `docker-compose up` fungerer fra rent checkout med kun `.env` fylt ut

## Ferdig når
En fersk klone kjører med ett kommando, dokumentert i CONTRIBUTING.md.
EOF

mkissue "CI: lint, typecheck, test og docker build" "$M1" "type:infra,prio:must" <<'EOF'
## Oppgaver
- [ ] Utvid Sprint 0-workflowen med docker build
- [ ] Cache npm og docker layers
- [ ] Publiser image til GHCR ved push til main
- [ ] Tagg image med commit-SHA, ikke bare `latest`

## Ferdig når
Push til main produserer et tagget image i GHCR.
EOF

mkissue "Deploy-workflow til Hetzner" "$M1" "type:infra,prio:must" <<'EOF'
## Oppgaver
- [ ] GitHub Actions deploy-jobb: SSH, pull nytt image, restart via compose
- [ ] Secrets i GitHub Actions, ikke i repo
- [ ] Deploy trigges kun fra main og kun etter grønn CI
- [ ] Rollback dokumentert: hvordan gå tilbake til forrige SHA

## Ferdig når
En merge til main havner automatisk i produksjon, og rollback er testet én gang.
EOF

mkissue "Hetzner VPS med reverse proxy og HTTPS" "$M1" "type:infra,prio:must" <<'EOF'
## Oppgaver
- [ ] VPS provisjonert, SSH-nøkkelbasert innlogging, passordlogin av
- [ ] Brannmur: kun 22, 80, 443
- [ ] Caddy eller nginx med automatisk TLS
- [ ] Domene eller subdomene pekt mot serveren
- [ ] Webhook-URL registrert i GitHub App-innstillingene
- [ ] Automatiske sikkerhetsoppdateringer aktivert

## Ferdig når
`https://<domene>/health` svarer 200 med gyldig sertifikat, og en PR i testrepoet
trigger appen i produksjon — dette er sprintens definisjon av ferdig.
EOF

mkissue "Dokumenter lokal webhook-utvikling med Smee" "$M1" "type:docs,prio:optional" <<'EOF'
**[OPTIONAL]**

## Oppgaver
- [ ] Smee.io eller ngrok-oppsett beskrevet steg for steg i CONTRIBUTING.md
- [ ] Separat dev-GitHub App så produksjon ikke forstyrres
- [ ] Payload-fixtures kan spilles av på nytt lokalt uten GitHub

## Ferdig når
En ny bidragsyter kan følge oppskriften og motta en webhook lokalt.
EOF

# =============================================================================
# SPRINT 2
# =============================================================================
section "Sprint 2 — Scoring-motor v1"

mkissue "Signal-rammeverk: kontrakt, registry og delt context" "$M2" "type:feature,area:scoring,prio:must" <<'EOF'
## Hvorfor
Må på plass før enkeltsignalene, ellers gjør hvert signal sine egne API-kall og
rate limit-budsjettet fra ADR-004 sprekker umiddelbart.

## Oppgaver
- [ ] `SignalResult`-type: verdi, normalisert bidrag, menneskelesbar forklaring, konfidens
- [ ] `SignalContext`: forhåndshentet PR, diff-statistikk, bidragsyterdata, repo-konfig
- [ ] Registry der signaler registreres og kan skrus av enkeltvis
- [ ] Hvert signal er en ren funksjon uten egne nettverkskall — all henting skjer i context-bygging
- [ ] Ett signal som feiler skal ikke velte hele evalueringen (isoler og logg)

## Ferdig når
Rammeverket er testet med to dummy-signaler, og en feilende dummy beviser isolasjonen.
EOF

mkissue "Signal: account_age" "$M2" "type:feature,area:signals,prio:must" <<'EOF'
Konto yngre enn ~30 dager gir negativt bidrag.

## Oppgaver
- [ ] Implementér som ren funksjon mot context
- [ ] Glidende skala, ikke hard terskel — en konto på 29 dager er ikke kategorisk verre enn 31
- [ ] Forklaringstekst: "New account (18 days)" — nøytral, faktabasert

## Ferdig når
Unit-tester dekker: ny konto, gammel konto, og grensetilfellet rundt terskelen.
EOF

mkissue "Signal: merge_history via Search API" "$M2" "type:feature,area:signals,prio:must" <<'EOF'
Antall mergede PR-er på tvers av GitHub. Sterkt positivt bidrag.

## Hvorfor dette er den vanskeligste
Search API har egen, streng kvote. Følg strategien fra ADR-004 — ikke improviser her.

## Oppgaver
- [ ] Query mot Search API for mergede PR-er per bruker
- [ ] Respekter budsjettet fra ADR-004; degradert modus når kvoten er nær oppbrukt
- [ ] Degradert modus gir konfidens `low` og påvirker ikke score negativt
- [ ] Cache i minne inntil Sprint 3 gir persistent cache
- [ ] Tester med mocket Octokit: mange merges, ingen merges, rate limit truffet

## Ferdig når
Signalet fungerer, og testen for "rate limit truffet" beviser at utfallet blir
nøytralt og ikke negativt.
EOF

mkissue "Signal: merge_rate" "$M2" "type:feature,area:signals,prio:must" <<'EOF'
`merged / (merged + closed-unmerged)`. Lav rate kombinert med høyt volum er negativt.

## Oppgaver
- [ ] Beregn kun når totalvolumet er stort nok til å være meningsfullt
- [ ] Lavt volum gir nøytralt utfall, ikke negativt — 1 av 2 lukket sier ingenting
- [ ] Gjenbruk samme Search API-oppslag som `merge_history` (ikke to kall)

## Ferdig når
Unit-tester dekker høyt volum/lav rate, høyt volum/høy rate, og lavt volum.
EOF

mkissue "Signal: profile_signal" "$M2" "type:feature,area:signals,prio:optional" <<'EOF'
**[OPTIONAL — svakt signal]**

Tom profil, ingen egne repos.

## Vurder om dette signalet er verdt å ha i det hele tatt
Mange kompetente utviklere har tom GitHub-profil — særlig folk som jobber
bak firmabrannmurer, eller som nettopp har byttet konto. Signalet korrelerer
trolig mer med personlighet enn med kvalitet, og det rammer akkurat den gruppen
kjerneprinsipp 1 skal beskytte.

## Oppgaver
- [ ] Vurder eksplisitt om signalet skal droppes — lukk gjerne issuen med den begrunnelsen
- [ ] Hvis det beholdes: svært lav vekt, og aldri alene nok til å endre tier
- [ ] Forklaringsteksten må ikke antyde noe om personen

## Ferdig når
Signalet er implementert med lav vekt, eller issuen er lukket med skriftlig
begrunnelse for hvorfor det ble droppet.
EOF

mkissue "Signal: velocity" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Tid fra fork eller første interaksjon til PR åpnet, relativt til diff-størrelse.

## Kjent svakhet — les før implementasjon
Fork-tidspunkt er upålitelig: mange forker måneder før de bidrar, og PR-er fra
branches i samme repo har ingen fork i det hele tatt. Signalet må rapportere
lav konfidens når fork-data mangler eller er gammelt, i stedet for å gjette.

## Oppgaver
- [ ] Hent fork-opprettelsestidspunkt der det finnes
- [ ] Fall tilbake til første observerte interaksjon i repoet
- [ ] Ingen brukbar referansetid → nøytralt utfall, konfidens `low`
- [ ] Normalisér mot diff-størrelse: 600 linjer på 4 minutter er noe annet enn 6 linjer
- [ ] Tester inkludert fallback-tilfellene

## Ferdig når
Signalet gir nøytralt utfall i alle tilfeller der referansetiden er ukjent.
EOF

mkissue "Signal: shotgun" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Antall PR-er fra samme bruker i urelaterte repos siste 24 timer.

## Oppgaver
- [ ] Tell nylige PR-er på tvers av repos (deler Search API-budsjett — koordiner med ADR-004)
- [ ] Definer "urelatert": ulik eier og ingen felles språk/topic er et rimelig utgangspunkt
- [ ] Legitime tilfeller må ikke straffes: dependency-oppdateringer, typo-fikser, oversettelser, Hacktoberfest-lignende koordinerte bidrag
- [ ] Terskel høyt nok til at aktive bidragsytere ikke rammes

## Ferdig når
Testene inkluderer minst ett legitimt høyvolum-tilfelle som IKKE flagges.
EOF

mkissue "Signal: issue_linkage" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Refererer PR-en en faktisk åpen issue i repoet? Svakt negativt hvis ikke.

## Oppgaver
- [ ] Parse `Fixes #N`, `Closes #N`, og rene `#N`-referanser i tittel og body
- [ ] Verifiser at issuen faktisk finnes og er åpen i dette repoet
- [ ] Bevisst svak vekt — mange gode PR-er refererer ingen issue
- [ ] Ekstra svak vekt hvis repoet ikke krever issue-referanse

## Ferdig når
Tester dekker: gyldig referanse, referanse til lukket issue, referanse til
ikke-eksisterende issue, ingen referanse.
EOF

mkissue "Signal: first_interaction" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Har brukeren noen gang kommentert eller åpnet issue i dette repoet før PR-en?

## Viktig
Dette er signalet med høyest risiko for å ramme ekte nybegynnere. Alene skal det
aldri kunne dytte noen til 🔴 — kun i kombinasjon med stor diff.

## Oppgaver
- [ ] Sjekk tidligere aktivitet i repoet
- [ ] Vektes kun sammen med diff-størrelse, aldri isolert
- [ ] Forklaringstekst må være innbydende: "First contribution to this repo", ikke noe som antyder mistanke

## Ferdig når
Test beviser at en førstegangsbidragsyter med liten, ryddig PR havner i 🟢 eller 🟡 — aldri 🔴.
EOF

mkissue "Signal: diff_shape" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Formen på diffen — ikke innholdet, og eksplisitt ikke "AI-deteksjon".

## Oppgaver
- [ ] Forhold mellom dokumentasjon/kommentarer og faktisk kode
- [ ] Total diff-størrelse med rimelige terskler
- [ ] Antall urelaterte filer berørt
- [ ] Ekskludér genererte filer og lockfiler fra beregningen (`package-lock.json`, `dist/` osv.)
- [ ] Håndter store, legitime tilfeller: formatering, refactor, generert kode

## Ferdig når
Tester inkluderer en stor legitim refactor som ikke flagges.
EOF

mkissue "Signal: test_tampering" "$M2" "type:feature,area:signals,prio:must" <<'EOF'
Endrer PR-en eksisterende tester slik at de blir grønne? Sterkt negativt.

## Hvorfor dette er prioritert høyest av innholdssignalene
Dette er det mest entydige signalet i hele settet. Å svekke en eksisterende
assertion for å få CI grønn er nesten aldri legitimt uten forklaring — i motsetning
til `velocity` og `diff_shape`, som begge har mange uskyldige forklaringer.

## Oppgaver
- [ ] Identifiser testfiler ut fra repoets konvensjoner, ikke bare `*.test.*`
- [ ] Skill mellom: nye tester (positivt), endrede tester (mistenkelig), slettede tester (sterkt mistenkelig)
- [ ] Se etter svekkede assertions, `skip`/`only`, og fjernede test-caser
- [ ] Legitimt unntak: PR-en endrer også kildekoden testen dekker

## Ferdig når
Tester dekker: kun slettede tester, svekket assertion, og legitim samtidig
endring av kode og test.
EOF

mkissue "Signal: template_compliance" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Er PR-templaten fylt ut, hvis repoet har en?

## Oppgaver
- [ ] Les repoets PR-template fra `.github/`
- [ ] Sammenlign PR-body mot templaten — er seksjonene besvart eller står placeholder-teksten igjen?
- [ ] Ingen template i repoet → signalet er ikke aktuelt, ikke nøytralt-med-vekt
- [ ] Svak vekt

## Ferdig når
Tester dekker: ingen template, utfylt template, uendret placeholder-tekst.
EOF

mkissue "Signal: ci_status" "$M2" "type:feature,area:signals,prio:should" <<'EOF'
Feilende checks er et negativt signal.

## Oppgaver
- [ ] Hent check runs for `head_sha`
- [ ] Skill mellom "feiler", "kjører fortsatt" og "ingen checks konfigurert"
- [ ] Kjører fortsatt → nøytralt, og evalueringen bør kunne oppdateres når checks er ferdige
- [ ] Ikke la vår egen check run telle med i beregningen

## Ferdig når
Tester dekker alle fire tilstandene, inkludert selv-eksklusjon.
EOF

mkissue "Scoring-motor: vektet aggregering til score og tier" "$M2" "type:feature,area:scoring,prio:must" <<'EOF'
## Oppgaver
- [ ] Aggregér `SignalResult`-er til samlet score per ADR-003
- [ ] Vekter i konfigfil, aldri hardkodet
- [ ] `engine_version`-konstant følger med hver evaluering
- [ ] Tier-terskler: 🟢 trusted / 🟡 review-with-care / 🔴 high-risk
- [ ] Signaler med lav konfidens vektes ned automatisk
- [ ] Manglende signaler senker aldri scoren — kaldstart er nøytralt
- [ ] Snapshot-tester på representative signalkombinasjoner

## Ferdig når
Motoren er dekket av tester, og en evaluering der halvparten av signalene
mangler gir 🟡, ikke 🔴.
EOF

mkissue "Output: GitHub check run med forklaring" "$M2" "type:feature,area:webhook,prio:must" <<'EOF'
## Oppgaver
- [ ] Post check run med tier i tittelen og signalforklaring i summary
- [ ] Følg formatet fra prosjektdokumentet seksjon 7
- [ ] Alltid med: "These are behavioral signals, not a verdict" + lenke til metodikk
- [ ] Check run-konklusjon skal være `neutral`, aldri `failure` — verktøyet blokkerer ikke merge
- [ ] Konfigurerbart: check run, kommentar, eller begge
- [ ] Kommentarmodus må oppdatere eksisterende kommentar, ikke spamme nye

## Språksjekk før lukking
Les gjennom hver eneste brukervendte streng mot ordbruk-lista fra Sprint 0.
Ingen formulering skal antyde at bidragsyteren er uærlig.

## Ferdig når
Check run vises korrekt på en ekte PR i testrepoet.
EOF

mkissue "Testrepo med simulerte slop-mønstre" "$M2" "type:test,prio:must" <<'EOF'
## Hvorfor
Uten en kontrollert referanse er det umulig å si om justering av vekter gjorde
noe bedre eller verre.

## Oppgaver
- [ ] Fixtures for: rask fork-til-PR med kjempediff, shotgun-konto, test-tampering, PR uten issue-referanse
- [ ] Like viktig — fixtures for ekte bidrag: liten typo-fiks fra ny konto, stor legitim refactor fra kjent bidragsyter, dependency-bump
- [ ] Forventet tier dokumentert per fixture
- [ ] Kjøres som e2e i CI

## Ferdig når
Alle fixtures gir forventet tier, og ingen av de legitime havner i 🔴.
EOF

mkissue "Integrasjonstest av motoren med mocket Octokit" "$M2" "type:test,prio:must" <<'EOF'
## Oppgaver
- [ ] nock eller msw for GitHub API-mocks
- [ ] Full flyt: webhook-payload inn, check run ut
- [ ] Feilscenarier: API-timeout, 404 på bruker, rate limit, ugyldig payload
- [ ] Verifiser antall API-kall per evaluering mot budsjettet i ADR-004 — la testen feile hvis det overskrides

## Ferdig når
Integrasjonstestene er grønne i CI, inkludert budsjett-assertionen.
EOF

mkissue "Per-repo-konfigurasjon via .mergewatch.yml" "$M2" "type:feature,area:scoring,prio:optional" <<'EOF'
**[OPTIONAL]** — motoren fungerer med standardvekter uten denne.

## Oppgaver
- [ ] Les `.mergewatch.yml` fra target-repoets default branch
- [ ] Overstyrbart: vekter, tier-terskler, output-modus, avskrudde signaler
- [ ] Skjemavalidering med tydelig feilmelding ved ugyldig konfig
- [ ] Ugyldig konfig → fall tilbake til standard og si fra i check run, ikke stille feil
- [ ] Cache konfigurasjonen, ikke hent per PR

## Ferdig når
Et testrepo med egen konfig får synlig annerledes vekting.
EOF

# =============================================================================
# SPRINT 3–7 (paraply-issues)
# =============================================================================
section "Sprint 3–7 — paraply-issues"

mkissue "Sprint 3: Persistens og historikk" "$M3" "type:epic,area:db,prio:must" <<'EOF'
**Mål:** Appen husker. Grunnlaget for rykte.

Brytes opp i enkelt-issues når Sprint 2 er deployet og grønn.

## Leveranser
- [ ] Postgres-skjema per prosjektdokumentet seksjon 8, med migrasjoner
- [ ] Lagre alle evalueringer med råsignaler (jsonb), score og `engine_version`
- [ ] Persistent cache av bidragsyterstatistikk med TTL og conditional requests
- [ ] Re-evaluering ved `pull_request.synchronize`
- [ ] Migrasjoner kjører i CI
- [ ] **[OPTIONAL]** Testcontainers for integrasjonstester mot ekte Postgres
- [ ] **[OPTIONAL]** Backfill-kommando: evaluer åpne PR-er ved installasjon

## Forslag til endring av rekkefølgen
Vurder å legge inn "installer på ett eksternt repo" her, ikke i Sprint 7.
Etter Sprint 3 er produktet reelt brukbart, og ekte tilbakemelding før dashbordet
bygges er langt mer verdt enn tilbakemelding etterpå. Dashbordet blir også bedre
når det bygges på ekte data.

## Ferdig når
Evalueringer persisteres, cachen reduserer API-kall målbart (tallfest det),
og migrasjoner kjører i CI.
EOF

mkissue "Sprint 4: Cross-repo-rykte" "$M4" "type:epic,area:scoring,prio:should" <<'EOF'
**Mål:** Tillit som følger bidragsyteren.

## Leveranser
- [ ] Aggregert bidragsyterprofil på tvers av installasjoner og global GitHub-historikk
- [ ] Ryktescore som eget, tungt vektet signal
- [ ] Kaldstart eksplisitt håndtert: ingen historikk er nøytralt, ikke negativt
- [ ] `docs/methodology.md` — offentlig metodikk
- [ ] **[OPTIONAL]** Offentlig profil-URL per bidragsyter

## Ærlighet om verdien på dette stadiet
Med få installasjoner finnes det knapt kryss-installasjonsdata. I praksis er
dette først og fremst global GitHub-historikk pakket pent inn. Det er fint —
arkitekturen er reell og verdt å bygge — men ikke beskriv det som en
nettverkseffekt i README før tallene faktisk støtter det. Overselging her er
den enkleste måten å miste troverdighet i et intervju.

## Ferdig når
Samme bidragsyter får konsistent vurdering på tvers av to ulike repos,
og kaldstart-caset er dekket av test.
EOF

mkissue "Sprint 5: Dashbord" "$M5" "type:epic,area:dashboard,prio:should" <<'EOF'
**Mål:** Utstillingsvindu. Lite og pent, ikke stort.

## Leveranser
- [ ] React + Vite, GitHub OAuth (kun lesing av egne installasjoner)
- [ ] Maintainer-visning: PR-kø sortert på tier, drill-down til signalforklaring
- [ ] Bidragsyter-visning: egen profil og historikk
- [ ] **[OPTIONAL]** Statistikk: vurderte PR-er per uke, tier-fordeling
- [ ] **[OPTIONAL]** Konfig-UI for `.mergewatch.yml`

## Scope-vakt
Dashbordet er det enkleste stedet for scope creep i hele prosjektet. Alt som
ligner sosiale funksjoner, gamification eller matching hører hjemme i backlog —
se seksjon 3 i prosjektdokumentet.

## Ferdig når
En maintainer kan logge inn og se køen sin i produksjon.
EOF

mkissue "Sprint 6: AI-laget" "$M6" "type:epic,area:ai,prio:optional" <<'EOF'
**[HELE SPRINTEN OPTIONAL]**

**Mål:** LLM som topping, med belte og bukseseler.

## Leveranser
- [ ] Relevanssjekk: adresserer PR-en faktisk issuen den refererer? Én vurdering per `head_sha`, cachet
- [ ] PR-sammendrag i triage-kommentaren
- [ ] Hard kostnadsgrense per installasjon per måned + global kill switch
- [ ] Kostnad logges per kall i `ai_reviews`
- [ ] Feature-flag per repo, default av

## Prinsipp
AI-vurderingen skal presenteres som separat og valgfri kontekst, aldri blandet
inn i den deterministiske scoren. Hele salgsargumentet for verktøyet er at
scoren er forklarbar.

## Ferdig når
AI-vurdering vises for opt-in-repos, og en test som simulerer overforbruk
beviser at kostnadstaket faktisk stopper kallene.
EOF

mkissue "Sprint 7: Polish og lansering" "$M7" "type:epic,type:docs,prio:must" <<'EOF'
**Mål:** Fra "kjører" til "presentabelt og i bruk".

## Leveranser
- [ ] README: arkitekturdiagram (mermaid), signalmetodikk, "hvorfor ikke AI-deteksjon", installasjonsguide, skjermbilder
- [ ] Rydd issues, sett opp roadmap, ferdigstill CONTRIBUTING.md
- [ ] Publiser GitHub App offentlig (**[OPTIONAL]** marketplace-listing)
- [ ] Lansering: GitHub Community-diskusjonen (still spørsmål, ikke selg), Show HN, r/opensource
- [ ] Installert på minst ett eksternt repo
- [ ] **[OPTIONAL]** "Lessons learned"-bloggpost

## Suksesskriterier fra prosjektdokumentet seksjon 4
- [ ] Deployet og kjørende
- [ ] Installert på minst 1 eksternt repo
- [ ] Tester på flere nivåer (unit + integrasjon + e2e)
- [ ] README med arkitektur og signalforklaring
- [ ] Én målbar setning til intervju: "Installert på X repos, vurdert Y pull requests"

## Ferdig når
Alle minimumskriteriene over er krysset av.
EOF

# =============================================================================

section "Ferdig"
if [[ $DRY_RUN == 1 ]]; then
  log "Dette var en dry run. Kjør uten --dry-run for å opprette."
else
  log "Se resultatet: gh issue list --repo $REPO"
  log "Milestones:    https://github.com/$REPO/milestones"
fi
