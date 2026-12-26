# CLAUDE.md

## Om prosjektet

Hobbyprosjekt: kategoriserer familiens banktransaksjoner automatisk med
maskinlæring (random forest via tidymodels) og viser resultatet i et
Quarto/Shiny-dashbord. Beløp inflasjonsjusteres til "reelle kroner" med
KPI-data fra SSB (tabell 14700). Alt kjøres lokalt — skal ikke i produksjon.

**Pågående arbeid:** prioritert forbedringsplan ligger i `FORBEDRINGER.md` —
sjekk den ved oppstart og kryss av punkter etter hvert som de fullføres.

## Arbeidsform (viktig)

- Hobbyprosjekt: "funker" er godt nok, men best practice er selve læringsmålet.
- Kommentarer og commit-meldinger på **norsk**.
- Ikke kjør kommandoer som gir deg de faktiske dataene (banktransaksjonene,
  `konfig.yml`) i kontekst/minne.

## Dataflyt

To adskilte løp:

**1. Trening (kjøres sjelden, manuelt):**
```
data/trening/ny_bankeksport/<eksport>.xlsx  (ny ukategorisert bankeksport)
  → oppdater_treningsdata.R    (slår sammen med treningsdata.xlsx via kombiner() med
                                stabile nøkkelkolonner, flytter eksporten til rådata/)
  → data/trening/treningsdata.xlsx
                               (nye rader kategoriseres manuelt her — kolonnen `kategori`,
                                blindt uten å se modellens prediksjoner, jf. punkt 11)
  → klargjor_treningsdata.R    (rensing, KPI-join og LLM-kategorisering via dataklargjoring())
  → data/trening/treningsdata_klargjort.rds
  → tren_modell.R              (modellsammenligning med workflowsets: rpart/glmnet/
                                ranger/xgboost på samme CV-folds — vinner lagres)
  → modell.rds
```

**2. Prediksjon (kjøres når ny bankeksport foreligger):**
```
data/ny_bankeksport/<eksport>.xlsx  (ukategorisert eksport fra banken)
  → kjor_prediksjonslop.sh
      →  kombiner_ny_bankeksport.R  (renser via dataklargjoring(), sletter fila i
                                     data/ny_bankeksport/, oppdaterer
                                     data/transaksjonshistorikk_uten_pred.rds,
                                     re-beregner reelle kroner med fersk KPI)
      →  prediker.R                 (prediker med modell.rds
                                     → data/predikert/df_med_pred.xlsx
                                     → data/predikert/prediksjon_per_maaned.csv)
      →  quarto preview budsjettdash.qmd
```

**3. Visning:** `budsjettdash.qmd` — Quarto-dashbord med `server: shiny`.
Leser `data/predikert/df_med_pred.xlsx`. Har inntektsfelt og verdibokser som
regner ut hvordan to personer skal dele fellesutgifter; navn, inntekter og
barnetrygd-mottaker leses med `les_konfig()` fra `konfig.yml` (gitignored),
med `konfig_eksempel.yml` som mal og reserve. Månedskostnaden
estimeres med et eksponentielt vektet snitt (EWMA) av totale månedskostnader,
så nyere måneder teller mer (`ewma()` i `R/funksjoner_til_dashbord.R`; se
`docs/ewma.md` for matematikken og valg av halveringstid).
Startes automatisk sist i `./kjor_prediksjonslop.sh`;
`./kjor_prediksjonslop.sh --dash` hopper over pipelinen og viser bare
dashbordet (tilsvarer `quarto preview budsjettdash.qmd`; krever Shiny-prosess).

## Filer

Navnekonvensjon (punkt 13, 2026-07-15): skript har verb-navn (de *gjør* noe),
mapper og artefakter har substantiv-navn (der ligger noe); norsk, små
bokstaver, understrek. Funksjonsfiler bor i `R/`, all data under `data/`.

| Fil | Rolle |
|---|---|
| `kjor_prediksjonslop.sh` | Inngangspunkt: kjører de to neste som separate `Rscript`-prosesser, så dashbordet (`--dash` = bare dashbord) |
| `kombiner_ny_bankeksport.R` | Leser ny bankeksport, kombinerer med historikken |
| `prediker.R` | Kjører modellen på full historikk, skriver ut |
| `R/funksjoner.R` | Felles funksjoner: `hent_kpi()`, `llm_kategoriser()`, `dataklargjoring()`, `kombiner()` |
| `R/funksjoner_til_dashbord.R` | Lette dashbord-funksjoner uten tunge avhengigheter: `ewma()` (se `docs/ewma.md`), `les_konfig()` |
| `konfig_eksempel.yml` | Mal for `konfig.yml` (gitignored): navn, inntekter og barnetrygd til dashbordets fordelingskalkulator |
| `oppdater_treningsdata.R` | Legger ny bankeksport inn i den sammenslåtte treningsfila |
| `klargjor_treningsdata.R` | Klargjør *treningsdata* (kaller `dataklargjoring()` + det treningsspesifikke) |
| `tren_modell.R` | Sammenligner fire modeller (workflowsets), trener og lagrer vinneren |
| `budsjettdash.qmd` | Dashbordet |
| `tests/testthat/` | Enhetstester: `kombiner()`, `hent_kpi()` (i `R/funksjoner.R`) og `ewma()` (i `R/funksjoner_til_dashbord.R`) |

