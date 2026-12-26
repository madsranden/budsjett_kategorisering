# Budsjett-kategorisering

Hobbyprosjekt som kategoriserer familiens banktransaksjoner automatisk
med maskinlæring og viser resultatet i et interaktivt dashbord. Alt kjøres
lokalt.

- **Modell:** random forest (tidymodels/ranger), trent på manuelt
  kategoriserte transaksjoner.
- **LLM-feature:** transaksjonsbeskrivelsen forhåndskategoriseres av en
  lokal språkmodell ([mall](https://mlverse.github.io/mall/) mot Ollama,
  `qwen2.5:7b`) og mates inn i modellen som feature sammen med beløp, dato
  og transaksjonstype. Svar caches, så bare nye transaksjoner koster
  inferenstid. Ingen data forlater maskinen.
- **Inflasjonsjustering:** beløp regnes om til «reelle kroner» med KPI-data
  hentet live fra SSBs PxWeb API (tabell 14700), normalisert slik at siste
  måned = 100.
- **Dashbord:** Quarto-dashbord med Shiny (`budsjettdash.qmd`) — kostnader
  over tid, per kategori, og en kalkulator for fordeling av felles utgifter i familien.
  Kostnadsestimatet bruker et eksponentielt vektet snitt (EWMA) slik at nyere
  måneder teller mer — se [`docs/ewma.md`](docs/ewma.md) for matematikken.

## Dataflyt

**Trening** (kjøres sjelden, manuelt):

```
data/trening/ny_bankeksport/<eksport>.xlsx   (ny bankeksport)
  → oppdater_treningsdata.R    (slår sammen med eksisterende treningsdata,
                                fjerner overlapp, arkiverer eksporten i rådata/)
  → data/trening/treningsdata.xlsx
                               (nye rader kategoriseres manuelt)
  → klargjor_treningsdata.R    (rensing, KPI-join, LLM-feature)
  → data/trening/treningsdata_klargjort.rds
  → tren_modell.R              (modellsammenligning med workflowsets,
                                tuning med kryssvalidering — vinner lagres)
  → modell.rds
```

**Prediksjon** (kjøres ved ny bankeksport):

```
data/ny_bankeksport/<eksport>.xlsx
  → kjor_prediksjonslop.sh
      →  kombiner_ny_bankeksport.R  (renser, kombinerer med historikken
                                     → data/transaksjonshistorikk_uten_pred.rds)
      →  prediker.R                 (predikerer kategori per transaksjon
                                     → data/predikert/df_med_pred.xlsx)
      →  quarto preview budsjettdash.qmd
```

**Visning uten ny data:**

```
./kjor_prediksjonslop.sh --dash
```

## Filer

| Fil | Rolle |
|---|---|
| `kjor_prediksjonslop.sh` | Inngangspunkt: prediksjonsløpet + dashbord (`--dash` = bare dashbord) |
| `kombiner_ny_bankeksport.R` | Leser ny bankeksport, kombinerer med historikken |
| `prediker.R` | Kjører modellen på full historikk, skriver ut |
| `R/funksjoner.R` | Felles funksjoner: `hent_kpi()`, `llm_kategoriser()`, `dataklargjoring()`, `kombiner()` |
| `R/funksjoner_til_dashbord.R` | Lette dashbord-funksjoner uten tunge avhengigheter: `ewma()` (se `docs/ewma.md`), `les_konfig()` |
| `konfig_eksempel.yml` | Mal for `konfig.yml`: navn, inntekter og barnetrygd til fordelingskalkulatoren |
| `oppdater_treningsdata.R` | Legger ny bankeksport inn i den sammenslåtte treningsfila |
| `klargjor_treningsdata.R` | Klargjør treningsdata |
| `tren_modell.R` | Sammenligner modeller, trener og lagrer vinneren |
| `budsjettdash.qmd` | Dashbordet |

## Kjøring

Krever R (≥ 4.6), [Quarto](https://quarto.org/), [Ollama](https://ollama.com/)
med modellen `qwen2.5:7b`, og nettilgang (KPI hentes fra SSB ved hver
kjøring; ved nedetid brukes siste vellykkede uttrekk fra en lokal cache —
kun første kjøring krever at APIet svarer). Pakker styres av
[renv](https://rstudio.github.io/renv/):

```sh
R -e 'renv::restore()'        # første gang: installer pakkene fra renv.lock
ollama pull qwen2.5:7b        # første gang: hent LLM-modellen (~4,7 GB)
cp konfig_eksempel.yml konfig.yml   # første gang: fyll inn egne navn og inntekter
./kjor_prediksjonslop.sh      # prediksjonsløpet + dashbord (krever fil i data/ny_bankeksport/ + Ollama oppe)
./kjor_prediksjonslop.sh --dash   # bare dashbordet
```

Kjør fra prosjektroten, så `.Rprofile` aktiverer renv og setter locale
(`nb_NO.UTF-8` — modellen bruker norske månedsnavn som feature).

### Konfigurasjon

Navn, inntekter og barnetrygd til fordelingskalkulatoren i dashbordet leses
med `les_konfig()` fra `konfig.yml`, som er gitignored slik at personlige tall holdes utenfor
koden. `konfig_eksempel.yml` er malen. Mangler `konfig.yml`, bruker
dashbordet eksempelfila og skriver en melding om det.

## Fallgruver

- **Én fil om gangen:** `kombiner_ny_bankeksport.R` og
  `oppdater_treningsdata.R` godtar bare én eksport i henholdsvis
  `data/ny_bankeksport/` og `data/trening/ny_bankeksport/`; flere filer gir
  `stop()`.
- **Datoer som tekst i treningsdata:** `utfort_dato` i
  `data/trening/treningsdata.xlsx` må være tekst (`dd.mm.yyyy`), ikke ekte
  Excel-datoer. `dataklargjoring()` parser med `dmy()`, og sammenslåingen i
  `kombiner()` krasjer på tekst mot dato. `oppdater_treningsdata.R` skriver
  derfor datoene tilbake som tekst — pass på at Excel ikke konverterer dem
  når du kategoriserer manuelt.
- **Retren etter endret LLM-feature:** endres prompt, labels eller
  innstillinger i `llm_kategoriser()`, må modellen trenes på nytt
  (`klargjor_treningsdata.R` + `tren_modell.R`) før prediksjonsløpet kjøres.
  Merk at enhver slik endring også tømmer LLM-cachen i praksis (~30 min
  re-kjøring for hele historikken).
- **Eksterne tjenester:** begge løp stopper hvis Ollama ikke kjører (bevisst
  — tjenesten startes manuelt). SSB-nedetid tåles via en lokal KPI-cache,
  men første kjøring på en ny maskin krever at APIet svarer.

## Tester

Enhetstester for kjernefunksjonene (`kombiner()`, `hent_kpi()`, `ewma()`) ligger
i `tests/testthat/`:

```sh
R -e 'testthat::test_dir("tests/testthat")'
```

## Data

All transaksjonsdata er privat og gitignored (`*.xlsx`, `*.rds`, `*.csv` —
og `_mall_cache/`, som inneholder transaksjonstekst i LLM-cachen). Repoet
inneholder derfor bare kode — uten egne data i `data/` kan ikke løpene
kjøres.
