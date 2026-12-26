library(tidymodels) # rsample, recipes, parsnip, dials, tune, workflows, yardstick + dplyr, tidyr, tibble
library(themis) # step_upsample()
library(rpart) # motor for decision_tree
library(ranger) # motor for rand_forest
library(readr)
library(glmnet)
library(xgboost)
library(future)

#Leser data
df <- read_rds("data/trening/treningsdata_klargjort.rds")

df_kategorisert <- df %>%
  select(
    -c(
      beskrivelse,
      avsender,
      ukedag,
      utfort_dato,
      maaned,
      maaned_start,
      TOTAL,
      kpi,
      Belop_ut_reelle_kr
    )
  ) %>%
  select(type, Belop_ut, kategori, dag_mnd, kategorisert)


#Splitter i test og trening
set.seed(1234)
split <- initial_split(df_kategorisert, prop = 0.85, strata = kategori)
train <- training(split)
test <- testing(split)

set.seed(234)

folds <- vfold_cv(train, v = 10, strata = kategori)

####Lager oppskrifter ----
recipe_trees <- recipe(kategori ~ ., data = train) |>
  step_novel(all_nominal_predictors()) |>
  step_unknown(all_nominal_predictors()) |>
  step_upsample(kategori)

#xgb takler ikke faktorer
recipe_xgb <- recipe(kategori ~ ., data = train) |>
  step_novel(all_nominal_predictors()) |>
  step_unknown(all_nominal_predictors()) |>
  step_dummy(all_nominal_predictors(), one_hot = TRUE) |>
  step_zv(all_numeric_predictors()) |>
  step_upsample(kategori)

#Linear modell trenger egen oppskrift. Trenger dummy
recipe_lineaer <- recipe(kategori ~ ., data = train) |>
  step_novel(all_nominal_predictors()) |>
  step_unknown(all_nominal_predictors()) |>
  step_dummy(all_nominal_predictors()) |>
  step_zv(all_numeric_predictors()) |>
  step_upsample(kategori) |>
  step_normalize(all_numeric_predictors())

####Setter specs for modellene ----
glmnet_spec <- multinom_reg(penalty = tune(), mixture = tune()) |>
  set_engine("glmnet") |>
  set_mode("classification")

tree_spec <- decision_tree(
  cost_complexity = tune(),
  tree_depth = tune(),
  min_n = tune()
) %>%
  set_engine("rpart") %>%
  set_mode("classification")

rf_spec <- rand_forest(trees = 500, mtry = tune(), min_n = tune()) %>%
  set_engine("ranger") %>%
  set_mode("classification")

xgb_spec <- boost_tree(
  trees = 500,
  tree_depth = tune(),
  learn_rate = tune(),
  min_n = tune()
) |>
  set_engine("xgboost") |>
  set_mode("classification")

#Lager parameter_grid
glmnet_grid <- grid_regular(
  penalty(range = c(-5, 0)),
  mixture(range = c(0, 1)),
  levels = c(penalty = 20, mixture = 3)
)

tree_grid <- grid_regular(
  cost_complexity(range = c(-3, -0)), # log10-skala
  tree_depth(range = c(2, 6)),
  min_n(range = c(2, 20)),
  levels = 4 # hvor tett gridet skal være
)

rf_grid <- grid_regular(
  mtry(range = c(1, 4)),
  min_n(range = c(5, 60)),
  levels = 6
)

xgb_grid <- grid_regular(
  tree_depth(range = c(2, 6)), # grunne trær — konservativt
  learn_rate(range = c(-3, -0.5)), # log10-skala, lav
  min_n(range = c(5, 30)),
  levels = 4
)

###Setter sammen workflow
alle_wf <- bind_rows(
  workflow_set(
    preproc = list(tre = recipe_trees),
    models = list(
      rpart = tree_spec,
      ranger = rf_spec
    )
  ),
  workflow_set(
    preproc = list(xgb = recipe_xgb),
    models = list(xgboost = xgb_spec)
  ),
  workflow_set(
    preproc = list(lineaer = recipe_lineaer),
    models = list(glmnet = glmnet_spec)
  )
) |>
  option_add(grid = tree_grid, id = "tre_rpart") |>
  option_add(grid = rf_grid, id = "tre_ranger") |>
  option_add(grid = xgb_grid, id = "xgb_xgboost") |>
  option_add(grid = glmnet_grid, id = "lineaer_glmnet")

#Setter opp parallell før kjøring
plan(multisession, workers = parallel::detectCores() - 6) #Holder av noen kjerner til systemet

#Kjører tuning med kryssvalidering over alle modellene
tuned_alle <- alle_wf |>
  workflow_map(
    "tune_grid",
    resamples = folds,
    metrics = metric_set(accuracy, roc_auc),
    seed = 100,
    verbose = TRUE
  )

plan(sequential) # tilbake til vanlig modus

#Rangering: hele modellsammenligningen i én tabell (CV, samme folds)
rangering <- rank_results(
  tuned_alle,
  rank_metric = "roc_auc",
  select_best = TRUE
)
rangering

if (interactive()) {
  autoplot(tuned_alle, rank_metric = "roc_auc", select_best = TRUE)
}

#Vinner: beste workflow på CV roc_auc — testsettet brukes kun på denne
beste_id <- rangering |>
  filter(.metric == "roc_auc") |>
  slice(1) |>
  pull(wflow_id)

best_params <- tuned_alle |>
  extract_workflow_set_result(beste_id) |>
  select_best(metric = "roc_auc")

