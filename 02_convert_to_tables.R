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
# EXCEL.list[["Relative supply"]] = copy(tmp1)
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
  fadn_metadata="E:/iiasa_fadn/external_data/raw_data_codes.inc.2020.R",

  #Where to save a report file of this step
  report_file="02_convert_to_tables/_report.xlsx"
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
                          data.table(VARIABLE="SOURCE_SCRIPT",ts="02_convert_to_tables.R")
                     )
                   ))
)






## Create directories ----
#'------------------------------------------------------------------------------

dir.create(paste0(CONFIG$database_dir,"/02_convert_to_tables" ), recursive = TRUE)




## Include the metadata of the variables  ----
#'------------------------------------------------------------------------------

source(CONFIG$fadn_metadata)







# Convert to tables ----
#'------------------------------------------------------------------------------

## [RDS_FILES] ----
#'-------------------------------------------------------------------
#' The available rds files
#'


RDS_FILES <- list.files(
  path = file.path(CONFIG$database_dir, "01_fadn_rds"),
  pattern = "\\.rds$",
  full.names = TRUE,
  recursive = FALSE
)



## [TABLE_AB] ----
#'-------------------------------------------------------------------
#' Table A+B, General information on the holding and land occupation
#'


#A. Locate RDS files
cols.to.load = c("ID", col.codes.info.dt$common.name,
                 "UAAOWNED","UAARENTED","UAASHARED",
                 "SIZ6","TF14","TF8","SYS02")



if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Tables A+B information")
message("Found ", length(RDS_FILES), " RDS files to load.")

#B. Load files with progress bar
tmp1 <- vector("list", length(RDS_FILES))

pb <- txtProgressBar(min = 0, max = length(RDS_FILES), style = 3)

