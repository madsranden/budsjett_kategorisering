library(dplyr)
library(readxl)
library(lubridate)
library(mall)

#Kpi-funksjon
hent_kpi_fra_ssb <- function() {
  #Hent kpi-data og gjør om til siste pris
  url <- paste0(
    "https://data.ssb.no/api/pxwebapi/v2/tables/14700/data?lang=no",
    "&outputFormat=csv",
    "&valuecodes[Tid]=from(2024M01)",
    "&valuecodes[VareTjenesteGrp]=00",
    "&codelist[VareTjenesteGrp]=vs_CoiCop2018Kpi01",
    "&valuecodes[ContentsCode]=KpiIndMnd",
    "&heading=Tid,ContentsCode",
    "&stub=VareTjenesteGrp"
  )

  kpi <- read.csv(url, header = F)
  kpi <- kpi %>%
    t() %>%
    as.data.frame()

  colnames(kpi) <- kpi[1, ] # Sett første rad som kolonnenavn
  kpi <- kpi[-1, ]
  colnames(kpi)[2] <- "TOTAL"

  kpi <- kpi %>%
    mutate(
      VareTjenesteGrp = sub(" .*", "", VareTjenesteGrp),
      Dato = as.Date(
        paste0(sub("M", "-", VareTjenesteGrp), "-01"),
        format = "%Y-%m-%d"
      )
    ) %>%
    select(-VareTjenesteGrp) %>%
    mutate(TOTAL = as.numeric(TOTAL))

  kpi <- kpi %>%
    mutate(
      kpi = if_else(
        Dato == max(Dato),
        100,
        TOTAL / kpi[kpi$Dato == max(kpi$Dato), ]$TOTAL * 100
      )
    )
  return(kpi)
}

hent_kpi <- function(cache_fil = "data/kpi_cache.rds") {
  kpi <- tryCatch(hent_kpi_fra_ssb(), error = function(e) e)

  if (inherits(kpi, "error")) {
    if (!file.exists(cache_fil)) {
      stop(
        "SSB-APIet svarte ikke, og ingen lokal KPI-cache finnes ennå.\n",
        "Opprinnelig feil: ",
        conditionMessage(kpi),
        call. = FALSE
      )
    }
    warning(
      "SSB-APIet svarte ikke — bruker KPI-cache fra ",
      format(file.mtime(cache_fil), "%Y-%m-%d %H:%M"),
      ". Reelle kroner kan være marginalt utdaterte.",
      call. = FALSE
    )
    return(readRDS(cache_fil))
  }

  saveRDS(kpi, cache_fil) #Vellykket uttrekk → oppdater cachen
  kpi
}

#Legger inn LLM-funktion
llm_kategoriser <- function(df) {
  #Feature til llm
  labels <- c(
    "abo",
    "mat",
    "felleskostnad",
    "annet",
    "forsikring",
    "lån",
    "strøm",
    "sparing",
    "mat ute"
  )

  #Prompten bygges med paste() i stedet for én flerlinjestreng: da havner
  #kodeinnrykket utenfor anførselstegnene og blir ikke en del av teksten.
  #Viktig fordi mall-cachen hasher prompten — ett endret tegn = full re-kjøring.
  prompt <- paste(
    c(
      "Transaksjonene er fra en norsk families bankkonto.",
      "Velg den kategorien som passer best for beskrivelsen.",
      "",
      "Kategorier:",
      "- mat: dagligvarer fra matbutikk. Typiske ord: kiwi, rema, coop, extra, oda, bunnpris, joker, meny, spar.",
      "- mat ute: restaurant, kafé, gatekjøkken og hjemlevering av mat. Typiske ord: pizza, burger, sushi, restaurant, kafe, foodora, wolt.",
      "- abo: abonnementer — strømmetjenester, aviser, mobil, treningssenter. Typiske ord: tv2, netflix, hbo, disney, spotify, sats, klassekampen, morgenbladet, aftenposten.",
      "- felleskostnad: fast månedlig betaling til borettslag eller sameie. Typiske ord: borettslag, sameie, felleskostnader.",
      "- forsikring: alle typer forsikring (innbo, bolig, bil). Typiske ord: forsikring, gjensidige, fremtind, tryg, if.",
      "- lån: nedbetaling av boliglån eller kredittkortgjeld, betales til bank eller kredittselskap. Typiske ord: lån, avdrag, nedbetaling, kredittkort.",
      "- strøm: strøm og nettleie fra kraftselskap. Typiske ord: strøm, kraft, nettleie, tibber, fjordkraft.",
      "- sparing: fast overføring til sparekonto eller fond. Typiske ord: sparing, fond, aksjesparekonto.",
      "- annet: alt som ikke tydelig passer i kategoriene over.",
      "",
      "Regler:",
      "- Svar kun med ett kategorinavn, skrevet nøyaktig som over, med små bokstaver."
    ),
    collapse = "\n"
  )

  #Setter llm-innstillinger. temperature gjør det reproduserbart. legger cache i prosjektmappe
  llm_use(
    "ollama",
    "qwen2.5:7b",
    seed = 100,
    temperature = 0,
    .cache = "_mall_cache",
    .silent = TRUE
  )

  df |>
    mutate(beskrivelse = tolower(beskrivelse)) |>
    llm_classify(
      col = beskrivelse,
      labels = labels,
      pred_name = "kategorisert",
      additional_prompt = prompt
    ) |>
    mutate(kategorisert = as.factor(kategorisert))
}

