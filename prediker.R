library(dplyr)
library(readr)
library(tidyr)
library(lubridate)
library(workflows) # predict() på den lagrede workflow-en
library(themis)    # recipe-en i modellen inneholder step_upsample()
library(ranger)    # motoren random forest-modellen er trent med
library(openxlsx)

#Leser inn data og modell
df <- read_rds("data/transaksjonshistorikk_uten_pred.rds")
rf <- read_rds("modell.rds")

# Lager prediksjoner
predictions_df <- rf %>%
  predict(df) %>%
  bind_cols(df)

#Lagrer data
write.xlsx(predictions_df, "data/predikert/df_med_pred.xlsx")

#Lagrer data til excel-ark
predictions_df |>
  filter(utfort_dato < floor_date(Sys.Date(), unit = "months")) |> 
  select(.pred_class, Belop_ut, Belop_ut_reelle_kr, maaned_start) |>
  group_by(maaned_start, .pred_class) |>
  summarise(Belop_ut_reelle_kr = sum(Belop_ut_reelle_kr, na.rm = TRUE)) |>
  pivot_wider(
    names_from = .pred_class,
    values_from = Belop_ut_reelle_kr,
    values_fill = 0
  ) |>
  write.csv("data/predikert/prediksjon_per_maaned.csv", row.names = FALSE)