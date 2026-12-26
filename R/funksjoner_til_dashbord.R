# Egen fil for funksjoner som brukes i budsjettdash.qmd.
# Gjort for å ikke laste inn alle pakkene når man bare rendrer dashbordet.

#' Eksponentielt vektet glidende gjennomsnitt (EWMA)
#'
#' Glatter en tidsordnet tallrekke slik at nyere verdier teller mer enn eldre.
#' Brukes i dashbordet til å estimere «typisk» månedskostnad.
#'
#' Rekursjon: s_1 = x_1, og s_t = alpha * x_t + (1 - alpha) * s_(t-1) for t >= 2.
#' Vekten på en observasjon k steg tilbake avtar som (1 - alpha)^k.
#'
#' @param x     Numerisk vektor i tidsrekkefølge (eldst først). Kallstedet må
#'              sortere selv (`arrange(maaned_start)`) — funksjonen antar
#'              rekkefølgen.
#' @param alpha Glattingsparameter i (0, 1). Stor alpha = følger nyeste tall
#'              tett; liten alpha = tregere og glattere. Omregning fra
#'              halveringstid H (måneder): alpha = 1 - 0.5^(1/H).
#' @return Numerisk vektor like lang som x — den glattede serien. Siste element
#'         er det recency-vektede nivået «nå».
#'
#' Se docs/ewma.md for matematikken (utledning, valg av H, seeding).
ewma <- function(x, alpha) {
  s = numeric(length(x)) #Lager tom vektor med lengden til serien

  for (i in seq_along(x)) {
    if (i == 1) {
      s_t = x[i] #Første tall i s er identisk med x
    } else {
      s_t = alpha * x[i] + (1 - alpha) * s[(i - 1)]
    }
    s[i] = s_t
  }
  return(s)
}

#' Les dashbordets konfigurasjon (navn, inntekter, barnetrygd)
#'
#' Personlige verdier holdes utenfor koden: `konfig.yml` er gitignored, mens
#' `konfig_eksempel.yml` er committet og fungerer som mal og reserve. Finnes
#' ikke den private fila, brukes eksempelfila — med en melding, så man ikke
#' ser eksempeltall uten å vite det.
#'
#' @param sti     Sti til privat konfigurasjon.
#' @param reserve Sti til eksempelkonfigurasjon som brukes hvis `sti` mangler.
#' @return Liste med `personer` (a og b, hver med `navn` og `lonn`) og
#'         `barnetrygd` (`belop` og `mottaker`).
les_konfig <- function(sti = "konfig.yml", reserve = "konfig_eksempel.yml") {
  if (file.exists(sti)) {
    konfig <- yaml::read_yaml(sti)
  } else {
    message("Fant ikke ", sti, " – bruker ", reserve, " (eksempelverdier).")
    konfig <- yaml::read_yaml(reserve)
  }

  # Feil tidlig og tydelig: en skrivefeil i mottaker ville ellers gjort at
  # barnetrygden stille forsvant fra regnestykket
  if (!konfig$barnetrygd$mottaker %in% c("a", "b")) {
    stop("barnetrygd$mottaker må være \"a\" eller \"b\", ikke \"",
         konfig$barnetrygd$mottaker, "\"")
  }

  konfig
}
