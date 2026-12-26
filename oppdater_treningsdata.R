library(dplyr)
library(readxl)
library(openxlsx)
library(lubridate)
source("R/funksjoner.R")

#Samme sti brukes til både lesing og skriving — da kan de ikke divergere
treningsfil <- "data/trening/treningsdata.xlsx"

df1 <- read_excel(treningsfil)

#Leser ny fil:
ny_bankeksport <- list.files("data/trening/ny_bankeksport")

if (length(ny_bankeksport) > 1) {
  stop(
    "Fant ",
    length(ny_bankeksport),
    " filer i 'data/trening/ny_bankeksport/' — skriptet håndterer bare én. ",
    "Legg inn én bankeksport om gangen og kjør på nytt."
  )
}

if (length(ny_bankeksport) == 1) {
  df2 <- read_excel(paste0("data/trening/ny_bankeksport/", ny_bankeksport))

  #Harmoniserer kolonnenavn
  colnames(df2)[1:18] <- c(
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

  #Slår sammen og fjerner overlapp. Nøkkelen er kun stabile kolonner:
  #undertype og melding/kid/fakt.nr endret seg mellom eksportene (banken
  #omdøpte undertyper og byttet linjeskift) og kan ikke brukes til matching.
  oppdatert_treningsdata <- kombiner(
    df1,
    df2,
    nokkel_kol = c(
      "utfort_dato",
      "beskrivelse",
      "type",
      "Belop_ut",
      "belop_inn",
      "avsender",
      "mottakernavn",
      "fra_konto",
      "til_konto"
    )
  ) |>
    filter(!is.na(Belop_ut)) |>
    mutate(
      utfort_dato = dmy(utfort_dato)
    ) |>
    arrange(desc(utfort_dato)) |>
    mutate(utfort_dato = format(utfort_dato, "%d.%m.%Y"))

  # Lagrer data igjen, overskriver original
  write.xlsx(oppdatert_treningsdata, treningsfil)

  # Flytter bankeksporten først nå, når resultatet er trygt lagret.
  # file.rename() feiler stille (returnerer bare FALSE), så vi må stoppe selv.
  flyttet <- file.rename(
    paste0("data/trening/ny_bankeksport/", ny_bankeksport),
    paste0("data/trening/rådata/", ny_bankeksport)
  )
  if (!flyttet) {
    stop("Klarte ikke å flytte '", ny_bankeksport, "' til data/trening/rådata/.")
  }

  message("Ny data er lagt til og filen er oppdatert.")
} else {
  message(
    "Ingen nye filer i mappen 'data/trening/ny_bankeksport'. Ingen oppdatering av datasettet."
  )
}
