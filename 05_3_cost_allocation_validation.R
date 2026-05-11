#'------------------------------------------------------------------------------
#'
#' The purpose of this file is to compare the cost allocation results with the validation data on the external folder
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 15/April/2026
#'
#'------------------------------------------------------------------------------




#Setup ----
#'------------------------------------------------------------------------------


#Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)




#Add data to save to the debug excel here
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
EXCEL.list=list()

GDX.list=list()



##..[CONFIG] Any other script configuration not in parameters ----


CONFIG = list(
  #Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  #what is the directory to load the data
  load_folder =  "05_cost_allocation",

  #what is the directory to save the data from this step
  save_folder =  "05_cost_allocation",

  #Validation data path
  validation_path = "E:/iiasa_fadn/external_data/validation_data_v2.xlsx",

  #Where to save a report file of this step
  report_file="_validation_report.xlsx",

  #' Map of the years of the estimations to the years in the validation data. 
  #' Name of the list is the year in ifmcap estimation data (year column) and the value is the year(s) in the validation data (year column). 
  years_map = list(
    "2014-2020"= c("2015-2019"),
    "2020" = c("2019/20")
  ),

  #' Map of the costs in the estimations to the costs in the validation data.
  #' Name of the list is the cost in ifmcap estimation data (cost column) and the value is the cost(s) in the validation data (cost column).
  costs_map = list(
    "ISED_V" = c("var_costs_seeds_and_planting_stock","aggr_cost_seed"),
    "IPROT_V"= c("var_costs_pesticides","var cost plant protection","aggr_cost_plant_protection"),
    "LABOR_VALUE" = c("var cost labor","aggr_cost_personnel"),
    "IFERT_V" = c("var cost fertilizer","var_costs_fertilisers","aggr_cost_fertilizer"),
    "ICRPOTH_V" = c("var_costs_others","var cost other","aggr_cost_other")
  ),

  #' Map of the nuts codes of the estimations to the nuts codes in the validation data.
  #' Name of the list is the nuts code in validation data (year column) and the value is the nuts code(s) in the estimation data (nuts2 column). 
  nuts_map = list(
    
  ),

  #' Map of the activities in the estimations to the activities in the validation data.
  #' Name of the list is the activity in IFMCAP and and the value is the activity in the validation data (activity column).
  activity_map = list(
    "CBRL"=c("Barley","Winter barley","Spring barley"),
    "CWHTD" = c("Durum wheat"),
    "CWHTC" = c("Wheat","Winter wheat","Spring wheat","Common wheat and spelt"),
    "CRYE" = c("Rye"),
    "CPOT" = c("Potatoes"),
    "COAT" = c("Oats"),
    "CSUGBT" = c("Sugarbeets"),
    "CCOTN" = c("Cotton"),
    "CRAPE" = c("Rapeseed"),
    "CSOYA" = c("Soya")
  )


)

#Precedence of configuration:
# 1. Command-line arguments (e.g. database_dir="your_database_dir")
# 2. config.ini (if exists)
# 3. Defaults in CONFIG list (as defined above)

#Parse config.ini and update CONFIG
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

# Parse command-line arguments and update CONFIG
## example: Rscript your_script.R database_dir="your_database_dir" capri_prices="your_capri_prices" save_gdx="your_save_gdx"
args <- commandArgs(trailingOnly = TRUE)

if (length(args) > 0) {
  for (arg in args) {
    key_value <- strsplit(arg, "=")[[1]]
    key <- key_value[1]
    value <- key_value[2]
    CONFIG[[key]]=value;
  }
}


print(CONFIG)




#Load data ----
#'------------------------------------------------------------------------------



## [COST_ESTIMATES] ----
#'------------------------------------------------------------------------------
COST_ESTIMATES = read_from_many_gdxs(
  symbol = "report_cell",
  gdxfile_patt = paste0(CONFIG$database_dir,"/",CONFIG$load_folder,"/results*.gdx")
)$DATA



## [VALIDATION_DATA] ----
#'------------------------------------------------------------------------------
tmp1 = data.table(
  openxlsx::read.xlsx(file.path(CONFIG$validation_path), 
  sheet = "validation_data_v2")
)

tmp2 = merge(
  tmp1,
  ifmcapRtools::list_flat_to_DT(CONFIG$activity_map, c( "activity", "activity_ifmcap")),
  by = "activity"
)

tmp3 = merge(
  tmp2,
  ifmcapRtools::list_flat_to_DT(CONFIG$years_map, c( "year", "year_ifmcap")),
  by = "year"
)

tmp4 = merge(
  tmp3,
  ifmcapRtools::list_flat_to_DT(CONFIG$costs_map, c( "item", "cost_ifmcap")),
  by = "item"
)


# Analysis -----
#'------------------------------------------------------------------------------


# Cost per hectare against benchmark -----
#'------------------------------------------------------------------------------







# Save data ----
#'------------------------------------------------------------------------------

save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,CONFIG$report_file))