for (i in seq_along(RDS_FILES)) {
  tmp2 <- readRDS(RDS_FILES[i])

  if (!is.data.table(tmp2)) {
    tmp2 <- as.data.table(tmp2)
  }

  # --- Keep only required columns (robust to missing ones)
  tmp5 <- intersect(cols.to.load, names(tmp2))

  if (length(tmp5) == 0L) {
    warning("No matching columns in ", basename(RDS_FILES[i]))
    tmp1[[i]] <- NULL
  } else {
    tmp2 <- tmp2[, ..tmp5]
    tmp2[, SOURCE_FILE := basename(RDS_FILES[i])]
    tmp2[,year:= as.integer(sub(".*([0-9]{4})\\.rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_AB <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)



message("Loaded TABLE_AB with ", nrow(TABLE_AB), " rows and ", ncol(TABLE_AB), " columns.")




## [TABLE_C] ----
#'-------------------------------------------------------------------
#' Table C, Labour
#'


#A. Locate RDS files
cols.to.load = c("ID",col.codes.labour.dt$common.name)

if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Table C information")
message("Found ", length(RDS_FILES), " RDS files to load.")

#B. Load files with progress bar
tmp1 <- vector("list", length(RDS_FILES))

pb <- txtProgressBar(min = 0, max = length(RDS_FILES), style = 3)

for (i in seq_along(RDS_FILES)) {
  tmp2 <- readRDS(RDS_FILES[i])

  if (!is.data.table(tmp2)) {
    tmp2 <- as.data.table(tmp2)
  }

  # --- Keep only required columns (robust to missing ones)
  tmp5 <- intersect(cols.to.load, names(tmp2))

  if (length(tmp5) == 0L) {
    warning("No matching columns in ", basename(RDS_FILES[i]))
    tmp1[[i]] <- NULL
  } else {
    tmp2 <- tmp2[, ..tmp5]
    tmp2[, SOURCE_FILE := basename(RDS_FILES[i])]
    tmp2[,year:= as.integer(sub(".*([0-9]{4})\\.rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_C <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)


message("Loaded TABLE_C with ", nrow(TABLE_AB), " rows and ", ncol(TABLE_AB), " columns.")




## [TABLE_H] ----
#'-------------------------------------------------------------------
#' Table H, Inputs
#'


#A. Locate RDS files
cols.to.load = c("ID",col.codes.input.dt$common.name)

if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Table H information")
message("Found ", length(RDS_FILES), " RDS files to load.")

#B. Load files with progress bar
tmp1 <- vector("list", length(RDS_FILES))

pb <- txtProgressBar(min = 0, max = length(RDS_FILES), style = 3)

for (i in seq_along(RDS_FILES)) {
  tmp2 <- readRDS(RDS_FILES[i])

  if (!is.data.table(tmp2)) {
    tmp2 <- as.data.table(tmp2)
  }

  # --- Keep only required columns (robust to missing ones)
  tmp5 <- intersect(cols.to.load, names(tmp2))

  if (length(tmp5) == 0L) {
    warning("No matching columns in ", basename(RDS_FILES[i]))
    tmp1[[i]] <- NULL
  } else {
    tmp2 <- tmp2[, ..tmp5]
    tmp2[, SOURCE_FILE := basename(RDS_FILES[i])]
    tmp2[,year:= as.integer(sub(".*([0-9]{4})\\.rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_H <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)


message("Loaded TABLE_H with ", nrow(TABLE_AB), " rows and ", ncol(TABLE_AB), " columns.")



## [TABLE_M] ----
#'----------------------------------------------------------------
#'Table M, Subsidies
#'The subsidy table will have a long-format due to the complexity of information contained there.

#A. Locate RDS files
cols.to.load = c("ID",col.codes.subsidies.dt$common.name)

if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Tables M information")
message("Found ", length(RDS_FILES), " RDS files to load.")

#B. Load files with progress bar
tmp1 <- vector("list", length(RDS_FILES))

pb <- txtProgressBar(min = 0, max = length(RDS_FILES), style = 3)

for (i in seq_along(RDS_FILES)) {
  tmp2 <- readRDS(RDS_FILES[i])

  if (!is.data.table(tmp2)) {
    tmp2 <- as.data.table(tmp2)
  }

  # --- Keep only required columns (robust to missing ones)
  tmp5 <- intersect(cols.to.load, names(tmp2))

  if (length(tmp5) == 0L) {
    warning("No matching columns in ", basename(RDS_FILES[i]))
    tmp1[[i]] <- NULL
  } else {
    tmp2 <- tmp2[, ..tmp5]
    tmp2[, SOURCE_FILE := basename(RDS_FILES[i])]
    tmp2[,year:= as.integer(sub(".*([0-9]{4})\\.rds$", "\\1", SOURCE_FILE)) ]
    tmp2 = melt(
      tmp2,
      id.vars = c("ID","SOURCE_FILE", "year"),
      variable.name = "common.name"
    )[value!=0]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_M <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)


message("Loaded TABLE_M with ", nrow(TABLE_AB), " rows and ", ncol(TABLE_AB), " columns.")



# Save files ----
#'------------------------------------------------------------------------------


## Save tables ----
#'----------------------------------------------------------------

saveRDS(TABLE_AB,file.path(CONFIG$database_dir,"02_convert_to_tables","TABLE_AB.RDS"))

saveRDS(TABLE_C,file.path(CONFIG$database_dir,"02_convert_to_tables","TABLE_C.RDS"))

saveRDS(TABLE_H,file.path(CONFIG$database_dir,"02_convert_to_tables","TABLE_H.RDS"))

saveRDS(TABLE_M,file.path(CONFIG$database_dir,"02_convert_to_tables","TABLE_M.RDS"))


## Save report ----
#'----------------------------------------------------------------


EXCEL.list[["FILES LOADED"]] = FILES_TO_LOAD

save_to_excel(EXCEL.list,paste0(CONFIG$database_dir,"/",CONFIG$report_file))



