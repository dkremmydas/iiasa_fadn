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
  save_folder =  "02_convert_to_tables",

  #Where the external data is
  external_data_dir = "E:/iiasa_fadn/external_data",

  #Where the fadn raw csv files are
  fadn_metadata = "%external_data_dir%/raw_data_codes.inc.2020.R",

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

dir.create(file.path(CONFIG$database_dir,CONFIG$save_folder ), recursive = TRUE)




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


EXCEL.list[["RDS_FILES"]] = data.table(
  filename = basename(RDS_FILES),
  filepath = RDS_FILES
)


## [TABLE_AB] ----
#'-------------------------------------------------------------------
#' Table A+B, General information on the holding and land occupation
#'


#A. Define columns to load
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_AB <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

EXCEL.list[["Missing columns"]] = list()

EXCEL.list[["Missing columns"]][["Table A+B"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_AB)))

message("Loaded TABLE_AB with ", nrow(TABLE_AB), " rows and ", ncol(TABLE_AB), " columns.")




## [TABLE_C] ----
#'-------------------------------------------------------------------
#' Table C, Labour
#'


#A. Define columns to load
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_C <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

EXCEL.list[["Missing columns"]][["Table C"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_C)))

message("Loaded TABLE_C with ", nrow(TABLE_C), " rows and ", ncol(TABLE_C), " columns.")




## [TABLE_D] ----
#'-------------------------------------------------------------------
#' Table D, Assets
#' This is kept in long format.


cols.to.load = c("ID",col.codes.assets.dt$common.name)

if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Table D information")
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_D <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

EXCEL.list[["Missing columns"]][["Table D"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_D)))

message("Loaded TABLE_D with ", nrow(TABLE_D), " rows and ", ncol(TABLE_D), " columns.")



## [TABLE_H] ----
#'-------------------------------------------------------------------
#' Table H, Inputs
#' We merge the seed (purchased and produced) into a single one


#A. Define columns to load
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_H <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

TABLE_H[,ISED_V:=ISEDFPR_V + ISEDPUR_V]


EXCEL.list[["Missing columns"]][["Table H"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_H)))

message("Loaded TABLE_H with ", nrow(TABLE_H), " rows and ", ncol(TABLE_H), " columns.")




## Table I----
#'-------------------------------------------------------------------
#' Table I, Crops
#'


### [TABLE_I_1] ----
#'-----------------------------------------------------

#A. Define columns to load
cols.to.load = c("ID",col.codes.crops.dt[column %in% c("TA","A","TO","SQ","SV","PRQ","OV","CV","FCV","FUV","IRA","IRTA") & aggregation=="",common.name])


if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Tables I information")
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp2 = melt(
      tmp2,
      id.vars = c("ID","SOURCE_FILE", "YEAR"),
      variable.name = "variable"
    )[value!=0]

    tmp2[,":="(
      CROP=gsub("^(.+)_(.+)$","\\1",variable),
      VAR=gsub("^(.+)_(.+)$","\\2",variable)
    )]

    tmp3 = data.table::dcast(tmp2,ID+YEAR+CROP~VAR,value.var = "value",fill=0)

    #Irrigated may not be always there
    if (!"IRA" %in% names(tmp3)) {
      tmp3[, IRA := 0]
    }
    if (!"IRTA" %in% names(tmp3)) {
      tmp3[, IRTA := 0]
    }

    tmp3[,IRA:=ifelse(IRTA>0,IRTA,IRA)]

    tmp1[[i]] <- tmp3
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_I_1 <- rbindlist(tmp1,
                         use.names = TRUE,
                         fill = TRUE)[,.(ID,YEAR,CROP,A,CV,FCV,FUV,OV,PRQ,SQ,SV,TA,IRA,TO)]


#If for a file (country-year) a column had everywhere the value of zero, then this column becomes NA here.
# So we correct it
cols <- c("CV","OV","FUV","FCV","IRA","PRQ","SQ","SV","TO")

TABLE_I_1[, (cols) := lapply(.SD, function(x) {
  x[is.na(x)] <- 0
  x
}), .SDcols = cols]



message("Loaded TABLE_I with ", nrow(TABLE_I_1), " rows and ", ncol(TABLE_I_1), " columns.")




