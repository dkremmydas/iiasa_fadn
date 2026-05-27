#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to compare the cost allocation results with the validation data on the external folder
#' 
#' Details:
#' - We will compare the cost estimation (mean.val) with the benchmark (benchmark.mean) for each NUTS0-year combination.
#' - We will calculate the following metrics for each cost category and each crop, comparing the cost estimation with the benchmark:
#' 1. Mean Error (ME): The average of the differences between the estimated costs and the benchmark costs.
#' 2. Mean Absolute Error (MAE): The average of the absolute differences between the estimated costs and the benchmark costs.
#' 3. Root Mean Squared Error (RMSE): The square root of the average of the squared differences between the estimated costs and the benchmark costs.
#' 4. Mean Absolute Percentage Error (MAPE): The average of the absolute percentage differences between the estimated costs and the benchmark costs.
#' 5. Normalized RMSE (NRMSE): The RMSE divided by the mean of the benchmark costs, to provide a relative measure of error.
#' 6. Correlation: The correlation coefficient between the estimated costs and the benchmark costs, to measure the strength of the linear relationship.
#' 7. R-squared: The proportion of variance in the benchmark costs that is explained by the estimated costs, to measure the goodness of fit.
#' 
#' We use two different sets of validatiob/benchmark data:
#' 1. Bnechmark from the joint paper between IIASA and JRC
#' 2. global_agricost
#'
#' We also compare the ranges of the cost estimations (q25-q75) with the ranges of the benchmark (q25-q75) 
#' and we count the number of farms that have a cost different from twice the benchmark (estimate > 2*benchmark or estimate < 0.5*benchmark).
#' 
#' 
#'   TODO:
#'  - Estimate quantity of input per hectare by dividing the estimation per hectare to an assumed price of the input. Take prices from eurostat or capri
#'  - 
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 15/April/2026
#'
#' ------------------------------------------------------------------------------


# Setup ----
#' ------------------------------------------------------------------------------


# Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)

options(width = 200, scipen = 999)


# Add data to save to the debug excel here
#
# Examples:
#
# #it will create a sheet named "Relative supply" and put the data there
# EXCEL.list[["Relative supply"]] = copy(tmp1)
#
# #it will create a sheet named "Absolute supply" and put the tmp1 and tmp2 there
# #In the top of the tmp1 data it will write "data 1" and in the top of "tmp" it will write "data 2"
# EXCEL.list[["Absolute supply"]] = list(
#   "data 1" = copy(tmp1),
#   "data 2" = copy(tmp2)
# )
EXCEL.list <- list()

GDX.list <- list()

PLOT.list <- list()


## ..[CONFIG] Any other script configuration not in parameters ----

# Precedence of configuration (1 is higher, 4 is lower):
# 1. Enviromnment variables (e.g. DATABASE_DIR)
# 2. Command-line arguments (e.g. database_dir="your_database_dir")
# 3. config.ini (if exists)
# 4. Defaults in CONFIG list of the R script (as defined above)

#' If you want to use an element of the CONFIG list, within the CONFIG list, just refer to %element%.
#' For example the following line
#'   validation_path = "%external_data_dir%/validation_data_v2.xlsx",
#' will use the value of  CONFI$external_data_dir" defined somewhere else in the CONFIG to create the validation_path. 
#' This will happen at the end of all the parsing of the configuration, so you can refer to any element of the CONFIG in any other element of the CONFIG, 
#'    even if it is defined later in the list, or even if it loaded form config.ini 
#'    or from environment variables or command-line arguments.or from environment variables or command-line arguments.