## Miljø og kjøring

- R 4.6.0 på Linux (Fedora), pakker styres av **renv** (`renv.lock`).
- Hvert skript laster sine egne pakker med `library()` øverst (siden
  2026-07-03); `.Rprofile` gjør bare renv-aktivering, encoding og locale.
  Kjør fortsatt fra prosjektroten så `.Rprofile` er aktiv.
- renv har `snapshot.type = "implicit"` (siden 2026-07-03): lockfilen følger
  `library()`-kallene i koden, og vanlig `renv::snapshot()` holder den slank.
  NB: pakker som bare brukes indirekte må ha eksplisitt `library()` —
  renv-skanningen ser ikke `set_engine("ranger")`, så modellmotorene
  (`rpart`/`ranger`/`glmnet`/`xgboost`) lastes eksplisitt i `tren_modell.R`,
  og `ranger` i `prediker.R`. Parallell tuning bruker
  `future`/multisession (tune 2.x ignorerer doParallel stille, punkt 12).
- Locale: `nb_NO.UTF-8` (månedsnavn m.m. blir norske — modellen er avhengig av dette).
- KPI hentes live fra SSBs PxWeb API v2, tabell 14700. `hent_kpi()` normaliserer
  slik at **siste måned = 100**; historiske reelle beløp endrer seg altså for
  hver kjøring. Ved API-nedetid (503, opplevd 2026-07-07) faller `hent_kpi()`
  tilbake på siste vellykkede uttrekk i `data/kpi_cache.rds` (gitignored) med
  en `warning()` — selve API-kallet bor i `hent_kpi_fra_ssb()` (punkt 9).
- Featuren `kategorisert` bygges av en **lokal LLM** (siden punkt 8):
  `llm_classify()` fra mall mot Ollama-modellen `qwen2.5:7b`
  (`seed = 100`, `temperature = 0`). Alt bor i fellesfunksjonen
  `llm_kategoriser()` (labels, prompt, `llm_use()`), som
  `dataklargjoring()` kaller. **Ollama må kjøre** for begge løp.
  Svar caches i `_mall_cache/` (gitignored — inneholder transaksjonstekst);
  cache-nøkkelen er hash av prompt + tekst + innstillinger, så prompten er
  bygget med `paste()` for å holde innrykk ute av strengen. NB: minste
  endring i prompt/labels/innstillinger gir full re-kjøring (~30 min CPU
  for hele historikken; uendret = sekunder).
- Enhetstester ligger i `tests/testthat/` (testthat i **standalone-modus**,
  ikke pakke). Kjør fra prosjektroten:
  `Rscript -e 'testthat::test_dir("tests/testthat")'`. `helper-mock.R` gir
  `lokal_mock()` fordi `testthat::local_mocked_bindings()` krever en
  pakke/pkgload og ikke virker her. Etter endringer i `R/funksjoner.R`: kjør
  testene.

## Data og git

- All transaksjonsdata er **privat** og gitignored (`*.xlsx`, `*.rds`, `*csv`).
  Dataene finnes bare lokalt — vær forsiktig med `file.remove`/overskriving.
- `kombiner_ny_bankeksport.R` **sletter** fila i `data/ny_bankeksport/`, og
  `oppdater_treningsdata.R` **flytter** fila i `data/trening/ny_bankeksport/`
  til `data/trening/rådata/` — begge først etter at resultatet er trygt lagret.
- Rendret dashbord (`*.html`, `budsjettdash_files/`) er også gitignored.
- Personlige verdier (navn, inntekter, barnetrygd) bor i `konfig.yml`
  (gitignored), aldri hardkodet i koden. Nye personlige innstillinger legges
  inn i både `konfig.yml` og `konfig_eksempel.yml` (med oppdiktede tall).

## Kjente problemer / ting å huske

Fallgruver som gjelder alle som kjører koden (én fil om gangen, `utfort_dato`
som tekst, retrening etter endret `kategorisert`, Ollama/SSB) står i
`README.md` under «Fallgruver». Her ligger bakgrunn for videre utvikling:

- Dagens modell (trent 2026-07-15 på 619 rader, punkt 12): ranger vant
  modellsammenligningen (CV-roc_auc 0,979; glmnet tangerte på accuracy —
  featuretaket er trolig nådd). Test 0,926 / CV 0,855 ± 0,011. Overfitting
  er avkreftet (punkt 5). Testsettet er fortsatt lite for småkategoriene
  (3–12 rader hver, ±1 rad = 1 pp totalt); `sparing` fikk null testrader —
  `initial_split(strata = ...)` pooler strata under ~10 %, så dens recall
  er umålt. Historikk per trening/kandidat: `modell_metrikker.csv`.
- Modellen bruker `type`, `Belop_ut`, `dag_mnd`, `kategorisert` (sistnevnte
  LLM-basert siden punkt 8; TF-IDF-koden er slettet).
- Nye `type`-nivåer og NA i `kategorisert` håndteres av
  `step_novel`/`step_unknown` i recipe-en (punkt 5). «Novel levels»-warningen
  ved prediksjon består som informativt varsel — den er ufarlig.
- Deduplisering mellom eksporter (`kombiner()` med `nokkel_kol`) bruker kun
  stabile kolonner — banken har omdøpt `undertype`-tekster og byttet
  linjeskift i meldingsfeltet mellom eksporter, så de kan ikke brukes til
  matching.
