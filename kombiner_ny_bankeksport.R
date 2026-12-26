library(dplyr)
library(readr)

source("R/funksjoner.R")

#Leser orignaldata og oppdarerer reelle belop:
kpi <- hent_kpi()
df1 <- read_rds("data/transaksjonshistorikk_uten_pred.rds") |>
  select(-kpi, -TOTAL, -Belop_ut_reelle_kr) #Fjerner gamle kpi-kolonner

df1 <- left_join(df1, kpi, by = join_by(maaned_start == Dato))
    
df1 <- df1 |>
  mutate(
      Belop_ut_reelle_kr = if_else(!is.na(.data$kpi), Belop_ut / (.data$kpi / 100), Belop_ut)
    )

#Leser ny fil:
ny_bankeksport <- list.files("data/ny_bankeksport")

if (length(ny_bankeksport) > 1) {
  stop(
    "Fant ", length(ny_bankeksport), " filer i 'data/ny_bankeksport/' — skriptet håndterer bare én. ",
    "Legg inn én bankeksport om gangen og kjør på nytt."
  )
}

if (length(ny_bankeksport) == 1) {
  df2 <- dataklargjoring(paste0("data/ny_bankeksport/", ny_bankeksport))
  # Kombinerer data
  df_comb <- kombiner(df1, df2) %>%
    arrange(desc(utfort_dato))

  # Lagrer data igjen, overskriver original
  write_rds(df_comb, "data/transaksjonshistorikk_uten_pred.rds")

  # Sletter bankeksporten først nå, når resultatet er trygt lagret
  file.remove(paste0("data/ny_bankeksport/", ny_bankeksport))

  message("Ny data er lagt til og filen er oppdatert.")
} else {
  message(
    "Ingen nye filer i mappen 'data/ny_bankeksport'. Ingen oppdatering av datasettet."
  )
}
