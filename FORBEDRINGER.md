# Forbedringsplan

Prioritert liste fra gjennomgang 2026-07-02. Vi tar punktene sammen, ett om
gangen, med forklaring underveis (læringspoeng i kursiv). Kryss av etter hvert.

Anbefalt rekkefølge: 1 → 2 → 3 (reelle feil), så 4 (rydding), så 5 (modell).
Gjenstående (per 2026-07-15): 7 (læringsprosjekter: `targets` og `testthat` —
filstruktur-delen ble gjort i punkt 13) når som helst.

## 1. [x] Train/serve-skew i regex-reglene (bug)
Regex-reglene for `kategorisert` er ulike i trening (`dataklargjoring.R`:
`lån|kreditt`, uten joker) og prediksjon (`dataklargjoring_func.R`: bare `lån`,
med joker). Modellen bruker featuren, så avviket gir inkonsistente prediksjoner.
Fiks: la `dataklargjoring.R` gjenbruke `dataklargjoring()` fra funksjonsfilen,
og legg bare til det treningsspesifikke (kategori-kolonnen, ev. TF-IDF) etterpå.
*Læringspoeng: all featurebygging i én felles funksjon som begge løp kaller.*

**Gjort 2026-07-03:** `dataklargjoring()` håndterer nå begge løp
(`colnames[1:18]`, `any_of("kategori")`), `dataklargjoring.R` krympet til det
treningsspesifikke, og modellen er retrent (test-accuracy 0,816 — uendret,
som ventet: skew-en var usynlig i offline-evaluering). Regex-fasit: `joker`
med, `kreditt` bevisst utelatt. TF-IDF ute av begge løp (avgjøres i punkt 5).

## 2. [x] Fjern `rm(list = ls())` fra filer som sources
Gjelder `dataklargjoring_func.R`, `kombiner_data.R`, `predikert_data.R`,
`modell.R`, `deskriptiv_statistikk.R`. Tømmer miljøet til den som sourcer.
*Læringspoeng: et skript skal aldri rydde i kallerens miljø; funksjonsfiler
skal bare definere funksjoner.*

**Gjort 2026-07-03:** fjernet fra alle fem filer, kommentar i
`dataklargjoring.R` oppdatert. Verifisert med full `Rscript kjorefil.R` i
fersk sesjon. Ren tilstand ved behov: fersk R-sesjon (Ctrl+Shift+F10 /
Rscript), ikke `rm()`. NB: kjøringen avdekket at prediksjonen coercer ukjente
`type`-nivåer («cash», «Omkostning») til NA — se punkt 5.

## 3. [x] Robusthet i `kombiner_data.R`
a) Flere filer i `ny_data/` krasjer `read_excel()` (koden subsetter ikke til
første fil slik kommentaren sier).
b) `file.remove()` sletter bankeksporten før den kombinerte fila er lagret.
*Læringspoeng: destruktive operasjoner sist, etter at resultatet er trygt lagret.*

**Gjort 2026-07-03:** a) flere filer gir nå eksplisitt `stop()` med beskjed
(valgt fremfor å behandle alle — merk at `kombiner()` bare dedupliserer to
kilder, så flerfilsstøtte ville krevd `purrr::reduce()`). b) `file.remove()`
flyttet til etter `write_rds()`; feiler lagringen, avbrytes skriptet før
slettingen. Testet: to dummyfiler → stopp, tom mappe → melding. Happy path
(én fil) er kun omflytting — verifiseres ved neste ekte bankeksport.

## 4. [x] Rydd pakkelastingen i `.Rprofile`
Bytt til eksplisitte `library()`-kall øverst i hvert skript. Da kan
`Hjelpefil_for_snapshot.R` slettes, R starter raskere, pakkemaskering
(`filter()`-konflikter m.m.) forsvinner, og ubrukte pakker (`tree`, `ISLR2`,
`vip`, `PxWebApiData`, `jsonlite`, `httr`?) kan lukes ut av lockfilen.
*Læringspoeng: hvert skript bør deklarere sine egne avhengigheter.*