### [TABLE_I_2] ----
#'-----------------------------------------------------
#' TABLE I with strange values removed
#' We do the following:
#'   * In case there are negatives values in a column that it should not be (e.g. areas, sales, quantities), we set them to 0


TABLE_I_2 = copy(TABLE_I_1)

print(paste0("All observations: ", nrow(TABLE_I_2)))

print(paste0("Observations with no info at all [A==TA==0 & PRQ==0 & (TO+OV)==0]: ", nrow(TABLE_I_2[A==0 & TA==0 & PRQ==0 & (TO+OV)==0])))

print(paste0("Observations with no area and prod info but with OV [A==TA==0 & PRQ==0 & OV>0]: ", nrow(TABLE_I_2[A==0 & TA==0 & PRQ==0 & OV>0])))

print(paste0("Observations with area but without prod info but with TO [A>0 & PRQ==0 & (TO+OV)>0]: ", nrow(TABLE_I_2[(A>0|TA>0) & PRQ==0 & (TO+OV)>0])))

print(paste0("Observations with area and only prod info [A>0 & PRQ>0 & OV==0]: ", nrow(TABLE_I_2[A>0 & PRQ>0 & OV==0])))


print(paste0("Observations with SV<0, before correction: ", nrow(TABLE_I_2[SV<0])))

TABLE_I_2[SV<0,SV:=0]

print(paste0("Observations with SV<0, after correction: ", nrow(TABLE_I_2[SV<0])))


print(paste0("Observations with FUV<0, before correction: ", nrow(TABLE_I_2[FUV<0])))

TABLE_I_2[FUV<0,FUV:=0]

print(paste0("Observations with FUV<0, after correction: ", nrow(TABLE_I_2[FUV<0])))


print(paste0("Observations with FCV<0, before correction: ", nrow(TABLE_I_2[FCV<0])))

TABLE_I_2[FCV<0,FCV:=0]

print(paste0("Observations with FCV<0, after correction: ", nrow(TABLE_I_2[FCV<0])))


print(paste0("Observations with OV<0, before correction: ", nrow(TABLE_I_2[OV<0])))

TABLE_I_2[OV<0,OV:=0]

print(paste0("Observations with OV<0, after correction: ", nrow(TABLE_I_2[OV<0])))


print(paste0("Observations with CV<0, before correction: ", nrow(TABLE_I_2[CV<0])))

TABLE_I_2[CV<0,CV:=0]

print(paste0("Observations with CV<0, after correction: ", nrow(TABLE_I_2[CV<0])))




### [TABLE_I_3.direct] Crops used directly ----
#'-----------------------------------------------------
#' We load only certain activities. See the sheet "Crop activities ANNEX" in the file "crops and variables of the module.xlsx"

crops.from_excel = data.table(
  openxlsx::read.xlsx(
    file.path(CONFIG$external_data,"dictionary.xlsx"),
    sheet="CROPS"
  )
)


kable_print(
  caption = "AGRI codes loaded directly",
  crops.from_excel[used=="y" & load_directly=="y"]
)

knitr::kable(
  caption = "AGRI codes NOT loaded directly (but used in later stages of loading)",
  crops.from_excel[used=="y" & is.na(load_directly)]
)


crops.incl.directly = crops.from_excel[used=="y" & load_directly=="y",AGRI]



TABLE_I_3.direct = TABLE_I_2[CROP%in%crops.incl.directly,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]




### [TABLE_I_3.grapes] Wine and grapes ----
#'-----------------------------------------------------
#' First we merge all "CWINEPDO","CWINEPGI","CWINEOTH","CGRPWINPDO","CGRPWINPGI","CGRPWINOTH" into an "CWINE" activity
#' First, we allocate the by product values into the individual activities. The allocation key is the relative value of the activity in the farm's wine and grape activities.
#' Then, we merge "CWINEPDO","CWINEPGI","CWINEOTH" into CWINE (grapes for wine, sold as wine) and "CGRPWINPDO","CGRPWINPGI","CGRPWINOTH" into CGRPWIN (grapes for wine, sold as grapes).
#' We also assume that production from 2015 and afterwards is in hectoliters. So we divide by 10 to get to tonnes
#' Finally, we append the data into  table I.
#' Another treatment is that some times


