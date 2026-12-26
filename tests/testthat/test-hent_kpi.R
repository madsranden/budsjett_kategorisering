# Tester for hent_kpi() i R/funksjoner.R.
# Kjør fra prosjektroten:
#   Rscript -e 'testthat::test_dir("tests/testthat")'
#
# hent_kpi() har to avhengigheter mot omverdenen: nett-kallet mot SSB
# (hent_kpi_fra_ssb()) og cachen på disk. Vi tester uten å røre noen av dem:
#   - nett-kallet byttes ut med lokal_mock() (se helper-mock.R)
#   - cachen peker på en tempfile(), så den ekte data/kpi_cache.rds er urørt

test_that("hent_kpi lagrer i cachen og returnerer ferske tall når APIet svarer", {
  cache <- tempfile(fileext = ".rds") # unik sti i temp, finnes ikke ennå
  falsk_kpi <- dplyr::tibble(
    Dato = as.Date("2026-07-01"),
    TOTAL = 130,
    kpi = 100
  )

  # bytt ut nett-kallet med en stand-in som returnerer de falske tallene
  lokal_mock("hent_kpi_fra_ssb", function() falsk_kpi)

  resultat <- hent_kpi(cache_fil = cache)

  expect_equal(resultat, falsk_kpi) # returnerte de ferske tallene
  expect_true(file.exists(cache)) # bivirkning: cachen ble skrevet
})

test_that("hent_kpi faller tilbake på cachen med en warning når APIet er nede", {
  cache <- tempfile(fileext = ".rds")
  falsk_kpi <- dplyr::tibble(
    Dato = as.Date("2026-06-01"),
    TOTAL = 128,
    kpi = 98
  )
  saveRDS(falsk_kpi, cache) # en cache finnes fra før

  lokal_mock("hent_kpi_fra_ssb", function() stop("simulert nedetid"))

  # regex-et beviser at det er riktig warning (cache-fallback), ikke en tilfeldig annen
  expect_warning(
    resultat <- hent_kpi(cache_fil = cache),
    "bruker KPI-cache"
  )
  expect_equal(resultat, falsk_kpi) # fikk cachen tilbake
})

test_that("hent_kpi stopper når APIet er nede og ingen cache finnes", {
  cache <- tempfile(fileext = ".rds") # opprettes aldri

  lokal_mock("hent_kpi_fra_ssb", function() stop("simulert nedetid"))

  expect_error(
    hent_kpi(cache_fil = cache),
    "ingen lokal KPI-cache"
  )
})