**Delvis gjort 2026-07-02:** renv satt til `snapshot.type = "all"`
(`renv/settings.json`), så `renv::status()` er i synk og vanlig
`renv::snapshot()` er trygg. Rotårsaken vi fant: hjelpefilen var gitignored,
og renv respekterer `.gitignore` ved kodeskanning — den virket aldri.
Ved fullføring av dette punktet: vurder å bytte tilbake til implicit-modus,
da holder renv lockfilen slank automatisk.

**Gjort 2026-07-03:** granulære `library()`-kall øverst i alle .R-filer og i
en `context: setup`-chunk i dashbordet (setup kjøres både ved rendring og
shiny-serverstart). `.Rprofile` beholder kun renv-aktivering, encoding og
locale. `Hjelpefil_for_snapshot.R` slettet (også fra `.gitignore`). Motorene
`rpart`/`ranger` lastes eksplisitt — renv-skanningen ser ikke
`set_engine("ranger")`, så uten `library()` ville de falt ut av lockfilen.
renv byttet til implicit-modus; lockfilen krympet 198 → 154 pakker (ute:
tree, ISLR2, vip, PxWebApiData, httr, jsonlite, tm, quarto m.fl. — de ligger
fortsatt installert i biblioteket, så tm kan gjenopplives i punkt 5 uten
reinstallasjon). Verifisert i ferske sesjoner: `Rscript kjorefil.R`,
`Rscript dataklargjoring.R`, `quarto render budsjettdash.qmd`,
`renv::status()` ren. `modell.R` er kun røyk-testet (pakkene laster) — full
retrening var unødvendig siden bare toppen av fila er endret.

## 5. [x] Modell: overfitting og død kode
- Se per-kategori-metrikker (`conf_mat`) — accuracy skjuler at småkategorier sliter.
- Bruk `last_fit()` for ryddig sluttevaluering.
- Bestem TF-IDF: brukes ikke av modellen i dag (kun `type`, `Belop_ut`,
  `dag_mnd`, `kategorisert`) — enten ta tekstfeatures ordentlig i bruk
  (trolig største løft) eller slett koden.
- Sjekk at prediksjon tåler nye `type`-nivåer og `NA` i `kategorisert`
  (f.eks. `step_unknown`/`step_novel` i recipe).

**Gjort 2026-07-06:** Diagnostikk først: accuracy 0,816 skjulte «annet» og
«mat ute» på 50 % recall (forveksles med «mat» — trenger tekstfeatures,
punkt 8); «sparing» (6 rader totalt) finnes ikke i testsettet (49 rader —
±1 rad = 2 pp, all evaluering er støyete). Overfitting avkreftet:
CV-estimat 0,867 ± 0,025 vs test 0,816 er statistisk samme tall — det gamle
0,93 var trenings-accuracy, som alltid er oppblåst for en random forest.
Robusthet: `step_novel` + `step_unknown` i recipe-en gjør NA i
`kategorisert` (34 % av radene) og nye `type`-nivåer til egne nivåer med
gyldig prediksjon (merk: hardhat coercer nye faktornivåer til NA *før*
recipe-en kjører, så i praksis fanger `step_unknown` dem — «Novel
levels»-warningen består som informativt varsel). Evaluering: `last_fit()`
+ fast per-kategori-utskrift (conf_mat, recall/precision) i `modell.R`;
lagret modell retrenes på alle 325 rader etter evalueringen — testtallet
gjelder som forsiktig estimat, ny ærlig måling krever ferske kategoriserte
data. TF-IDF-beslutningen bevisst utsatt: koden står urørt til punkt 8
avgjør om LLM-features erstatter den.

## 6. [x] Småting (ved anledning)
- ~~`deskriptiv_statistikk.R`: hardkodet dato `"2025-10-01"`, `left_join` uten eksplisitt `by`.~~
- ~~Dashbordet leser `df_med_pred.xlsx` og gjentar filtrene to steder — samle i én reactive.~~
- ~~Blandet filnavn-konvensjon (`Hjelpefil_for_snapshot.R` vs `kjorefil.R`).~~
- ~~Ev. README.md for GitHub-visning.~~