cwine.crops = c("CWINEPDO","CWINEPGI","CWINEOTH")

cgrpapes_for_wine = c("CGRPWINPDO","CGRPWINPGI","CGRPWINOTH")

no_wine.crops = c("CGRPTAB", "CRAISIN")

crops.grapes.byproducts = c("CVINMISC","CVINBY")


#get and merge wines
tmp1 = TABLE_I_2[CROP%in%c(cwine.crops,cgrpapes_for_wine),
  .(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),SV=sum(SV),
    OV=sum(OV),CV=sum(CV),FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),
    by=.(ID,YEAR)][,CROP:="CWINE"]




#get all grape related crops
## PRQ is provided in tonnes, so we keep the original values
tmp.grapes.main = rbindlist(use.names = T,list(
  tmp1,
  TABLE_I_2[CROP%in%no_wine.crops,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]
))




tmp.grapes.main.totals = tmp.grapes.main[,.(SV.tot=sum(SV,na.rm = T),
                                            OV.tot=sum(OV,na.rm = T),
                                            CV.tot=sum(CV,na.rm = T),
                                            FUV.tot=sum(FUV,na.rm = T),
                                            FCV.tot=sum(FCV,na.rm = T),
                                            TO.tot=sum(TO,na.rm = T)),
                                         by=list(ID,YEAR)]

tmp.grapes.main=merge(tmp.grapes.main,
                      tmp.grapes.main.totals)

tmp.grapes.main[,":="(
  SV.perc=ifelse(SV.tot!=0,SV/SV.tot,0),
  OV.perc=ifelse(OV.tot!=0,OV/OV.tot,0),
  CV.perc=ifelse(CV.tot!=0,CV/CV.tot,0),
  FUV.perc=ifelse(FUV.tot!=0,FUV/FUV.tot,0),
  FCV.perc=ifelse(FCV.tot!=0,FCV/FCV.tot,0),
  TO.perc=ifelse(TO.tot!=0,TO/TO.tot,0)
)]

print("Check that SV.perc is not negtive and not >1: ")
print(quantile(tmp.grapes.main$SV.perc))

print("Check that OV.perc is not negative and not >1: ")
print(quantile(tmp.grapes.main$OV.perc))

print("Check that CV.perc is not negative and not >1: ")
print(quantile(tmp.grapes.main$CV.perc))

print("Check that FUV.perc is not negative and not >1: ")
print(quantile(tmp.grapes.main$FUV.perc))

print("Check that FCV.perc is not negative and not >1: ")
print(quantile(tmp.grapes.main$FCV.perc))


tmp.grapes.byproducts = TABLE_I_2[CROP%in%crops.grapes.byproducts,
                                          .(SV.bypr=sum(SV),OV.bypr=sum(OV),CV.bypr=sum(CV),FUV.bypr=sum(FUV),FCV.bypr=sum(FCV),TO.bypr=sum(TO)),
                                          by=.(ID,YEAR)]


tmp.grapes.main=merge(tmp.grapes.main,tmp.grapes.byproducts,all.x=T)
tmp.grapes.main[is.na(SV.bypr),SV.bypr:=0]
tmp.grapes.main[is.na(OV.bypr),OV.bypr:=0]
tmp.grapes.main[is.na(CV.bypr),CV.bypr:=0]
tmp.grapes.main[is.na(FUV.bypr),FUV.bypr:=0]
tmp.grapes.main[is.na(FCV.bypr),FCV.bypr:=0]
tmp.grapes.main[is.na(TO.bypr),TO.bypr:=0]

tmp.grapes.main[,":="(
  SV=SV+SV.perc*SV.bypr,
  OV=OV+OV.perc*OV.bypr,
  CV=CV+CV.perc*CV.bypr,
  FUV=FUV+FUV.perc*FUV.bypr,
  FCV=FCV+FCV.perc*FCV.bypr,
  TO=TO+TO.perc*TO.bypr
)]


TABLE_I_3.grapes =  tmp.grapes.main[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]




### [TABLE_I_3.olives] Olives ----
#'-----------------------------------------------------
#'First, we merge the "COLVOIL" and "COLVFR" into one category, "COLVOIL"
#'First, we allocate the by product values into the individual activities. The allocation key is the relative value of the activity in the farm's olives activities.


