library(dplyr)
library(readr)

source("R/funksjoner.R") # definerer hent_kpi(), dataklargjoring() og kombiner()

#Leser data og gjennomfører dataklargjøring
df <- dataklargjoring(
  "data/trening/treningsdata.xlsx"
)

#Fjerner NA i utfallsvariabel
df <- df |>
  filter(!is.na(kategori)) |>
  mutate(kategori = as.factor(kategori))

####Skriv ut datasett
write_rds(df, "data/trening/treningsdata_klargjort.rds")
