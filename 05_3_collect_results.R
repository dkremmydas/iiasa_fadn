#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to collect the results of the hpd estimation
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
  load_folder = "04_impute",

  # The years we are going to make input allocation estimations. They have to be the same as in 05_1_cost_allocation_prepare_data.R
  years = list(
    "2020" = c(2020),
    "2014-2020" = c(2014:2020)
  ),

   TF14_to_keep = c("15", "16"),


  # what is the pattern of the gdx files to read in the load_folder (regular expression)
  gdxfile_patt = "results.??.*.gdx",
  #gdxfile_patt = "results_test*.gdx",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation"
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



# Load data ----
#' ------------------------------------------------------------------------------



## [TABLE_AB] ----
#' ------------------------------------------------------------------------------

tmp1 <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "table_AB.RDS"))[order(YEAR, decreasing = T)]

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
  gdxfile_patt = file.path(CONFIG$database_dir,  CONFIG$save_folder, CONFIG$gdxfile_patt),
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








# Save data ----
#' ------------------------------------------------------------------------------

saveRDS(COST_RESULTS_MODEL, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_RESULTS_MODEL.RDS"))
saveRDS(COST_RESULTS_FARMS, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_RESULTS_FARMS.RDS"))
saveRDS(COST_ESTIMATES, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_ESTIMATES.RDS"))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "_collected_results.xlsx"))