#get and merge olive oil related crops
tmp1 = TABLE_I_2[CROP%in%c("COLVFR","COLVOIL"),
  .(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),SV=sum(SV),
    OV=sum(OV),CV=sum(CV),FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),
    by=.(ID,YEAR)][,CROP:="COLVOIL"]


#allocate by products
crops.olives.main = c("COLV","COLVOIL")

crops.olives.bypr = c("COLVBY")

tmp.olives.main = rbindlist(use.names=T,list(
  TABLE_I_2[CROP=="COLV",.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)],
  tmp1
))

tmp.olives.main.totals = tmp.olives.main[,.(SV.tot=sum(SV,na.rm=T),
                                            OV.tot=sum(OV,na.rm=T),
                                            CV.tot=sum(CV,na.rm=T),
                                            FUV.tot=sum(FUV,na.rm=T),
                                            FCV.tot=sum(FCV,na.rm=T),
                                            TO.tot=sum(TO,na.rm=T)),
                                         by=list(ID,YEAR)]

tmp.olives.main=merge(tmp.olives.main,
                      tmp.olives.main.totals)

tmp.olives.main[,":="(
  SV.perc=ifelse(SV.tot!=0,SV/SV.tot,0),
  OV.perc=ifelse(OV.tot!=0,OV/OV.tot,0),
  CV.perc=ifelse(CV.tot!=0,CV/CV.tot,0),
  FUV.perc=ifelse(FUV.tot!=0,FUV/FUV.tot,0),
  FCV.perc=ifelse(FCV.tot!=0,FCV/FCV.tot,0),
   TO.perc=ifelse(TO.tot!=0,TO/TO.tot,0)
)]


print("Check that SV.perc is not negtive and not >1: ")
print(quantile(tmp.olives.main$SV.perc))

print("Check that OV.perc is not negative and not >1: ")
print(quantile(tmp.olives.main$OV.perc))

print("Check that CV.perc is not negative and not >1: ")
print(quantile(tmp.olives.main$CV.perc))

print("Check that FUV.perc is not negtive and not >1: ")
print(quantile(tmp.olives.main$FUV.perc))

print("Check that FCV.perc is not negative and not >1: ")
print(quantile(tmp.olives.main$FCV.perc))



tmp.olives.bypr = TABLE_I_2[CROP%in%crops.olives.bypr,
                                          .(SV.bypr=sum(SV),OV.bypr=sum(OV),CV.bypr=sum(CV),FUV.bypr=sum(FUV),FCV.bypr=sum(FCV),TO.bypr=sum(TO)),
                                          by=.(ID,YEAR)]


tmp.olives.main=merge(tmp.olives.main,tmp.olives.bypr,all.x=T)
tmp.olives.main[is.na(SV.bypr),SV.bypr:=0]
tmp.olives.main[is.na(OV.bypr),OV.bypr:=0]
tmp.olives.main[is.na(CV.bypr),CV.bypr:=0]
tmp.olives.main[is.na(FUV.bypr),FUV.bypr:=0]
tmp.olives.main[is.na(FCV.bypr),FCV.bypr:=0]
tmp.olives.main[is.na(TO.bypr),TO.bypr:=0]

tmp.olives.main[,":="(
  SV=SV+SV.perc*SV.bypr,
  OV=OV+OV.perc*OV.bypr,
  CV=CV+CV.perc*CV.bypr,
  FUV=FUV+FUV.perc*FUV.bypr,
  FCV=FCV+FCV.perc*FCV.bypr,
  TO=TO+TO.perc*TO.bypr
)]



TABLE_I_3.olives = tmp.olives.main[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]



### [TABLE_I_3.grassland] Rough Grassland ----
#'-----------------------------------------------------
#'For grassland we merge the three relevant activities into two:  CRG = CRG+CGRSNOUSESUB and we keep intact the CGRSXRG activity.
#'The CGRSNOUSESUB activity corresponds to  ¨Areas of permanent grassland and meadows no longer used for production purposes which, in line with Regulation (EC) No 73/2009 or, where applicable, the most recent legislation, are maintained in good agricultural and environmental condition and are eligible for financial support. Only area is to be recorded. ¨. In any case, we choose to include it with the main rough grzing activity (CRG).


