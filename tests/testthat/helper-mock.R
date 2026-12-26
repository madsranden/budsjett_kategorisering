# helper-mock.R — lastes automatisk av testthat før test-filene (helper-*.R),
# på samme måte som setup.R.
#
# testthat::local_mocked_bindings() krever en pakke lastet via pkgload og virker
# derfor ikke i et rent source()-basert prosjekt som dette. lokal_mock() gjør
# det samme for hånd, og det er egentlig hele mekanismen bak all mocking:
#   1. ta vare på originalen
#   2. bytt bindingen i det globale miljøet (der hent_kpi() slår opp navnet sitt)
#   3. sett originalen tilbake når den kallende test_that-blokka slutter
# withr::defer() gjør steg 3: den registrerer opprydningen på test-miljøet, så
# den kjører automatisk uansett om testen passerer, feiler eller kaster.
lokal_mock <- function(navn, verdi, .miljo = parent.frame()) {
  original <- get(navn, envir = globalenv())
  assign(navn, verdi, envir = globalenv())
  withr::defer(assign(navn, original, envir = globalenv()), envir = .miljo)
}