CONFIG <- list(
  # Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  # what is the directory to load the data
  load_folder = "05_cost_allocation",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation",

  # Validation data path
  validation_path = "%external_data_dir%\\validation_data_v2.xlsx",

  # Where to save a report file of this step
  report_file = "_validation_report.xlsx",

  #' The years we did allocation estimations. It should be the same as in the file 05_1_cost_allocation_prepare_data.R.
  years = list(
    "2020" = c(2020),
    "2014-2020" = c(2014:2020)
  ),

  #' Map of the years of the estimations to the years in the validation data.
  #' Name of the list is the year in ifmcap estimation data (year column) and the value is the year(s) in the validation data (year column).
  years_map = list(
    "2014-2020" = c("2015-2019", "2016", "2014", "2015", "2016", "2017", "2018", "2019"),
    "2020" = c("2019/20")
  ),

  #' Map of the costs in the estimations to the costs in the validation data.
  #' Name of the list is the cost in ifmcap estimation data (cost column) and the value is the cost(s) in the validation data (cost column).
  costs_map = list(
    "ISED_V" = c("var_costs_seeds_and_planting_stock", "aggr_cost_seed"),
    "IPROT_V" = c("var_costs_pesticides", "var cost plant protection", "aggr_cost_plant_protection"),
    "LABOR_VALUE" = c("var cost labor", "aggr_cost_personnel"),
    "IFERT_V" = c("var cost fertilizer", "var_costs_fertilisers", "aggr_cost_fertilizer"),
    "ICRPOTH_V" = c("var_costs_others", "var cost other", "aggr_cost_other")
  ),

  #' Map of the nuts codes of the estimations to the nuts codes in the validation data.
  #' NAme of the list is the country in ifmcap estimation data (NUTS0 column) and hte value is the nuts code(s) in the validation data (country column).
  nuts_map = list(
    "AT" = c("AUT"),
    "CZ" = c("CZE"),
    "DE" = c("GER"),
    "ES" = c("ESP")
  ),

  #' Map of the activities in the estimations to the activities in the validation data.
  #' Name of the list is the activity in IFMCAP and and the value is the activity in the validation data (activity column).
  activity_map = list(
    "CBRL" = c("Barley", "Winter barley", "Spring barley"),
    "CWHTD" = c("Durum wheat"),
    "CWHTC" = c("Wheat", "Winter wheat", "Spring wheat", "Common wheat and spelt"),
    "CRYE" = c("Rye"),
    "CPOT" = c("Potatoes"),
    "COAT" = c("Oats"),
    "CSUGBT" = c("Sugarbeets"),
    "CCOTN" = c("Cotton"),
    "CRAPE" = c("Rapeseed"),
    "CSOYA" = c("Soya")
  ),
  ifmcap_cost_text = list(
    "ISED_V" = "Seed and planting stock",
    "IPROT_V" = "Pesticides",
    "LABOR_VALUE" = "Labor",
    "IFERT_V" = "Fertilizer",
    "ICRPOTH_V" = "Other costs",
    "ICNTR_V" = "Contract work",
    "IHFULS_V" = "Fuel and lubricants",
    "IWATR_V" = "Water",
    "LABOR_VALUE" = "Labor"
  ),
  TF14_to_keep = c("15", "16")
)


# Parse command-line arguments and update CONFIG
## example: Rscript your_script.R database_dir="your_database_dir" capri_prices="your_capri_prices" save_gdx="your_save_gdx"
args <- commandArgs(trailingOnly = TRUE)

if (length(args) > 0) {
  for (arg in args) {
    if (grepl("=", arg)) {
      key_value <- strsplit(arg, "=")[[1]]
      key <- trimws(key_value[1])
      value <- trimws(key_value[2])
      CONFIG[[key]] <- value
    }
  }
}

# Parse config.ini and update CONFIG
config_ini_path <- file.path(CONFIG$database_dir, "config.ini")
if (file.exists(config_ini_path)) {
  # Read the config file and update CONFIG
  message("Loading configuration from ", config_ini_path)
  config_lines <- readLines(config_ini_path)
  for (line in config_lines) {
    if (grepl("=", line)) {
      key_value <- strsplit(line, "=")[[1]]
      key <- trimws(key_value[1])
      value <- trimws(key_value[2])
      CONFIG[[key]] <- value
    }
  }
}

# Read environment variables and update CONFIG
env_vars <- list(
  database_dir = "IIASA_FADN_DATABASE_DIR"
)
for (var in names(env_vars)) {
  if (!Sys.getenv(env_vars[[var]]) == "") {
    CONFIG[[var]] <- Sys.getenv(env_vars[[var]])
  }
}


#Replace the references to other CONFIG elements in the CONFIG list
for (key in names(CONFIG)) {
  value <- CONFIG[[key]]
  if (is.character(value) && grepl("%.+%", value)) {

    ref_key <- sub(".*%([^%]+)%.*", "\\1", value)
    ref_value <- CONFIG[[ref_key]]
    if (is.character(ref_value)) {
      value <- gsub(paste0("%", ref_key, "%"), ref_value, value, fixed = TRUE)
    }
    message("CONFIG element '", key, "' after parsing references: ", value)
    CONFIG[[key]] <- value
  }
}

print(CONFIG)


# Functions ----
#' ------------------------------------------------------------------------------