crops.to.load = c("CGRSXRG", "CRG", "CGRSNOUSESUB")

tmp1 = TABLE_I_2[CROP%in%crops.to.load,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO) ]


tmp1[CROP=="CGRSNOUSESUB",CROP:="CRG"]
tmp2=tmp1[,.(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),SV=sum(SV),
             OV=sum(OV),CV=sum(CV),FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),by=.(ID,YEAR,CROP)]

kable_print(
  rbindlist(list(
    TABLE_I_2[CROP%in%crops.to.load,.(ID,YEAR,CROP,A) ][,.(variable="before",N=.N,A=sum(A)),by=CROP],
    tmp2[,.(variable="after",N=.N,A=sum(A)),by=CROP]
  )),
  caption="Areas of Grassland crops before and after the merge"
)


TABLE_I_3.grassland =copy(tmp2)




### [TABLE_I_3.fallow] Fallow land ----
#'-----------------------------------------------------
#'We will load and merge various fallow land categories to a single fallow land activity with code=CFLND

crops.fallow = c("CFLND")

tmp.fallow = TABLE_I_2[CROP%in%crops.fallow,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO) ]

knitr::kable(
  tmp.fallow[,.(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),SV=sum(SV),
                OV=sum(OV),CV=sum(CV),FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),by=.(YEAR,CROP)],
  caption = "Sums of variables for each of the various fallow land categories"
)

#We set all variables to 0 (except A)
tmp.fallow[,":="(CROP="CFLND",IRA=0,PRQ=0,SQ=0,SV=0,OV=0,CV=0,FUV=0,FCV=0,TO=0)]


tmp.fallow=tmp.fallow[,.(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),SV=sum(SV),
                         OV=sum(OV),CV=sum(CV),FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),by=.(ID,YEAR,CROP)]


#append to table I
TABLE_I_3.fallow = tmp.fallow[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]




### [TABLE_I_3.flowers] Flowers and Ornamental plants ----
#'-----------------------------------------------------
#'For flower crops (CFLWOUT, CFLWUG), nurseries (CNURS), CCRPPERMOTH+CPERMUG (=CCRPPERMOTH), CMEDIC and CMUSH,


crops.flowers = c("CFLWOUT", "CFLWUG","CNURS","CMEDIC","CMUSH")

tmp.flowers = TABLE_I_2[CROP%in%crops.flowers,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO) ]

tmp.flowers[,TA:=A]




#merge CCRPPERMOTH+CPERMUG into CCRPPERMOTH
tmp.permoth=tmp.flowers[CROP%in%c("CCRPPERMOTH","CPERMUG"),
                        .(A=sum(A),TA=sum(TA),IRA=sum(IRA),PRQ=sum(PRQ),SQ=sum(SQ),
                          SV=sum(SV),OV=sum(OV),CV=sum(CV),
                          FUV=sum(FUV),FCV=sum(FCV),TO=sum(TO)),
                        by=.(ID,YEAR)]
tmp.permoth[,CROP:="CCRPPERMOTH"]


TABLE_I_3.flowers = rbindlist(use.names = T,list(
  tmp.flowers[!CROP%in%c("CCRPPERMOTH","CPERMUG"),.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)],
  tmp.permoth[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO)]
))



### [TABLE_I_4] consolidate table 3 ----
#'-----------------------------------------------------

TABLE_I_4 = rbindlist(use.names=T,list(
  TABLE_I_3.direct,
  TABLE_I_3.grapes,
  TABLE_I_3.olives,
  TABLE_I_3.grassland,
  TABLE_I_3.fallow,
  TABLE_I_3.flowers
))


### [TABLE_I_5] Clear "no production" -----
#'-----------------------------------------------------
#'Remove observations that do not have Area or Total output
#'
#'Here we do the followwing actions:
#'  * In case A==0 and TA>0, we set A=TA
#'  * We remove the cases where A=0, whether PRQ>0 ot PRQ=0. We do so becuase we assume that either MD=4 (missing data): "No entry area and production. This code should be entered when area and actual production are missing. It should also be used for stocks from the previous accounting year when the crop is not cultivated during the current accounting year." or the farms buy and resell products and were not engaged in direct production.


