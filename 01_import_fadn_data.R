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

library(gdxrrw)
igdx(dirname(Sys.which('gams')))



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
CONFIG = list(
  #Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  #Where the external data is
  external_data="E:/iiasa_fadn/external_data",

  #Where the fadn raw csv files are
  fadn_raw_csv="U:/SCIENTIFIC/FARM @ U/fadn",

  #The regular expression pattern to determine the files to load
  fadn_import_regex="^[A-Z]{3}(201[4-9]|2020)\\.csv$",

  #Where to save a report file of this step
  report_file="01_fadn_rds/_report.xlsx"
)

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


print(CONFIG);




GDX.list[["METADATA"]] = list(
  domains = c("*"),
  ts = "Metadata on the file",
  data = rbindlist(use.names = TRUE,
                   c(
                     lapply(names(CONFIG), function(param) {
                       if(length(CONFIG[[param]])==1) {
                         param_value = CONFIG[[param]]
                       } else {
                         param_value = paste0(CONFIG[[param]],collapse = ", ")
                       }
                       data.table(VARIABLE = param, ts = param_value)

                     }),
                     list(data.table(VARIABLE="DATE_CREATED",ts=format(Sys.time(), "%Y/%m/%d")),
                          data.table(VARIABLE="TIME_CREATED",ts=format(Sys.time(), "%H:%M")),
                          data.table(VARIABLE="SOURCE_SCRIPT",ts="01_import_fadn_data.R")
                     )
                   ))
)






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

out_dir <- file.path(CONFIG$database_dir, "01_fadn_rds")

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

save_to_excel(EXCEL.list,paste0(CONFIG$database_dir,"/",CONFIG$report_file))