calculate_benchmark_metrics <- function(data, estimation_col, benchmark_col) {
  # Extract columns
  est <- data[[estimation_col]]
  bench <- data[[benchmark_col]]

  # Keep only complete cases
  valid <- complete.cases(est, bench)
  est <- est[valid]
  bench <- bench[valid]

  # Errors
  error <- est - bench
  abs_error <- abs(error)
  squared_error <- error^2

  # Basic measures
  ME <- mean(error)
  MAE <- mean(abs_error)
  RMSE <- sqrt(mean(squared_error))

  # Percentage error: exclude zero benchmark values
  nonzero <- bench != 0

  MAPE <- if (any(nonzero)) {
    mean(abs_error[nonzero] / abs(bench[nonzero])) * 100
  } else {
    NA_real_
  }

  # Normalized RMSE
  NRMSE_mean <- RMSE / mean(abs(bench))
  NRMSE_range <- RMSE / (max(bench) - min(bench))

  # Correlation
  correlation <- if (length(unique(est)) > 1 && length(unique(bench)) > 1) {
    cor(est, bench)
  } else {
    NA_real_
  }

  # R-squared against benchmark
  SST <- sum((bench - mean(bench))^2)
  SSE <- sum((est - bench)^2)

  R2 <- if (SST > 0) {
    1 - SSE / SST
  } else {
    NA_real_
  }

  # Return results
  list(
    n = length(est),
    mean_error = ME,
    mean_absolute_error = MAE,
    root_mean_squared_error = RMSE,
    mean_absolute_percentage_error = MAPE,
    normalized_rmse_mean = NRMSE_mean,
    normalized_rmse_range = NRMSE_range,
    correlation = correlation,
    r_squared = R2
  )
}


# Load data ----
#' ------------------------------------------------------------------------------

## [TABLE_AB] ----
#' ------------------------------------------------------------------------------
tmp1 <- readRDS(file.path(CONFIG$database_dir, "04_impute", "TABLE_AB.RDS"))[order(YEAR, decreasing = T)]

TABLE_AB <- list()

for (y in names(CONFIG$years)) {
  TABLE_AB <- rbindlist(use.names = T, list(
    TABLE_AB,
    tmp1[YEAR %in% CONFIG$years[[y]]][, .(
      YEAR = y, NUTS0 = head(NUTS0, 1), NUTS2 = head(NUTS2, 1), NUTS1 = head(NUTS1, 1),
      TF14 = head(TF14, 1), TF8 = head(TF8, 1), SIZ6 = head(SIZ6, 1), SIZC = head(SIZC, 1),
      ORGANIC = head(ORGANIC, 1), SYS02 = head(SYS02, 1)
    ), by = ID]
  ))
}

TABLE_AB <- merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), sheet = "ESC"))[, .(SIZC = ESC, ESC6.text = factor(ESC6.text))],
  all.x = T, by = "SIZC"
)

TABLE_AB <- merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), sheet = "TF14"))[, .(TF14, TF3.text = factor(TF3.text))],
  all.x = T, by = "TF14"
)


## [COST_RESULTS] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/

tmp1 <- read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = paste0(CONFIG$database_dir, "/", CONFIG$load_folder, "/results*.gdx"),
  custom_colnames = c("ID", "variable", "YEAR", "cost", "crop"),
  filters = list(variable = c("unit_cost_corr"))
)$DATA


tmp1 <- merge(
  tmp1, TABLE_AB,
  by = c("ID", "YEAR")
)

COST_RESULTS <- tmp1[TF14 %in% CONFIG$TF14_to_keep]


## [COST_ESTIMATES] ----
#' ------------------------------------------------------------------------------
#' Average values for NUTS0,NUTS1,NUTS2


COST_ESTIMATES <- rbindlist(use.names = T, list(
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS0"),
    by = .(YEAR, cost, crop, nuts = NUTS0, TF14)
  ],
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS1"),
    by = .(YEAR, cost, crop, nuts = NUTS1, TF14)
  ],
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS2"),
    by = .(YEAR, cost, crop, nuts = NUTS2, TF14)
  ],
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS0", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS0)
  ],
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS1", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS1)
  ],
  COST_RESULTS[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS2", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS2)
  ]
))

COST_ESTIMATES <- merge(
  COST_ESTIMATES,
  ifmcapRtools::list_flat_to_DT(CONFIG$ifmcap_cost_text, c("cost.text", "cost")),
  by = "cost"
)

COST_ESTIMATES <- merge(
  COST_ESTIMATES,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), sheet = "CROPS"))[, .(crop = d.fadn, crop.text = Crop)][!is.na(crop)],
  by = "crop"
)


## [GLOBAL_AGRICOST_DATA] ----
#' ------------------------------------------------------------------------------
#' This is a validation set 


## [VALIDATION_DATA] ----
#' ------------------------------------------------------------------------------
#' Source of the validation data is the cost allocation paper that was prepared jointly between IIASA and JRC and 
 