**Gjort 2026-07-04:** `deskriptiv_statistikk.R` slettet — overflødig etter
dashbordet, og faktisk-vs-predikert-analysen dekkes bedre av
per-kategori-metrikkene i punkt 5. Filnavn-punktet løste seg i punkt 4 da
`Hjelpefil_for_snapshot.R` ble slettet. Dashbord-innlesingen samlet i
`context: setup`-chunken (kjøres både ved rendring og serverstart) fremfor
en reactive — dataene avhenger ikke av input, og Excel-fila leses ikke
lenger på nytt ved hver input-endring. Verifisert med render + `quarto
serve`. README.md skrevet (destillert fra CLAUDE.md, uten interne notater).

## 7. [ ] Læringsprosjekter (valgfritt)
- `targets`-pakken som erstatning for pipelinen i `kjor_prediksjonslop.sh`
  (dependency-graf som hopper over uendrede steg).
- `testthat`-tester for `hent_kpi()` og `dataklargjoring()`.
- ~~Omstrukturere filstrukturen (lagt til 2026-07-12): konvensjonen er `R/` for
  funksjonsfiler, skript i rot eller `scripts/`, data i `data/` med
  undermapper.~~ **Gjort 2026-07-15 sammen med punkt 13** (se der). Koblingen
  til targets viste seg å peke *motsatt* vei enn antatt: targets-konvensjonen
  er nettopp funksjoner i `R/` og en `_targets.R` i rot, så strukturen ligger
  nå klar for et ev. targets-eksperiment — ingenting må flyttes to ganger.

**Status 2026-07-24 (testthat påbegynt):** testthat satt opp i standalone-
modus (ikke pakke) under `tests/testthat/`: `setup.R` sourcer `R/funksjoner.R`,
`helper-mock.R` gir en enkel `lokal_mock()` (`local_mocked_bindings()` krever
pkgload/pakke og virker ikke i et rent source()-prosjekt). Tester skrevet for
`kombiner()` (4 scenarioer: dedup beholder df1, interne duplikater bevart, df1
vinner ved kollisjon, idempotens) og alle tre grenene i `hent_kpi()` (API oppe
→ cache skrives; nede + cache → warning + fallback; nede uten cache → stop) —
sistnevnte ved å mocke `hent_kpi_fra_ssb()` og peke `cache_fil` på en
`tempfile()`, så nettet og den ekte cachen aldri røres. Kjøres med
`Rscript -e 'testthat::test_dir("tests/testthat")'` (13 PASS). Gjenstår i
punkt 7: tester for de rene delene av `dataklargjoring()`, og
targets-eksperimentet.
*Læringspoeng: mocking er ikke magi — da de pakkeorienterte verktøyene sviktet
i et source()-prosjekt, satt vi igjen med tre linjer (lagre original → bytt
binding → sett tilbake), som* er *mocking. Og en injisert `cache_fil` +
utskilt nett-kall gjorde `hent_kpi()` testbar uten mock-tunge triks — design
for testbarhet er som regel bare å ikke hardkode avhengighetene.*

