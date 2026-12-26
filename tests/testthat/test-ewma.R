#Tester for ewma.R

test_that("ewma regner som forventet", {
  s <- ewma(x = c(100, 200, 300), alpha = 0.5)

  expect_equal(s, c(100, 150, 225))
})

test_that("ewma gir første verdi identisk som input", {
  x = c(100, 200)
  s <- ewma(x = x, alpha = 0.5)
  expect_equal(s[1], x[1])
})

test_that("ewma gir identisk output som input når input er uten variasjon", {
  x = c(100, 100, 100)
  s <- ewma(x = x, alpha = 0.5)
  expect_equal(x, s)
})

test_that("emwa gir identisk lengde som input", {
  x = c(100, 200)
  s <- ewma(x = x, alpha = 0.5)
  expect_equal(length(s), length(x))
})