tmp1 <- data.table(
  openxlsx::read.xlsx(file.path(CONFIG$validation_path),
    sheet = "validation_data_v2"
  )
)
tmp1[,LINE:= .I]

tmp2 <- merge(
  tmp1,
  ifmcapRtools::list_flat_to_DT(CONFIG$activity_map, c("activity", "activity_ifmcap")),
  by = "activity"
)

tmp3 <- merge(
  tmp2,
  ifmcapRtools::list_flat_to_DT(CONFIG$years_map, c("year", "year_ifmcap")),
  by = "year"
)

tmp4 <- merge(
  tmp3,
  ifmcapRtools::list_flat_to_DT(CONFIG$nuts_map, c("country", "NUTS0")),
  by = "country"
)

VALIDATION_DATA <- merge(
  tmp4,
  ifmcapRtools::list_flat_to_DT(CONFIG$costs_map, c("item", "cost_ifmcap")),
  by = "item"
)


EXCEL.list[["VALIDATION_DATA"]] <- list(
  "Number of data points per NUTS0 and activity" = dcast(VALIDATION_DATA[, .(N = .N), by = .(NUTS0, activity_ifmcap)], NUTS0 ~ activity_ifmcap, value.var = "N", fill = 0),
  "Number of data points per NUTS0 and cost" = dcast(VALIDATION_DATA[, .(N = .N), by = .(NUTS0, cost_ifmcap)], NUTS0 ~ cost_ifmcap, value.var = "N", fill = 0),
  "Number of data points per NUTS0 and year" = dcast(VALIDATION_DATA[, .(N = .N), by = .(NUTS0, year_ifmcap)], NUTS0 ~ year_ifmcap, value.var = "N", fill = 0),
  "Number of data points per NUTS0-nuts_code combination" = VALIDATION_DATA[, .(N = .N), by = .(NUTS0, nuts_code)]
)


# Analysis -----
#' ------------------------------------------------------------------------------


## Metrics ----
#' ------------------------------------------------------------------------------
#' for each cost category and each crop, calculate the metric using the function calculate_benchmark_metrics defined above, 
#' comparing the cost estimation (mean.val) with the benchmark (benchmark.mean) for each NUTS0-year combination. 
#' The metrics are estimated for each crop over all crop mean values of the results and the benchmark data


METRICS <- data.table(
  TF14 = character(),
  NUTS.res = character(),
  cost = character(),
  metric=character(),
  value = numeric()
)

tf14.sel = "all TFs"
NUTS.res.sel = "NUTS0"
YEAR.sel = "2014-2020"

for(cost_i in unique(VALIDATION_DATA$cost_ifmcap)) {

    tmp <- merge(
      COST_ESTIMATES[TF14==tf14.sel & cost == cost_i &  NUTS.res == NUTS.res.sel & YEAR == YEAR.sel],
      VALIDATION_DATA[cost_ifmcap == cost_i  & region_type == "NUTS0" & year_ifmcap == YEAR.sel ,
      .(benchmark.mean=mean(value),benchmark_lines=paste0(LINE,collapse = ",")), 
      by = .(year_ifmcap, cost_ifmcap, activity_ifmcap, NUTS0)
      ],
      by.x = c("YEAR", "cost", "crop", "nuts"),
      by.y = c("year_ifmcap", "cost_ifmcap", "activity_ifmcap", "NUTS0")
    )

    metrics_i <- calculate_benchmark_metrics(tmp,
      estimation_col = "mean.val",
      benchmark_col = "benchmark.mean"
    )

    METRICS = rbindlist(use.names = T, list(
      METRICS,
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "n",
        value = metrics_i$n
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_error",
        value = metrics_i$mean_error
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_absolute_error",
        value = metrics_i$mean_absolute_error
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "root_mean_squared_error",
        value = metrics_i$root_mean_squared_error
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_absolute_percentage_error",
        value = metrics_i$mean_absolute_percentage_error
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "normalized_rmse_mean",
        value = metrics_i$normalized_rmse_mean
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "normalized_rmse_range",
        value = metrics_i$normalized_rmse_range
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "correlation",
        value = metrics_i$correlation
      ),
      data.table(
        TF14 = tf14.sel,
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "r_squared",
        value = metrics_i$r_squared
      )
    ))
    
  }


METRICS[,metric := factor(metric, levels = c("n", "mean_error", "mean_absolute_error", "root_mean_squared_error", 
"mean_absolute_percentage_error", "normalized_rmse_mean", "normalized_rmse_range", "correlation", "r_squared"))]

EXCEL.list[["VALIDATION metrics"]] <- list(
  "Metrics comparing cost estimation with benchmark" = dcast(METRICS, TF14 + NUTS.res + cost  ~ metric, value.var = "value"),
  "Raw data" = copy(METRICS)
)


