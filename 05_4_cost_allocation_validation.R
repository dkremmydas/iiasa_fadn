#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to compare the cost allocation results with the validation data on the external folder
#' 
#' Details:
#' - We will compare the GLOBIOM cost estimation with the benchmark (benchmark.mean) for each NUTS0-year combination.
#' - We will calculate the following metrics for each cost category and each crop, comparing the cost estimation with the benchmark:
#' 1. Mean Error (ME): The average of the differences between the estimated costs and the benchmark costs.
#' 2. Mean Absolute Error (MAE): The average of the absolute differences between the estimated costs and the benchmark costs.
#' 3. Root Mean Squared Error (RMSE): The square root of the average of the squared differences between the estimated costs and the benchmark costs.
#' 4. Mean Absolute Percentage Error (MAPE): The average of the absolute percentage differences between the estimated costs and the benchmark costs.
#' 5. Normalized RMSE (NRMSE): The RMSE divided by the mean of the benchmark costs, to provide a relative measure of error.
#' 6. Correlation: The correlation coefficient between the estimated costs and the benchmark costs, to measure the strength of the linear relationship.
#' 7. R-squared: The proportion of variance in the benchmark costs that is explained by the estimated costs, to measure the goodness of fit.
#' 
#' We also compare the ranges of the GLOBIOM cost estimations (q25-q75) with the ranges of the benchmark (q25-q75) 
#' and we count the number of NUTS2 that have a cost different from twice the benchmark (estimate > 2*benchmark or estimate < 0.5*benchmark).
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
library(sf)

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

  #Globiom phase3 costs (previous estimations)
  phase3_costs_csv = "%external_data_dir%\\globiom_eu_crop_costs\\phase3_globiom_ready_crops_inputs_2014_2020.csv",

  cost_results_rds = "GLOBIOM_COSTS.RDS",


  # Where to save a report file of this step
  report_file = "_validation_report.xlsx",

  #' Ratio-to-facet-median breaks used to classify NUTS2 values on the maps, to spot extreme regions.
  #' A NUTS2 with value/median inside [0.5,2] is "normal"; below 0.2x or above 5x its facet median is "extreme".
  map_extreme_ratio_breaks = c(0, 0.2, 0.5, 2, 5, Inf),
  map_extreme_ratio_labels = c("< 0.2x median", "0.2x-0.5x median", "0.5x-2x median", "2x-5x median", "> 5x median"),

  #' The years we did allocation estimations. It should be the same as in the file 05_1_cost_allocation_prepare_data.R.
  years = list(
    "2020" = c(2020)
  ),

  #' Map of the years of the estimations to the years in the validation data.
  #' Name of the list is the year in ifmcap estimation data (year column) and the value is the year(s) in the validation data (year column).
  years_map = list(
    #"2014-2020" = c("2015-2019", "2016", "2014", "2015", "2016", "2017", "2018", "2019"),
    #"2020" = c("2019/20")
    "2020" = c("2015-2019", "2016", "2014", "2015", "2016", "2017", "2018", "2019","2019/20")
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
    "Barl" = c("Barley", "Winter barley", "Spring barley"),
    "Whea" = c("Durum wheat","Wheat", "Winter wheat", "Spring wheat", "Common wheat and spelt"),
    "Pota" = c("Potatoes"),
    "BeaD" = c("Peas"),
    "ChkP" = c("Peas"),
    "Cott" = c("Cotton"),
    "Rape" = c("Rapeseed","Rape and turnip rape"),
    "Soya" = c("Soya"),
    "Rice" = c("Rice"),
    "Corn" = c("Grain maize","Corn"),
    "Srgh" = c("Other cereals"),
    "Sunf" = c("Sunflower")

  ),
  cost_text = list(
    "ISED_V" = "Seed and planting stock",
    "IPROT_V" = "Pesticides",
    "LABOR_VALUE" = "Labor",
    "IFERT_V" = "Fertilizer",
    "ICRPOTH_V" = "Other costs",
    "ICNTR_V" = "Contract work",
    "IHFULS_V" = "Fuel and lubricants",
    "IWATR_V" = "Water",
    "LABOR_VALUE" = "Labor"
  )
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
  if (is.character(value) && length(value) == 1 && grepl("%.+%", value)) {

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


## [GLOBIOM_COSTS] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/

GLOBIOM_COSTS = readRDS(file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$cost_results_rds))



## [PHASE3_GLOBIOM_COST_DATA] ----
#' ------------------------------------------------------------------------------
#' These are the previous (before this project; LAMASUS) estimations.
#' We keep only 2020 data, and we will use it to compare with the new estimations.

tmp1 <- data.table(
  read.csv(file.path(CONFIG$phase3_costs_csv))
)

PHASE3_GLOBIOM_COST_DATA = tmp1[year==2020]



