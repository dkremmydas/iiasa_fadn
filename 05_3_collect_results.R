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

  # what is the pattern of the gdx files to read in the load_folder (regular expression)
  gdxfile_patt = "results*new_approach.gdx",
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

TABLE_AB <- merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data, "dictionary.xlsx"), "TF14"))[, .(TF14, TF14.text, TF8.text, TF3.text)],
  by = "TF14"
)


## [COST_RESULTS_MODEL] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/


COST_RESULTS_MODEL <- read_from_many_gdxs(
  symbol = "report_model",
  gdxfile_patt = paste0(CONFIG$database_dir, "/", CONFIG$save_folder, "/", CONFIG$gdxfile_patt),
  custom_colnames = c("YEAR", "nuts2", "variable")
)$DATA

saveRDS(COST_RESULTS_MODEL, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_RESULTS_MODEL.RDS"))


## [COST_RESULTS_FARMS] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/


COST_RESULTS_FARMS <- read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = paste0(CONFIG$database_dir, "/", CONFIG$save_folder, "/", CONFIG$gdxfile_patt),
  custom_colnames = c("ID", "YEAR", "cost", "crop", "source","variable")
)$DATA

COST_RESULTS_FARMS[,YEAR:=as.numeric(as.character(YEAR))]



## [COST_ESTIMATES] ----
#' ------------------------------------------------------------------------------
#' Average values for NUTS0,NUTS1,NUTS2

tmp1 = merge(
  COST_RESULTS_FARMS[variable=="cost_ha",.(ID,YEAR,cost,crop,value)],
  TABLE_AB[,.(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14)],
  by=c("ID", "YEAR")
)



COST_ESTIMATES <- rbindlist(use.names = T, list(
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS0"),
    by = .(YEAR, cost, crop, nuts = NUTS0, TF14)
  ],
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS1"),
    by = .(YEAR, cost, crop, nuts = NUTS1, TF14)
  ],
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS2"),
    by = .(YEAR, cost, crop, nuts = NUTS2, TF14)
  ],
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS0", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS0)
  ],
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS1", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS1)
  ],
  tmp1[, .(mean.val = mean(value), sd.val = sd(value), q25 = quantile(value, 0.25), q50 = quantile(value, 0.5), q75 = quantile(value, 0.75), N = .N, NUTS.res = "NUTS2", TF14 = "all TFs"),
    by = .(YEAR, cost, crop, nuts = NUTS2)
  ]
))






## [COST_RESULTS_FARMS_EXCEL] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/

EXCEL.list[["COST_RESULTS_FARMS"]] = list(
  "Total cost per activity and farm" = dcast(
    rbindlist(use.names = T, list(
    COST_RESULTS_FARMS[variable=="cost_ha",.(variable="est cost/ha",value = sum(value)), by = .(ID, YEAR, crop)],
    COST_RESULTS_FARMS[variable=="total_cost",.(variable="est cost",value = sum(value)), by = .(ID, YEAR, crop)],
    COST_RESULTS_FARMS[variable=="total_cost_share",.(variable="est cost share",value = sum(value)), by = .(ID, YEAR, crop)],
    COST_RESULTS_FARMS[variable=="outval_share",.(variable="obs outval share",value = sum(value)), by = .(ID, YEAR, crop)],
    COST_RESULTS_FARMS[variable=="trgt_outvalue_share",.(variable="trgt outval share",value = sum(value)), by = .(ID, YEAR, crop)]
  )),
  ID + YEAR + crop ~ variable,
  value.var = "value",
  )[, c("ID", "YEAR", "crop", "est cost/ha", "est cost", "est cost share", "obs outval share", "trgt outval share"), with=FALSE]
)



# Save data ----
#' ------------------------------------------------------------------------------

saveRDS(COST_RESULTS_MODEL, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_RESULTS_MODEL.RDS"))
saveRDS(COST_RESULTS_FARMS, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_RESULTS_FARMS.RDS"))
saveRDS(COST_ESTIMATES, file.path(CONFIG$database_dir, CONFIG$save_folder, "COST_ESTIMATES.RDS"))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "_collected_results.xlsx"))