## NUTS0 level ----
#' ------------------------------------------------------------------------------

# aggregated differences
tmp1 <- merge(
  COST_ESTIMATES[NUTS.res == "NUTS0"],
  VALIDATION_DATA[, .(
    benchmark.mean = mean(value), benchmark.N = .N,
    benchmark.q25 = quantile(value, 0.25), benchmark.q50 = quantile(value, 0.5),
    benchmark.q75 = quantile(value, 0.75)
  ),
  by = .(year_ifmcap, cost_ifmcap, activity_ifmcap, NUTS0)
  ],
  by.x = c("YEAR", "cost", "crop", "nuts"),
  by.y = c("year_ifmcap", "cost_ifmcap", "activity_ifmcap", "NUTS0")
)


merge(
  COST_RESULTS[, .(ID, NUTS0, year_ifmcap = YEAR, cost_ifmcap = cost, activity_ifmcap = crop, cost_est = value)],
  VALIDATION_DATA[, .(benchmark.mean = mean(value)), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],
  by = c("NUTS0", "year_ifmcap", "cost_ifmcap", "activity_ifmcap")
)[NUTS0 == "AT" & year_ifmcap == "2014-2020" & cost_ifmcap == "ICRPOTH_V" & activity_ifmcap == "CBRL"]

# farm level differences
tmp2 <- rbindlist(use.names = T, list(
  # count farms
  merge(
    COST_RESULTS[, .(ID, NUTS0, year_ifmcap = YEAR, cost_ifmcap = cost, activity_ifmcap = crop, cost_est = value)],
    VALIDATION_DATA[, .(benchmark.mean = mean(value)), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],
    by = c("NUTS0", "year_ifmcap", "cost_ifmcap", "activity_ifmcap")
  )[, .(variable = "all farms", value = .N), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],

  # count farms with cost > 2*benchmark
  merge(
    COST_RESULTS[, .(ID, NUTS0, year_ifmcap = YEAR, cost_ifmcap = cost, activity_ifmcap = crop, cost_est = value)],
    VALIDATION_DATA[, .(benchmark.mean = mean(value)), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],
    by = c("NUTS0", "year_ifmcap", "cost_ifmcap", "activity_ifmcap")
  )[cost_est >= 2 * benchmark.mean][, .(variable = "farms exceeding 2xbenchmark", value = .N), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],

  # count farms with cost < 0.5*benchmark
  merge(
    COST_RESULTS[, .(ID, NUTS0, year_ifmcap = YEAR, cost_ifmcap = cost, activity_ifmcap = crop, cost_est = value)],
    VALIDATION_DATA[, .(benchmark.mean = mean(value)), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)],
    by = c("NUTS0", "year_ifmcap", "cost_ifmcap", "activity_ifmcap")
  )[cost_est < 0.5 * benchmark.mean][, .(variable = "farms below 0.5xbenchmark", value = .N), by = .(NUTS0, year_ifmcap, cost_ifmcap, activity_ifmcap)]
))


# ggplot to show with bars the q25-q75 of the cost estimations versus the q25-175 of the benchmark, with a point in the middle for the mean of the cost estimation and a point for the mean of the benchmark. One plot per cost, all crops in the same plot, one color per country (NUTS0) and one shape per year.


EXCEL.list[["VALIDATION results NUTS0"]] <- list(
  "Summary of differences (estimate - benchmark)" = tmp1[benchmark.N > 0,
    .(
      cost_est.mean = mean.val, benchmark_mean = benchmark.mean,
      cost_est.q = paste0(sprintf("%.2f", q25), "-", sprintf("%.2f", q75)),
      benchmark.q = paste0(sprintf("%.2f", benchmark.q25), "-", sprintf("%.2f", benchmark.q75)),
      N_cost_est = N, N_benchmark = benchmark.N
    ),
    by = .(YEAR, cost, crop, nuts)
  ],
  "Number of farms that have a cost different from twice the benchmark (estimate > 2*benchmark or estimate < 0.5*benchmark)" =
    dcast(
      tmp2, NUTS0 + year_ifmcap + cost_ifmcap + activity_ifmcap ~ variable,
      value.var = "value", fill = 0
    )[, ":="(
      share_exceeding_2xbenchmark = `farms exceeding 2xbenchmark` / `all farms`,
      share_below_0.5xbenchmark = `farms below 0.5xbenchmark` / `all farms`
    )],
  "Raw data" = copy(tmp1)
)


# Save data ----
#' ------------------------------------------------------------------------------

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))
