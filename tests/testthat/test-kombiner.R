# Tester for kombiner() i R/funksjoner.R.
# Kjør fra prosjektroten:
#   Rscript -e 'testthat::test_dir("tests/testthat")'

test_that("kombiner fjerner duplikat og beholder raden fra df1", {
  # to eksporter som deler én identisk transaksjon.
  # df1 er "fasiten" (har kategori); df2 er en ny bankeksport (ingen kategori).
  eksport_gammel <- dplyr::tibble(
    dato = "01.01.2026",
    belop = 100,
    kategori = "mat"
  )
  eksport_ny <- dplyr::tibble(
    dato = "01.01.2026",
    belop = 100
  )

  resultat <- kombiner(
    eksport_gammel,
    eksport_ny,
    nokkel_kol = c("dato", "belop")
  )

  # duplikatet er borte (1 rad), og det er df1 sin rad som overlevde
  # (kategorien "mat" er beholdt).
  expect_equal(nrow(resultat), 1)
  expect_equal(resultat$kategori, "mat")
})

test_that("kombiner beholder duplikater fra original df, men fjerner fra ny df", {
  eksport_gammel <- dplyr::tibble(
    dato = c("01.01.2026", "01.01.2026"),
    belop = c(100, 100)
  )
  eksport_ny <- dplyr::tibble(
    dato = c("01.02.2026", "01.01.2026"),
    belop = c(200, 100)
  )

  # slå sammen, med de stabile kolonnene som nøkkel.
  resultat <- kombiner(
    eksport_gammel,
    eksport_ny,
    nokkel_kol = c("dato", "belop")
  )

  # alle radene overlevde. kun duplikater som finnes i begge df skal fjernes
  expect_equal(nrow(resultat), 3)
  expect_true("01.02.2026" %in% resultat$dato)
})


test_that("kombiner beholder duplikater fra original df og kaster duplikater som finnes i begge", {
  eksport_gammel <- dplyr::tibble(
    dato = c("01.01.2026", "01.01.2026"),
    belop = c(100, 100),
    kilden = c(1, 1)
  )
  eksport_ny <- dplyr::tibble(
    dato = "01.01.2026",
    belop = 100,
    kilden = 2
  )

  # slå sammen, med de stabile kolonnene som nøkkel.
  resultat <- kombiner(
    eksport_gammel,
    eksport_ny,
    nokkel_kol = c("dato", "belop")
  )

  # kun rader fra original df overlever. duplikater som finnes i begge df skal fjernes
  expect_equal(nrow(resultat), 2)
  expect_equal(unique(resultat$kilden), 1)
})

test_that("kombiner av et datasett med seg selv gir datasettet uendret", {
  eksport <- dplyr::tibble(
    dato = c("01.01.2026", "02.01.2026", "03.01.2026"),
    belop = c(100, 200, 300)
  )

  resultat <- kombiner(eksport, eksport, nokkel_kol = c("dato", "belop"))

  expect_equal(nrow(resultat), 3) # ingen dobling
  expect_equal(resultat, eksport) # nøyaktig samme data tilbake
})