## [VALIDATION_DATA] ----
#' ------------------------------------------------------------------------------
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

VALIDATION_DATA[,year_ifmcap := as.numeric(as.character(year_ifmcap)) ]

METRICS <- data.table(
  NUTS.res = "NUTS0",
  cost = character(),
  metric=character(),
  value = numeric()
)


YEAR.sel = names(CONFIG$years_map)
NUTS.res.sel = "NUTS0"

for(cost_i in unique(VALIDATION_DATA$cost_ifmcap)) {

    tmp <- merge(
      GLOBIOM_COSTS[cost == cost_i & YEAR %in% YEAR.sel & CROPTECH=="IR"],
      VALIDATION_DATA[cost_ifmcap == cost_i  & region_type == "NUTS0" & year_ifmcap %in% YEAR.sel ,
      .(benchmark.mean=mean(value),benchmark_lines=paste0(LINE,collapse = ",")), 
      by = .(year_ifmcap, cost_ifmcap, activity_ifmcap, NUTS0)
      ],
      by.x = c("YEAR", "cost", "GLOBIOM_Species", "NUTS0"),
      by.y = c("year_ifmcap", "cost_ifmcap", "activity_ifmcap", "NUTS0")
    )

    metrics_i <- calculate_benchmark_metrics(tmp,
      estimation_col = "cost_ha",
      benchmark_col = "benchmark.mean"
    )

    METRICS = rbindlist(use.names = T, list(
      METRICS,
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "n",
        value = metrics_i$n
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_error",
        value = metrics_i$mean_error
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_absolute_error",
        value = metrics_i$mean_absolute_error
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "root_mean_squared_error",
        value = metrics_i$root_mean_squared_error
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "mean_absolute_percentage_error",
        value = metrics_i$mean_absolute_percentage_error
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "normalized_rmse_mean",
        value = metrics_i$normalized_rmse_mean
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "normalized_rmse_range",
        value = metrics_i$normalized_rmse_range
      ),
      data.table(
        NUTS.res = NUTS.res.sel,
        cost = cost_i,
        metric = "correlation",
        value = metrics_i$correlation
      ),
      data.table(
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
  "Metrics comparing cost estimation with benchmark" = dcast(METRICS, cost  ~ metric, value.var = "value"),
  "Raw data" = copy(METRICS)
)


## Mean and ranges in the NUTS0 level ----
#' ------------------------------------------------------------------------------

tmp1= copy(GLOBIOM_COSTS)[cost!="all costs"]
tmp1[,CROPTECH := factor(CROPTECH, levels = c("SS", "LI", "HI", "IR"))]

# aggregated differences
tmp2 <- merge(
   dcast(
    tmp1[YEAR==2020 & !CROPTECH=="SS",.(
      mean = mean(cost_ha,na.rm = TRUE),
      range = paste0(sprintf("%.2f", quantile(cost_ha, 0.25, na.rm = TRUE)), "-", sprintf("%.2f", quantile(cost_ha, 0.75, na.rm = TRUE))),
      N = .N
    ),
    by = .( cost, GLOBIOM_Species, NUTS0, CROPTECH)
  ],
  GLOBIOM_Species+NUTS0+cost~CROPTECH, value.var = c("mean", "range", "N")
   ),

  VALIDATION_DATA[year_ifmcap==2020, .(
    benchmark.mean = mean(value,na.rm = TRUE), benchmark.N = .N,
    benchmark.q25 = quantile(value, 0.25, na.rm = TRUE), benchmark.q50 = quantile(value, 0.5, na.rm = TRUE),
    benchmark.q75 = quantile(value, 0.75, na.rm = TRUE)
  ),
  by = .(year_ifmcap, cost_ifmcap, activity_ifmcap, NUTS0)
  ],
  by.x = c( "cost", "GLOBIOM_Species", "NUTS0"),
  by.y = c("cost_ifmcap", "activity_ifmcap", "NUTS0")
)



EXCEL.list[["VALIDATION results NUTS0"]] <- list(
  "Summary of differences (estimate - benchmark) for YEAR==2020" = tmp2[benchmark.N > 0,
    .(
      benchmark.N,estimation.N=N_IR,
      benchmark.mean,mean_LI,mean_HI,mean_IR,
      benchmark.range=paste0(sprintf("%.2f", benchmark.q25), "-", sprintf("%.2f", benchmark.q75)),
      range_LI,range_HI,range_IR
    ),
    by = .( cost, GLOBIOM_Species, NUTS0)
  ],
  "Raw data" = copy(tmp1)
)


## NUTS2 maps ----
#' ------------------------------------------------------------------------------
#'  Use the GLOBIOM costs to create maps of NUTS2 for each cost category and each crop for the year 2020.
#' One map per crop, with facets the crop categories
#' Do also one map with all crops together, using the all costs

NUTS_SHP = sf::st_read(file.path(CONFIG$external_data_dir, "gis", "NUTS_RG_20M_2016_3035.shp", "NUTS_RG_20M_2016_3035.shp"), quiet = TRUE)
NUTS_SHP0 = NUTS_SHP[NUTS_SHP$LEVL_CODE == 0, ]

map_xlim = c(2200000, 7150000)
map_ylim = c(1380000, 5500000)

extreme_colors = setNames(
  c("#2166ac", "#86b6ef", "#f0efec", "#efa9a0", "#b2182b"),
  CONFIG$map_extreme_ratio_labels
)

#One map per crop: facet panel per individual cost category (HI, 2020)
tmp1 = GLOBIOM_COSTS[YEAR == 2020 & CROPTECH == "HI" & cost != "all costs"]

for (crop_i in sort(unique(tmp1$GLOBIOM_Species))) {

  tmp2 = tmp1[GLOBIOM_Species == crop_i, .(NUTS_ID = GLOBIOM_NUTS_ID, cost, value = cost_ha)]

  #Classify each value against the median of its own facet (cost category), to flag NUTS2 that are extreme relative to their peers
  tmp2[, facet_median := median(value, na.rm = TRUE), by = cost]
  tmp2[, class := cut(value / facet_median,
    breaks = CONFIG$map_extreme_ratio_breaks,
    labels = CONFIG$map_extreme_ratio_labels,
    include.lowest = TRUE
  )]

  #Show the facet's median (EUR/ha) in its strip title, since the color classes are relative to it
  facet_labels_dt = unique(tmp2[, .(cost, facet_median)])
  facet_labels = setNames(sprintf("%s (median=%.0f EUR/ha)", facet_labels_dt$cost, facet_labels_dt$facet_median), facet_labels_dt$cost)

  tmp3 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp2$NUTS_ID), "NUTS_ID"], tmp2, by = "NUTS_ID")

  p = ggplot(tmp3) +
    geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
    geom_sf(aes(fill = class), color = "white", linewidth = 0.1) +
    coord_sf(xlim = map_xlim, ylim = map_ylim) +
    scale_fill_manual(name = "vs cost category median", values = extreme_colors, drop = FALSE, na.value = "grey80") +
    facet_wrap(~cost, labeller = as_labeller(facet_labels)) +
    ggtitle(paste0(crop_i, " - cost per ha by category (HI, 2020)")) +
    theme_void() +
    theme(plot.background = element_rect(fill = "white", color = NA))

  PLOT.list[[paste0("NUTS2 map - ", crop_i)]] = p

}