dataklargjoring <- function(x) {
  df <- read_excel(x)
  colnames(df)[1:18] <- c(
    "utfort_dato",
    "bokfort_dato",
    "rentedato",
    "...4",
    "beskrivelse",
    "type",
    "...7",
    "...8",
    "undertype",
    "fra_konto",
    "avsender",
    "til_konto",
    "mottakernavn",
    "belop_inn",
    "Belop_ut",
    "valuta",
    "status",
    "melding/kid/fakt.nr"
  )

  #Enkel manipulasjon
  df <- df %>%
    filter(!is.na(Belop_ut)) %>%
    filter(status == "Bokført") |> #Andre statuser er ustabile
    mutate(
      type = as.factor(type),
      utfort_dato = dmy(utfort_dato),
      Belop_ut = -Belop_ut
    ) %>%
    select(
      utfort_dato,
      beskrivelse,
      type,
      avsender,
      Belop_ut,
      any_of("kategori") #Velger kategori dersom den er der.
    ) %>%
    mutate(
      dag_mnd = day(utfort_dato),
      ukedag = wday(utfort_dato, label = T, abbr = F),
      maaned = month(utfort_dato, label = T, abbr = F),
      maaned_start = floor_date(utfort_dato, "month")
    )

  #Hent kpi
  kpi <- hent_kpi()

  #Joiner
  df <- left_join(df, kpi, by = join_by(maaned_start == Dato))

  df <- df %>%
    mutate(
      Belop_ut_reelle_kr = ifelse(!is.na(kpi), Belop_ut / (kpi / 100), Belop_ut)
    ) #Deflaterer mot kpi. Uten kpi-data antar jeg uendret inflasjon fra siste måned med tall

  df <- llm_kategoriser(df) #Legger til llm-feature

  df
}


#Slår sammen to uttrekk og fjerner rader som finnes i begge — da beholdes
#raden fra df1. nokkel_kol angir kolonnene som identifiserer en transaksjon:
#bruk stabile felt (dato, beløp, beskrivelse, kontoer), ikke felt banken kan
#omformulere mellom eksporter (undertype, melding). Uten nokkel_kol må radene
#være helt identiske (kategori unntatt, den finnes bare i treningsdata).
kombiner <- function(df1, df2, nokkel_kol = NULL) {
  df_comb <- bind_rows(df1, df2, .id = "kilde")
  if (is.null(nokkel_kol)) {
    nokkel_kol <- setdiff(names(df_comb), c("kilde", "kategori"))
  }
  df_comb %>%
    group_by(across(all_of(nokkel_kol))) %>%
    mutate(antall_kilder = n_distinct(kilde)) %>%
    filter(antall_kilder == 1 | kilde == 1) %>%
    ungroup() %>%
    select(-kilde, -antall_kilder)
}