final_wf <- tuned_alle |>
  extract_workflow(beste_id) |>
  finalize_workflow(best_params)

# Sluttevaluering: last_fit() trener på treningsdelen av split og evaluerer på testdelen
last_rf <- last_fit(
  final_wf,
  split,
  metrics = metric_set(accuracy, kap, roc_auc)
)
collect_metrics(last_rf)

#Per kategori: total accuracy skjuler at småkategorier sliter
predictions_rf <- collect_predictions(last_rf)

predictions_rf %>%
  conf_mat(truth = kategori, estimate = .pred_class)

#Recall: hvor stor andel av hver fasit-kategori treffes?
#Lagres i objekt så utskriften og metrikkloggen bruker samme beregning
recall_per_kategori <- predictions_rf %>%
  group_by(kategori) %>%
  summarise(n_test = n(), recall = mean(.pred_class == kategori)) %>%
  arrange(recall)

recall_per_kategori

#Precision: hvor stor andel av prediksjonene på hver kategori stemmer?
predictions_rf %>%
  group_by(.pred_class) %>%
  summarise(n_pred = n(), precision = mean(.pred_class == kategori)) %>%
  arrange(precision)

#Retrener på alle data før lagring: testtallet fra last_fit gjelder
#som (forsiktig) estimat — den lagrede modellen kan ikke måles direkte
final_rf_fit <- fit(final_wf, df_kategorisert)
saveRDS(final_rf_fit, file = "modell.rds")

####Metrikklogg ----
#Én rad per kandidatmodell per trening i modell_metrikker.csv (gitignored):
#CV-tall for alle kandidatene, testmetrikker og recall kun på vinnerraden
#(testsettet brukes bare én gang — på vinneren).
#Ligger etter saveRDS: logg skrives bare for fullført trening med lagret modell.

#Kodeversjon — NA hvis git mangler eller kallet feiler (loggen skal ikke
#gjøre skriptet avhengig av git)
commit <- tryCatch(
  system2(
    "git",
    c("rev-parse", "--short", "HEAD"),
    stdout = TRUE,
    stderr = FALSE
  )[1],
  error = function(e) NA_character_,
  warning = function(w) NA_character_
)

#CV-tall per kandidat: rank_results(select_best = TRUE) viser alle metrikker
#for den roc_auc-valgte konfigurasjonen i hver workflow — accuracy-radene
#gjelder altså samme konfig som vant på roc_auc
cv_kandidater <- rangering %>%
  filter(.metric == "accuracy") %>%
  select(wflow_id, rank, cv_accuracy = mean, cv_se = std_err)

#Valgte hyperparametre per kandidat — kolonnene varierer per modell
#(mtry, penalty, learn_rate, ...), bind_rows() fyller NA på kryss
params_kandidater <- map(
  set_names(tuned_alle$wflow_id),
  \(id) {
    tuned_alle %>%
      extract_workflow_set_result(id) %>%
      select_best(metric = "roc_auc") %>%
      select(-.config)
  }
) %>%
  bind_rows(.id = "wflow_id")

#Motor per kandidat — utledes fra workflowen, ikke hardkodet
motor_kandidater <- tibble(
  wflow_id = tuned_alle$wflow_id,
  modell = map_chr(
    tuned_alle$wflow_id,
    \(id) extract_spec_parsnip(extract_workflow(tuned_alle, id))$engine
  )
)

#Testmetrikker og recall pivoteres til én bred rad (én kolonne per metrikk/kategori)
test_bred <- collect_metrics(last_rf) %>%
  select(.metric, .estimate) %>%
  pivot_wider(
    names_from = .metric,
    values_from = .estimate,
    names_prefix = "test_"
  )

recall_bred <- recall_per_kategori %>%
  select(kategori, recall) %>%
  pivot_wider(
    names_from = kategori,
    values_from = recall,
    names_prefix = "recall_"
  )

#Én rad per kandidat; test og recall joines kun inn på vinnerraden —
#left_join mot énrads-tibble-en gir de tre andre NA automatisk
logg_rader <- cv_kandidater %>%
  left_join(motor_kandidater, by = "wflow_id") %>%
  left_join(params_kandidater, by = "wflow_id") %>%
  left_join(
    bind_cols(tibble(wflow_id = beste_id), test_bred, recall_bred),
    by = "wflow_id"
  ) %>%
  mutate(
    tidspunkt = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    commit = commit,
    n_totalt = nrow(df_kategorisert),
    n_train = nrow(train),
    n_test = nrow(test)
  ) %>%
  select(-wflow_id) %>%
  relocate(tidspunkt, commit, modell, rank, n_totalt, n_train, n_test)

#Les–bind–skriv fremfor write_csv(append = TRUE): bind_rows() tåler at nye
#kategorier/modeller (punkt 11/12) gir nye kolonner — gamle rader får NA —
#og fila er liten nok til at full omskriving er gratis.
#tidspunkt/commit tvinges til tekst ved innlesing: en ren tallhash eller
#datoparsing ville ellers endre kolonnetypen ved rundturen.
loggfil <- "modell_metrikker.csv"
if (file.exists(loggfil)) {
  logg_rader <- bind_rows(
    read_csv(
      loggfil,
      col_types = cols(
        tidspunkt = col_character(),
        commit = col_character(),
        .default = col_guess()
      )
    ),
    logg_rader
  )
}
write_csv(logg_rader, loggfil)
