# EWMA — eksponentielt vektet glidende gjennomsnitt

Forklaring av `ewma()` (`R/funksjoner_til_dashbord.R`) og matematikken bak.
Funksjonen brukes i `budsjettdash.qmd` til å estimere familiens «typiske»
månedskostnad slik at nyere måneder teller mer enn eldre.

---

## 1. Hva den løser

Vi vil ha ett tall for «hva koster en typisk måned nå?», som familien deler
fellesutgiftene etter. Et vanlig gjennomsnitt over hele historikken lar en
måned fra to år siden telle like mye som forrige måned — men forbruksmønsteret
endrer seg (flytting, barn, ny jobb). EWMA løser dette ved å la vekten avta bakover i tid.

---

## 2. Rekursjonen (definisjonen)

La $x_1, x_2, \dots, x_n$ være månedstotalene i tidsrekkefølge (eldst først).
Den glattede serien $s$ bygges ett element om gangen:

$$
s_1 = x_1, \qquad
s_t = \alpha\, x_t + (1-\alpha)\, s_{t-1} \quad (t \ge 2)
$$

- $\alpha \in (0, 1)$ er **glattingsparameteren**.
- Hvert steg er en vektet blanding: en andel $\alpha$ av *denne* månedens verdi,
  og $(1-\alpha)$ av alt vi visste fra før.
- Stor $\alpha$ → reagerer raskt, følger nyeste tall tett.
- Liten $\alpha$ → treg og glatt, nærmer seg vanlig snitt.

En nyttig omskriving:

$$
s_t = s_{t-1} + \alpha\,(x_t - s_{t-1})
$$

«Ta forrige anslag, og juster det litt mot det du nettopp så.» $\alpha$ er hvor
mye du lar deg overbevise av den ferske observasjonen.

---

## 3. Hvorfor «eksponentiell»?

Skriver man rekursjonen ut, ser vi vektene på de historiske verdiene:

$$
s_t = \alpha x_t + \alpha(1-\alpha) x_{t-1} + \alpha(1-\alpha)^2 x_{t-2} + \cdots
$$

Vekten på en observasjon $k$ steg tilbake er proporsjonal med $(1-\alpha)^k$ —
en **geometrisk (eksponentiell) avtaking**. Ingenting kastes brått bort (ulikt
et glidende snitt med fast vindu); gammelt forbruk tones jevnt ut.

### Vekten på hver måned

For endepunktet $s_n$ kan vekten skrives eksplisitt. La $k$ betegne
måneder tilbake fra nyeste måned ($k = 0$ nyeste, $k = n-1$ eldste). Da er

$$
w(k) = \alpha\,(1-\alpha)^k
$$

for alle måneder unntatt den eldste. Den eldste (seedet $x_1$, $k = n-1$)
mangler $\alpha$-faktoren:

$$
w_{\text{eldst}} = (1-\alpha)^{\,n-1}
$$

Seedingen forklares i punkt 5. Vektene summerer til 1, så $s_n$ er et ekte
vektet snitt.

---

## 4. Halveringstid ↔ $\alpha$ (knappen vi skrur på)

$\alpha$ er abstrakt. Vi kan heller tenke i **halveringstid** $H$: hvor mange
måneder tilbake før en verdi teller halvparten. Kravet $(1-\alpha)^H = \tfrac12$
gir:

$$
\boxed{\;\alpha = 1 - \left(\tfrac{1}{2}\right)^{1/H}\;}
$$

| $H$ (mnd) | $\alpha$ |
|----------:|---------:|
| 3         | 0.206 |
| 6         | 0.109 |
| 12        | 0.056 |

I koden: `alpha <- 1 - 0.5^(1/H)`.

---

## 5. Seeding og initialiseringsskjevhet

Første måned har ingen fortid å blande inn, så vi seeder $s_1 = x_1$. Prisen er
at endepunktet legger en ekstra vekt på nettopp den første, tilfeldige
observasjonen:

$$
\text{vekt på } x_1 \text{ i } s_n = (1-\alpha)^{\,n-1} = 0.5^{\,(n-1)/H}
$$

Med ca. $n = 24$ måneder data:

| $H$ | vekt på aller første måned |
|----:|---------------------------:|
| 3   | ~0,5 % |
| 6   | ~7 % |
| 12  | ~26 % |

Dette kalles **initialiseringsskjevhet**, og er verst når serien er kort i
forhold til $H$.

### Valg av $H$ i dette prosjektet

Satt til **`H = 3`** (i `budsjettdash.qmd`, setup-blokka). Avveiningen:

- Sesong (jul, ferie) trekker mot lang $H$ (f.eks ~12), som midler over en årssyklus.
- Men vi har foreløpig < 2 års data, og da legger $H = 12$ ~26 % vekt på én
  enkelt startmåned (se over). $H = 3$ gir ~0,5 %.

Vurder $H = 6$ når historikken blir lengre, for da faller
initialverdiens vekt til noen få prosent selv ved lang halveringstid.

---

## 6. Koblingen til dashbordet

Både figuren «Kostnad over tid» og verdiboksen «Totale utgifter» bruker samme
`ewma()`, samme månedstotaler og samme `alpha_ewma` (definert i setup-blokka).
Derfor er **endepunktet på den stiplede linja i figuren nøyaktig tallet i
verdiboksen** — én felles kilde til sannhet. 

---

## Grundigere forklaring

- **Hyndman & Athanasopoulos, *Forecasting: Principles and Practice* (3. utg.)**,
  kap. 8 «Exponential smoothing»:
  <https://otexts.com/fpp3/expsmooth.html>
- **NIST/SEMATECH e-Handbook of Statistical Methods**, «Single Exponential
  Smoothing»: <https://www.itl.nist.gov/div898/handbook/pmc/section4/pmc431.htm>
- **Wikipedia**, «Exponential smoothing» og «Moving average § Exponential moving
  average» — oppslag for formlene og $\alpha \leftrightarrow n$.
