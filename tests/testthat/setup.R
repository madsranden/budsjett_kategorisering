# Kjøres automatisk av testthat FØR testene
library(testthat)
suppressPackageStartupMessages(
  source(file.path("..", "..", "R", "funksjoner.R"))
)
suppressPackageStartupMessages(
  source(file.path("..", "..", "R", "funksjoner_til_dashbord.R"))
)