TABLE_I_5 = copy(TABLE_I_4)


kable_print(
  dcast(TABLE_I_4[A==0 & PRQ==0,.N,by=.(CROP,YEAR)],CROP~YEAR,value.var = "N"),
  caption="Number of non-grassland observations with A=0 & PRQ=0 per CROP and YEAR"
)

kable_print(
  dcast(TABLE_I_4[A==0 & PRQ>0,.N,by=.(CROP,YEAR)],CROP~YEAR,value.var = "N"),
  caption="Number of non-grassland observations with A=0 & PRQ>0 per CROP and YEAR"
)


print(paste0("Number of all records: ",nrow(TABLE_I_5)))

print(paste0("Number of all records with A=0 and TA>0: ",nrow(TABLE_I_5[A==0 & TA>0])))
TABLE_I_5[A==0 & TA>0,A:=TA]



print(paste0("Number of non-grassland records with A=0: ",nrow(TABLE_I_5[A==0])))
#print(paste0("Number of non-grassland records with (SQ|SV|PRQ|CV|FUV|FCV|OV)<0: ",nrow(REMOVE_A_PRQ_ZERO[SQ<0|SV<0|PRQ<0|CV<0|OV<0|FUV<0|FCV<0])))
#print(paste0("Number of non-grassland records with TO<0: ",nrow(REMOVE_A_PRQ_ZERO[TO<0])))

TABLE_I_5 = TABLE_I_5[!(A==0)]

TABLE_I_5[SQ<0,SQ:=0]
TABLE_I_5[PRQ<0,PRQ:=0]
TABLE_I_5[CV<0,CV:=0]
TABLE_I_5[OV<0,OV:=0]
TABLE_I_5[FUV<0,FUV:=0]
TABLE_I_5[FCV<0,FCV:=0]


print(paste0("Number of records before removing (PRQ=A=0) and (TO<0) observations: ",nrow(TABLE_I_4)))
print(paste0("Number of records after removing (PRQ=A=0) and (TO<0) observations: ",nrow(TABLE_I_5)))



### [TABLE_I_6] Calculating Yields ----
#'-----------------------------------------------------
#'
#'Rule to compute Yields:
#'
#'  + If (PRQ==0 | A==0) => YIELDS=NA
#'  + If PRQ, YIELD=PRQ/A
#'
#'
#'
#'  In this stage, no yield correction are made. This task is pursued in the 03_correct_outliers step.

TABLE_I_6 = copy(TABLE_I_5)

TABLE_I_6[PRQ>0 & A>0,YIELD:=PRQ/A]


kable_print(
  dcast(
    rbind(
      TABLE_I_6[,.(YEAR,CROP,variable="ISNA",value=ifelse(is.na(YIELD),1,0))],
      TABLE_I_6[,.(YEAR,CROP,variable="ALL.obs",value=1)]
    ),
    CROP~variable,fun.aggregate = sum),
  caption="Number of YIELD Missing Values (NA) per CROP and year"
)





### [TABLE_I_7] Calculating Prices ----
#'-----------------------------------------------------
#'
#'
#'Rule to compute Prices:
#'
#'  Step 1:
#'    For all farms where there is SQ>0.01 and SV>0, PRICE1=SV/SQ
#'
#'  Step 2:
#'    For all farms where PRQ>0 & TO>0, PRICE2 = TO/PRQ .
#'
#'  Step 3:
#'    If only PRICE1 or only PRICE2 has been set, set PRICE=PRICE1 or PRICE=PRICE2 respectively
#'
#'  Step 4:
#'    For all farms where PRICE1 and PRICE2 has been set, take the MIN of PRICE1 and PRICE2
#'
#'  Step 5:
#'    If for a farm, there is SV>0 but SQ=0, then calculate SQ=SV/PRICE
#'
#'
#'    Step 2+4 makes sense because of the following balance equation:
#'      [PRODUCTION] + [PREVIOUS STOCKS=OV] = [SALES] + [FARM USE] + [FARM CONSUMPTION] + [STOCKS END OF YEAR=CV]
#'
#'    Thus,
#'    PRV+OV = SV+FCV+FUV+CV
#'    => price*(OQ+PRQ)=SV+FCV+FUV+CV
#'    => price = (SV+FCV+FUV+CV)/(OQ+PRQ)
#'
#'    That means that if PRQ is known but OQ unknown, the (SV+FCV+FUV+CV)/(PRQ) is higher than the actual price. Thus, any price higher than  (SV+FCV+FUV+CV)/(PRQ) will be an overestimation of the actual price, and the best we can do is to bring this closer to the real one by setting it to price=(SV+FCV+FUV+CV)/(PRQ)