## 8. [x] Tekstfeatures med LLM (mall-pakken)
Utnytt `beskrivelse` med `llm_classify()` fra mall
(https://mlverse.github.io/mall/) via lokal Ollama-modell — dataene forblir på
maskinen. 16 GB RAM → 7–8B-modell er komfortabelt (f.eks. `qwen2.5:7b`; test
også `gemma3:4b` — halve tiden hvis den treffer like godt). GPU (Lucienne)
støttes ikke, så ren CPU-inferens: ~10–20 min for full historikk første gang,
deretter bare nye rader takket være mall-cachen.

**Steg 1 — valideringseksperiment (før noe endres):** kjør `llm_classify()`
på `beskrivelse` i treningsfila og mål treff mot fasit-`kategori`, totalt og
per kategori. Baselines: regex-reglene og dagens RF (test-accuracy 0,816).

**Steg 2 — hvis løftet er reelt:** LLM-en skal være en **feature, ikke en
egen modell** (avklart 2026-07-06): `llm_classify()` erstatter regex-en som
kilde for `kategorisert` *inne i* `dataklargjoring()` (felles for begge løp —
jf. punkt 1), og random forest tar fortsatt sluttavgjørelsen med
LLM-kategorien sammen med `type`, `Belop_ut` og `dag_mnd`. Slik kombineres
tekstsignalet med beløp/dato/type, og feil fra LLM-en kan overstyres av
mønstre i de andre featurene. Pin modellversjon i Ollama, bruk mall-caching.
Avgjør samtidig TF-IDF-spørsmålet i punkt 5 (slettes — dette er erstatningen).

Forutsetning: Ollama installert. Rekkefølge: etter punkt 5, så løftet kan
måles ordentlig.
*Læringspoeng: LLM som feature-bygger i en klassisk ML-pipeline — og samme
train/serve-lærdom som punkt 1: featuren må bygges ett felles sted.*

**Status 2026-07-06 (steg 1 kjørt, evaluering gjenstår):** `llm_test.R`
skrevet og kjørt på hele treningsfila med `qwen2.5:7b` (`seed = 100`,
`temperature = 0`) — alle 228 unike beskrivelser (325 rader) ligger i cachen,
resultat i `llm_resultat.rds` (kolonnen `llm_kategorisert`). Prompt:
strukturert liste kategori → definisjon → typiske ord, med eksplisitt
annet-fallback og instruks om å svare kun med kategorinavnet. NB mall 0.2.0:
cachen havner i en *temp-mappe* med mindre `.cache = "_mall_cache"` settes
eksplisitt i `llm_use()` — satt, og mappen er gitignored (inneholder
transaksjonstekst). Duplikate beskrivelser er gratis via cachen. Gjenstår:
accuracy totalt og per kategori mot baselines (regex og RF 0,816), så
steg 2-avgjørelsen.

**Gjort 2026-07-07 (steg 2):** LLM alene målte 0,76 totalt (mat 0,96,
forsikring/strøm 1,0 — men felleskostnad 0,08 og sparing 0: beskrivelsene
mangler nøkkelordene, LLM-en kjenner ikke familiens borettslag/bank).
Bevisst valg: ikke iterere på prompten (overfitting-risiko mot 325 rader;
«best guess» uten annet-fallback beholdt — RF-en vekter featuren selv).
Regexen erstattet med `llm_classify()` inne i `dataklargjoring()`: labels
og prompt hardkodet (prompten bygget med `paste()` — innrykk utenfor
strengen, cache-nøkkelen krever byte-identisk tekst), `llm_use()` inne i
funksjonen så begge løp får identiske innstillinger. TF-IDF-koden slettet.
Retrening (SSB-APIet var nede, men KPI er ikke på kritisk sti — modellen
bruker ikke reelle kroner; `klargjort_df.rds` bygget fra `llm_resultat.rds`,
backups tatt): **test 0,857 vs 0,816 — men CV 0,819 ± 0,021 vs 0,867 ±
0,025.** Motstridende retninger, begge innenfor støy → samlet accuracy
uendret. Per kategori: mat ute-recall 0,5 → 0,75; annet uendret 0,5;
felleskostnad-testraden truffet via beløp/dato selv om featuren nesten
aldri sier felleskostnad — «feature, ikke modell»-designet virker.
Konklusjon: featuren **beholdes** for dekning (0 % NA mot regexens 34 %),
robusthet mot nye butikknavn og vedlikehold i klartekst — ikke for målt
løft. Ærlig måling: neste manuelt kategoriserte bankeksport.
**Etterarbeid samme dag:** `llm_kategoriser()` trukket ut som egen felles
funksjon i `dataklargjoring_func.R` (verifisert tapsfri mot cachen: alle
325 treningsrader identiske). Engangsmigrering av
`data_til_prediksjon/Fullstendig_df.rds` (617 rader): regex-`kategorisert`
med 219 NA byttet til LLM-basert — 1 NA igjen (ett ugyldig LLM-svar,
coercet av mall og håndtert av `step_unknown`). `predikert_data.R` og
dashbordet kjørt på ny modell. Da SSB kom opp igjen (~kl. 16): full
`dataklargjoring.R` verifisert ende-til-ende; backuper og engangsskript
slettet. NB: `kombiner_data.R` LLM-kategoriserer kun *nye* rader —
historikken er migrert én gang og holder seg konsistent fremover av seg
selv.
*Læringspoeng: den første grove featuren henter mesteparten av verdien —
og en baseline på lettvinte rader er vanskelig å slå når resten av feilene
er genuint tvetydige.*

## 9. [x] Robusthet mot nedetid i eksterne tjenester
Pipelinen har to eksterne kjøretidsavhengigheter og stopper helt om én er
borte: SSBs PxWeb-API (KPI i `hent_kpi()`) og Ollama (LLM-featuren fra
punkt 8). Motivasjon: 2026-07-07 svarte hele SSB-APIet 503 og
`dataklargjoring.R` feilet midt i punkt 8-arbeidet.

Forslag: la `hent_kpi()` lagre siste vellykkede uttrekk lokalt
(`kpi_cache.rds`, gitignored) og falle tilbake på det med en `warning()` når
APIet feiler — reelle kroner blir da marginalt utdaterte i stedet for at
kjøringen krasjer. ~~Vurder det samme prinsippet for Ollama~~ (strøket
2026-07-12: Ollama er lokal og uten fallback-alternativ — feiler den, må den
uansett startes manuelt, og mall gir allerede en connection-feil som peker
dit). Passer tematisk sammen med testthat-punktet i punkt 7 —
fallback-logikken er lett å teste.
*Læringspoeng: graceful degradation — et skript som er avhengig av
nettjenester bør skille mellom «utilgjengelig akkurat nå» og «ødelagt», og
ha en plan for det første.*

**Gjort 2026-07-12:** `hent_kpi()` delt i to: `hent_kpi_fra_ssb()` gjør
selve API-kallet, mens `hent_kpi()` er en wrapper som cacher vellykkede
uttrekk i `kpi_cache.rds` (fanges av `*.rds` i `.gitignore`) og faller
tilbake på cachen med `warning()` (inkl. cache-tidsstempel) når APIet
feiler. Finnes ingen cache heller, stoppes det med tydelig melding og
opprinnelig feil. Testet alle tre grener med skript i fersk sesjon:
happy path (29 rader, cache skrevet), simulert 503 med cache
(fallback-data `identical()` med live) og simulert 503 uten cache (stopp).
Splitten gjorde fallback-logikken testbar uten nett — nedetid simuleres ved
å mocke `hent_kpi_fra_ssb()`.

## 10. [x] Metrikklogg for modelltreninger
`modell.R` printer evalueringen (test-accuracy, CV, per-kategori-recall),
men lagrer den ikke — tallene overlever bare når de føres inn i denne fila
for hånd (som i punkt 5 og 8). La `modell.R` appende én rad per trening til
`modell_metrikker.csv` (gitignored): dato, test-accuracy, CV-estimat ± SE,
valgte hyperparametre, ev. recall per kategori. Da bygges en tidsserie over
modellens utvikling automatisk, og neste «ble det bedre?» besvares ved å
åpne én fil — særlig nyttig ved den ærlige re-målingen når neste manuelt
kategoriserte bankeksport foreligger (jf. punkt 8).
*Læringspoeng: miniversjonen av experiment tracking (MLflow o.l.) —
målinger skal skrives til disk av koden som lager dem, ikke av mennesker
som husker dem.*

**Gjort 2026-07-13:** `modell.R` appender én rad per fullført trening til
`modell_metrikker.csv` (gitignored via `*csv`) etter `saveRDS()`: tidspunkt,
commit, motor (utledet med `extract_spec_parsnip()`), n-er, valgte
hyperparametre, CV ± SE for *valgt* konfig, testmetrikker og recall per
kategori (bred). Les–bind–skriv fremfor append, så nye kategorier/modeller
(punkt 11/12) gir nye kolonner med NA bakover; `tidspunkt`/`commit` tvinges
til tekst ved innlesing. Baseline-rad logget: test 0,857 / CV 0,812 ± 0,024,
mtry 1 / min_n 20 — CV-avviket fra punkt 8 (0,819) uten kodeendring er
run-to-run-støy fra useedet parallell tuning, og definerer støygulvet for
punkt 11-målingen.

## 11. [x] Mer treningsdata: kategorisere ny historikk og retrene
Siden modellen ble trent har historikken nesten doblet seg (325 → 617 rader
i `Fullstendig_df.rds`). Manuell kategorisering av de nye radene og retrening
er trolig det største enkeltløftet som finnes: mer data slår nesten alltid
modelltriks, og det løser to åpne sår samtidig — punkt 8s «ærlig måling
krever ferske manuelt kategoriserte data» og det støyete 49-raders testsettet
(±1 rad = 2 pp).

To forutsetninger:
- **Punkt 10 først:** metrikkloggen må på plass før retreningen, ellers går
  nok en før/etter-måling tapt i terminal-scrollback.
- **Unngå datalekasje:** de nye radene har allerede LLM- og RF-prediksjoner i
  `df_med_pred.xlsx`. Kategoriseres det ved å *godkjenne modellens forslag*,
  blir fasiten korrelert med modellen og evalueringen for snill — da måles
  enighet, ikke accuracy. Kategoriser blindt (eller vær bevisst på biasen).

*Læringspoeng: datasentrisk ML — gevinstpotensialet ligger oftere i dataene
enn i algoritmen, og en fasit laget med modellens hjelp er ikke en fasit.*

**Gjort 2026-07-14:** Ny bankeksport inn via `oppdater_treningsdata.R`,
alle nye rader kategorisert manuelt og blindt (uten å se prediksjonene).
Kvalitetssjekk før kjøring (kun aggregater) fant og fikset én skrivefeil
(`avo` → `abo` — én tastefeil blir en usynlig ekstra klasse); 4 rader uten
kategori står igjen i fila og filtreres trygt bort av `dataklargjoring.R`.
Treningsgrunnlag 325 → 619 rader, testsett 49 → 95. Resultat (rad 2 i
`modell_metrikker.csv`): **CV 0,864 ± 0,015 mot 0,812 ± 0,024 — +5 pp,
sju ganger run-to-run-støygulvet fra punkt 10 — og test 0,916** (8 feil av
95, ferske blindt kategoriserte rader = den ærlige målingen punkt 8 ventet
på; test og CV bekrefter nå hverandre). Ingen kode- eller featureendringer:
hele løftet kom fra data. Per kategori: `annet` 0,5 → 0,8 og `mat`
0,87 → 0,96; `mat ute` (0,5) og `forsikring` (0,67) har 4–8 testrader —
for få til å konkludere. NB: `sparing` (15 rader) fikk null testrader —
`initial_split(strata = ...)` pooler strata under ~10 % av datasettet, så
stratifisering garanterer ikke småkategorier plass; recall for `sparing`
er fortsatt umålt. `predikert_data.R` og dashbordet kjørt på ny modell.
*Læringspoeng: «mer data slår modelltriks» leverte som lovet — og med
dobbelt så stort testsett krympet både SE (0,024 → 0,015) og
tolkningsrommet; punkt 12 har nå den statistiske styrken den ventet på.*

## 12. [x] Modellsammenligning med workflowsets (xgboost m.fl.)
Innlemme og evaluere flere modeller mot hverandre med `workflowsets`: samme
recipe og samme CV-folds, én `workflow_map()` — ryddig og rettferdig
sammenligning. Foreslått felt langs en fleksibilitetsakse:
**rpart (gulv) → glmnet → ranger (dagens) → xgboost.**

- `glmnet` (regularisert multinomisk logistisk regresjon) er den mest
  interessante utfordreren gitt få features og få observasjoner: lav varians,
  eksplisitt regularisering, tolkbare koeffisienter. Slår ikke RF-en denne,
  finner ikke trærne interaksjoner av verdi — et funn i seg selv.
- xgboost med senkede forventninger: boosting er tuning-hungrig og skinner
  først med mye data. Still konservativt (grunne trær, lav `learn_rate`) og
  la CV-en velge.
- kNN/SVM droppes: 3 av 4 features er kategoriske, avstandsbegrepet blir
  kunstig etter dummy-koding. Naive Bayes droppes: `kategorisert` og `type`
  korrelerer sterkt, og bryter uavhengighetsantakelsen.

**Rekkefølge: etter punkt 11.** ~~Med dagens testsett drukner alle forskjeller
i ±2 pp-støyen — sammenligningen gir bare mening med mer data.~~ (Punkt 11
fullført 2026-07-14 — forutsetningen er på plass.) Husk at nye
modellmotorer trenger eksplisitt `library()` (xgboost, glmnet) — jf.
renv-noten i punkt 4.

Til tuning-oppsettet (notert 2026-07-14): treningen på 619 rader valgte
`min_n = 30` — **kanten av gridet** (`range = c(5, 30)`). Når tuningen
velger en grenseverdi er det udiagnostisert om optimum ligger utenfor, så
utvid området for RF her (f.eks. `c(5, 60)`). Trolig flat overflate (RF er
lite følsom for `min_n`, og 30/524 rader ≈ samme *andel* per node som 20/276
— absolutte antall må tolkes relativt til n), så ingen egen retrening før
dette punktet. Se også på hele `collect_metrics()`-overflaten, ikke bare
vinnerraden — flathet er et funn i seg selv.
*Læringspoeng: modellvalg som kontrollert eksperiment — samme folds, samme
recipe, én akse (fleksibilitet) varieres; og statistisk styrke er en
forutsetning for å kunne konkludere i det hele tatt.*

**Gjort 2026-07-15:** `modell.R` bygget om til workflowsets: fire modeller
tunes på samme folds med én seedet `workflow_map()` (run-to-run-støyen fra
punkt 10 er dermed også borte), vinner velges på CV-roc_auc, og **kun
vinneren** møter testsettet. Tre recipes: trær (novel/unknown/upsample),
xgboost (+ `step_dummy(one_hot = TRUE)` + `step_zv` — parsnip dummy-koder
*ikke* automatisk for xgboost-motoren, den krasjet på faktorer) og glmnet
(+ dummy + zv + normalize). Resultat (CV-roc_auc): **ranger 0,979 —
xgboost 0,977 (dødt løp) — glmnet 0,967 — rpart 0,958**. På CV-accuracy
ligger alle fire på 0,830–0,861 innenfor støy, og glmnet *tangerer* skogen
(0,861 vs 0,855) — interaksjonene trærne finner er verdt lite, og taket
for dagens fire features er trolig nådd: gevinster fremover ligger i
data/features, ikke i algoritmen. RF-en beholdes (kriteriet CV-roc_auc var
satt før resultatene forelå). Funn underveis: (a) `min_n`-gridkanten fra
punkt 11 er *oppklart*, ikke flyttet — flaten er helt flat (alle `min_n`
5–60 gir 0,979 ved `mtry = 1`), og `mtry = 1` er konsekvent best (maksimal
dekorrelasjon når én feature dominerer); (b) glmnet valgte penalty ≈ 0 —
regularisering var unødvendig med ~20 dummyer på 524 rader; (c) xgboost
fant indre optimum på alle akser (depth 3, learn_rate 0,007, min_n 13) —
konservativt vant, og kom likevel ikke foran. Test (kun vinner): **0,926**
(7 feil av 95, samme testsett som punkt 11 — uendret feilbilde: `mat ute`
0,5, `sparing` fortsatt umålt). Metrikkloggen utvidet til én rad per
kandidat per trening; test-kolonnene joines kun inn på vinnerraden, så
gjenbruk av testsettet er strukturelt umulig i loggen. Infrastruktur: tune
2.x ignorerer doParallel *stille* (kjørte sekvensielt på 1 kjerne til
tross for 15 registrerte workers) — byttet til `future`/multisession;
lockfilen: + glmnet, xgboost, future; − doParallel, foreach, rpart.plot.
*Læringspoeng: et nullresultat med smal CI er et sterkt funn — fire
modellfamilier innenfor 3 pp accuracy sier «bytt data, ikke algoritme»;
og stille inkompatibilitet (doParallel som «virker» uten effekt) oppdages
bare ved å verifisere at effekten faktisk inntreffer, f.eks. i
systemmonitoren.*

## 13. [x] Konsistent navngiving av filer og skript
Lagt til 2026-07-15. Flere navn er forvirrende eller inkonsistente:

- **Skript- og mappenavn kolliderer:** `predikert_data.R` (et skript som
  *gjør* noe) heter nesten det samme som mappen `predikert_data/` (der
  resultatet *ligger*). Samme mønster i `kombiner_data.R` vs
  `data_til_prediksjon/`.
- **Generiske navn som ikke sier hva de gjør:** `kjorefil.sh` (kjører *hva*?),
  `dataklargjoring.R` (klargjør kun *treningsdata*, men navnet røper det
  ikke — lett å forveksle med fellesfunksjonen `dataklargjoring()`).
- **`_func`-suffikset:** `dataklargjoring_func.R` inneholder alle felles
  funksjoner (også `hent_kpi()`, `kombiner()`, `llm_kategoriser()`), ikke
  bare dataklargjøring — navnet er både for smalt og utypisk.
- **Blandet språk og casing:** `final_rf_fit.rds` (engelsk) vs
  `klargjort_df.rds` (norsk); `Fullstendig_df.rds` (stor forbokstav) vs
  resten (små).

Forslag til konvensjon (avgjøres når punktet tas):
- **Skript navngis med verb** — de gjør noe: f.eks.
  `klargjor_treningsdata.R`, `prediker.R`, `kombiner_ny_eksport.R`,
  `kjor_prediksjonslop.sh` (eller la `targets` overta orkestreringen, jf.
  punkt 7).
- **Funksjonsfiler og mapper navngis med substantiv**; funksjonsfilene
  flyttes til `R/` (punkt 7) og kan da hete f.eks. `R/funksjoner.R` eller
  deles tematisk (`R/kpi.R`, `R/llm.R`, `R/dataklargjoring.R`).
- **Ett språk (norsk), små bokstaver, understrek** — gjelder også nye
  artefaktfiler.

**Tas *sammen* med filstruktur-punktet i 7** — begge krever at alle
`source()`-kall, lese-/skrivestier, CLAUDE.md og README oppdateres, så de
bør gjøres i én operasjon i stedet for to runder flytting. Husk `git mv`
(bevarer historikk) og at gitignorede datafiler må flyttes manuelt.
*Læringspoeng: navn er grensesnitt — et skriptnavn skal si hva som skjer
når du kjører det, et mappenavn hva som ligger der; kolliderer de, må
leseren åpne fila for å vite hvilken verden den tilhører.*

**Gjort 2026-07-15 (sammen med filstruktur-delen av punkt 7):** Konvensjon
som foreslått: skript = verb, mapper/artefakter = substantiv, norsk, små
bokstaver, understrek. Skript: `kjorefil.sh` → `kjor_prediksjonslop.sh`,
`kombiner_data.R` → `kombiner_ny_bankeksport.R`, `predikert_data.R` →
`prediker.R`, `dataklargjoring.R` → `klargjor_treningsdata.R`, `modell.R` →
`tren_modell.R`, `dataklargjoring_func.R` → `R/funksjoner.R`. All data
samlet under `data/`: `ny_data/` → `data/ny_bankeksport/`,
`data_til_prediksjon/Fullstendig_df.rds` →
`data/transaksjonshistorikk_uten_pred.rds` (navnet speiler `df_med_pred` —
skillet er nettopp prediksjonskolonnen), `predikert_data/` →
`data/predikert/`, `data_til_modell/` → `data/trening/` med
`ny_bankeksport/`, `rådata/`, `treningsdata.xlsx` (fasiten, mappenivået
`sammenslått_treningsdata/` fjernet) og `klargjort_df.rds` →
`treningsdata_klargjort.rds` (samme stamme som kilden — suffikset viser
foredlingsleddet). Rot-artefakter: `final_rf_fit.rds` → `modell.rds`
(motornøytralt, jf. punkt 12), `kpi_cache.rds` → `data/kpi_cache.rds`
(default-argumentet i `hent_kpi()` endret), `modell_metrikker.csv` beholdt
i rot; `llm_resultat.rds` slettet (steg 1-eksperimentet i punkt 8 er
avsluttet, svarene ligger i `_mall_cache/`). `git mv` på sporede filer,
`mv` på gitignorerte; CLAUDE.md og README oppdatert. Verifisert i ferske
sesjoner: `kombiner_ny_bankeksport.R` (tom innboks), `prediker.R`,
`klargjor_treningsdata.R` (identisk filstørrelse som gammel, LLM-svar fra
cache) og `quarto render budsjettdash.qmd`. `tren_modell.R` er kun
sti-endret (2 linjer) og røyk-testes ved neste retrening — `modell.rds`
lastes allerede av `prediker.R`.