#One map with all crops together: facet panel per crop, using the "all costs" total (HI, 2020)
tmp4 = GLOBIOM_COSTS[YEAR == 2020 & CROPTECH == "HI" & cost == "all costs", .(NUTS_ID = GLOBIOM_NUTS_ID, GLOBIOM_Species, value = cost_ha)]

tmp4[, facet_median := median(value, na.rm = TRUE), by = GLOBIOM_Species]
tmp4[, class := cut(value / facet_median,
  breaks = CONFIG$map_extreme_ratio_breaks,
  labels = CONFIG$map_extreme_ratio_labels,
  include.lowest = TRUE
)]

facet_labels_dt = unique(tmp4[, .(GLOBIOM_Species, facet_median)])
facet_labels = setNames(sprintf("%s (median=%.0f EUR/ha)", facet_labels_dt$GLOBIOM_Species, facet_labels_dt$facet_median), facet_labels_dt$GLOBIOM_Species)

tmp5 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp4$NUTS_ID), "NUTS_ID"], tmp4, by = "NUTS_ID")

PLOT.list[["NUTS2 map - all crops (all costs)"]] = ggplot(tmp5) +
  geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
  geom_sf(aes(fill = class), color = "white", linewidth = 0.1) +
  coord_sf(xlim = map_xlim, ylim = map_ylim) +
  scale_fill_manual(name = "vs crop median", values = extreme_colors, drop = FALSE, na.value = "grey80") +
  facet_wrap(~GLOBIOM_Species, labeller = as_labeller(facet_labels)) +
  ggtitle("Total cost per ha (all costs) by crop (HI, 2020)") +
  theme_void() +
  theme(plot.background = element_rect(fill = "white", color = NA))



# Save data ----
#' ------------------------------------------------------------------------------

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "validation_maps"), showWarnings = FALSE)

for (plot_name in names(PLOT.list)) {
  ggsave(
    filename = file.path(CONFIG$database_dir, CONFIG$save_folder, "validation_maps", paste0(plot_name, ".png")),
    plot = PLOT.list[[plot_name]],
    width = 14, height = 10, dpi = 150, bg = "white"
  )
}