TABLE_I_7 = copy(TABLE_I_6)

#Step 1
TABLE_I_7[SQ>0.01 & SV>0,PRICE1:=SV/SQ]

#Step 2
TABLE_I_7[PRQ>0 & (TO>0), PRICE2:=TO/PRQ]

#Step 3
TABLE_I_7[is.na(PRICE1) & !is.na(PRICE2), ":="(
  PRICE=PRICE2,
  SETWITH="TO/PRQ"
)]

TABLE_I_7[!is.na(PRICE1) & is.na(PRICE2), ":="(
  PRICE=PRICE2,
  SETWITH="SV/SQ"
)]

#Step 4
TABLE_I_7[!is.na(PRICE1) & !is.na(PRICE2), ":="(
  PRICE=pmin(PRICE1,PRICE2),
  SETWITH="min(SV/SQ,TO/PRQ)"
)]

#Step 5
TABLE_I_7[!is.na(PRICE) & SV>0 & SQ==0,  SQ:=SV/PRICE]



TABLE_I_7[is.na(PRICE),SETWITH:="NOT SET"]


kable_print(
  dcast(
    rbindlist(use.names=T,list(
      TABLE_I_7[,.(value=.N),by=.(CROP,variable=SETWITH)],
      TABLE_I_7[,.(variable="ALL.obs",value=.N),by=.(CROP)]
    )),
    CROP~variable,fun.aggregate = sum),
  caption="How prices were set, by type of calculation"
)


### [TABLE_I]  ----
#'-----------------------------------------------------

TABLE_I = TABLE_I_7[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]



## [TABLE_M] ----
#'----------------------------------------------------------------
#'Table M, Subsidies
#'The subsidy table will have a long-format due to the complexity of information contained there.

#A. Define columns to load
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp2 = melt(
      tmp2,
      id.vars = c("ID","SOURCE_FILE", "YEAR"),
      variable.name = "common.name"
    )[value!=0]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_M <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

EXCEL.list[["Missing columns"]][["Table M"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_M)))

message("Loaded TABLE_M with ", nrow(TABLE_M), " rows and ", ncol(TABLE_M), " columns.")



## [TABLE_SE] Standard REsults ----
#'----------------------------------------------------------------
#' Although SE is a big table, it is not sparse. So we keep it in wide format and do not convert it in long format

cols.to.load = c("ID",col.codes.se.dt$common.name,"SYS02")

if (length(RDS_FILES) == 0L) {
  stop("No RDS files found in ", file.path(CONFIG$database_dir, "01_fadn_rds"))
}


message("Loading Table SE information")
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
    tmp2[, SOURCE_FILE := factor(basename(RDS_FILES[i]))]
    tmp2[,YEAR:= as.integer(sub(".*([0-9]{4}).*rds$", "\\1", SOURCE_FILE)) ]
    tmp1[[i]] <- tmp2
  }

  setTxtProgressBar(pb, i)
}
close(pb)

#C. Combine
TABLE_SE <- rbindlist(tmp1, use.names = TRUE, fill = TRUE)

EXCEL.list[["Missing columns"]][["Table SE"]] = data.table(MISSING = setdiff(cols.to.load, names(TABLE_SE)))

message("Loaded TABLE_SE with ", nrow(TABLE_SE), " rows and ", ncol(TABLE_SE), " columns.")







# Save tables ----
#'----------------------------------------------------------------

saveRDS(TABLE_AB,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_AB.RDS"))

saveRDS(TABLE_C,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_C.RDS"))

saveRDS(TABLE_D,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_D.RDS"))

saveRDS(TABLE_H,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_H.RDS"))

saveRDS(TABLE_I,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_I.RDS"))

saveRDS(TABLE_M,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_M.RDS"))

saveRDS(TABLE_SE,file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_SE.RDS"))

save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,CONFIG$report_file))
