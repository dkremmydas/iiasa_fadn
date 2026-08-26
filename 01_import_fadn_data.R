#.....................................................................................................................
#'
#'
#' The purpose of this file is to import raw fadn files and covert them to an R-friendly format
#'
#' <Write if there are any more details that are of interest>
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 1/April/2026
#.....................................................................................................................




#Setup ----
#'------------------------------------------------------------------------------


#Necessary libraries
library(data.table)
library(ifmcapRtools)




#Add data to save to the debug excel here
#
# Examples:
#
# #it will create a sheet named "Relative supply" and put the data there
# EXCEL.list[["Relative supply"]] = copy(tmp3)
#
# #it will create a sheet named "Absolute supply" and put the tmp1 and tmp2 there
# #In the top of the tmp1 data it will write "data 1" and in the top of "tmp" it will write "data 2"
# EXCEL.list[["Absolute supply"]] = list(
#   "data 1" = copy(tmp1),
#   "data 2" = copy(tmp2)
# )
EXCEL.list=list()



##..[CONFIG] Any other script configuration not in parameters ----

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

CONFIG = list(
  #Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  #what is the directory to save the data from this step
  save_folder =  "01_fadn_rds",

  #Where the external data is
  external_data_dir = "E:/iiasa_fadn/external_data",

  #Where the fadn raw csv files are
  fadn_raw_csv_dir = "U:/SCIENTIFIC/FARM @ U/fadn",

  #The regular expression pattern to determine the files to load
  fadn_import_regex = "^[A-Z]{3}(201[4-9]|2020)\\.csv$",

  #Where to save a report file of this step
  report_file="_report.xlsx"
)

if (file.exists("config.local.R")) {
  source("config.local.R")
}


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






## Create directories ----
#'------------------------------------------------------------------------------

dir.create(paste0(CONFIG$database_dir,"/01_fadn_rds" ), recursive = TRUE)




# Load data ----
#'------------------------------------------------------------------------------



## [FILES_TO_LOAD] ----
#'-------------------------------------------------------------------

# Collect raw input files matching CONFIG$fadn_import_regex in CONFIG$fadn_raw_csv (non-recursive)
tmp1 <- list.files(
  path = CONFIG$fadn_raw_csv,
  pattern = CONFIG$fadn_import_regex,
  full.names = TRUE,
  recursive = FALSE
)

if (length(tmp1) == 0L) {
  stop("No FADN files found in ", CONFIG$fadn_raw_csv,
       " matching pattern: ", CONFIG$fadn_import_regex)
}

FILES_TO_LOAD <- data.table(
  filename = basename(tmp1),
  filepath = tmp1
)

file_info <- file.info(tmp1)[, c("size", "mtime"), drop = FALSE]
FILES_TO_LOAD[, filesize_bytes := file_info$size]
FILES_TO_LOAD[, modified := file_info$mtime]

message("Found ", nrow(FILES_TO_LOAD), " files to load.")


# Convert to RDS ----
#'------------------------------------------------------------------------------

out_dir <- file.path(CONFIG$database_dir, CONFIG$save_folder)

FILES_TO_LOAD[, converted := FALSE]
FILES_TO_LOAD[, convert_error := NA_character_]

n_files <- nrow(FILES_TO_LOAD)
if (n_files == 0L) {
  stop("FILES_TO_LOAD is empty; nothing to convert.")
}

pb <- txtProgressBar(min = 0, max = n_files, style = 3)

message("Converting ", n_files, " files to RDS in ", out_dir)

for (i in seq_len(n_files)) {
  tryCatch({
    tmp1 <- fread(FILES_TO_LOAD$filepath[i], colClasses = list(factor = "ID"))
    out_name <- paste0(tools::file_path_sans_ext(FILES_TO_LOAD$filename[i]), ".rds")
    out_path <- file.path(out_dir, out_name)
    saveRDS(tmp1, out_path)

    FILES_TO_LOAD[i, converted := TRUE]
    FILES_TO_LOAD[i, convert_error := NA_character_]
  }, error = function(e) {
    FILES_TO_LOAD[i, converted := FALSE]
    FILES_TO_LOAD[i, convert_error := conditionMessage(e)]
    warning("Failed to convert ", FILES_TO_LOAD$filename[i], ": ", conditionMessage(e))
  })

  setTxtProgressBar(pb, i)
}
close(pb)

message("Converted ", sum(FILES_TO_LOAD$converted), " / ", n_files, " files to RDS in ", out_dir)



# Save report ----
#'------------------------------------------------------------------------------
EXCEL.list[["FILES LOADED"]] = FILES_TO_LOAD

save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,CONFIG$report_file))



