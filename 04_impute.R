#'------------------------------------------------------------------------------
#'
#' The purpose of this file is to impute missing and unreliable data in TABLE_I,
#' using both FADN information and external CAPRI data as complementary sources.
#'
#' In particular, the script replaces missing or outlier-flagged yields and prices,
#' reconstructs derived variables such as production quantities and values, and
#' ensures consistency between yields, prices, and reported total output (TO).
#'
#' Grassland crops are treated separately due to the high proportion of missing
#' and unreliable observations in FADN. For these, CAPRI data are used directly
#' (with additional transformations) as the primary source of information.
#'
#' For non-grassland crops, imputations follow a hierarchical approach based on
#' medians computed at different geographical levels (NUTS2, NUTS1, NUTS0),
#' neighbouring countries, and EU aggregates, depending on data availability.
#'
#' For flowers, nurseries, and selected permanent crops, CAPRI prices are used
#' and yields are derived from observed total output values.
#'
#' Additional balancing adjustments are applied to ensure that A * YIELD * PRICE
#' is consistent with reported total output, followed by targeted manual
#' corrections where implausible values remain.
#'
#' The main assumptions are that regional medians provide robust estimates for
#' missing values, CAPRI data are a reliable external benchmark where FADN is
#' weak, and that imputed price–yield combinations should remain compatible
#' with observed production values.
#' 
#' Author: Dimitrios Kremmydas
#' Created: 11/April/2026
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
  
  #what is the directory to load the data
  load_folder =  "03_outliers",
  
  #what is the directory to save the data from this step
  save_folder =  "04_impute",
  
  #Where the external data is
  external_data_dir = "E:/iiasa_fadn/external_data",
  
  #GAMS Executable path
  gams_executable = "E:/gams39",
  
  #Where to save a report file of this step
  report_file="_report.xlsx",
  
  #Groups of crops to deal as one for o
  crop.groups = list(
    cereals = c("CWHTC", "CWHTD", "CRYE", "CBRL", "COAT", "CMZ", "CRICE"),
    `other arable` = c("CPOT", "CSUGBT", "CFODRTBR","CCEROTH"),
    `vegetables, pulses, flowers` = c("CPEA", "CLNTL", "CCRPPROTOTH", "CVEGOF", 
                                      "CVEGMG", "CVEGUG", "CFLWOUT", "CFLWUG"),
    flowers =  c("CFLWUG","CFLWOUT"),
    nurseries = c("CNURS"),
    industrial=c("CTOBAC", "CHOP", "CCOTN", "CRAPE", "CSNFL", "CSOYA", "CLINSED", "CCRPOILOTH", "CFLAX", "CHEMP", "CFIBOTH", "CMEDIC", "CSUGCN", "CCRPINDOTH"),
    permanent=c("CAPL", "CPEAR", "CPEACH", "CFRUTTMP", "CFRUTTRPL", "CBERRY", "CNUT", "CORANG", "CCITRSML", "CLMON", "CCITROTH"),
    `olives and grapes`=c("COLV", "COLVFR", "COLVOIL", "CWINE", "CGRPTAB", "CRAISIN", "CGRPWIN"),
    `other permanent`=c("CNURS", "CCRPPERMOTH", "CPERMUG"),
    grassland=c("CGRSXRG","CRG","CGRSNOUSESUB" ),
    crops_harv_green = c("CGRSTMP","CFODMZ","CLEG", "CFODOTH", "CARALNDSED", "CARAOTH"),
    fallow=c("CFLND")
  )
  
  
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





#Load data ----
#'------------------------------------------------------------------------------



## [TABLE_AB] ----
#'------------------------------------------------------------------------------

TABLE_AB =  readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_AB.RDS"))
TABLE_AB[,w:=SYS02]


## [TABLE_I] ----
#'------------------------------------------------------------------------------

TABLE_I =  merge(
  readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_I.RDS")),
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS1,NUTS2,ORGANIC,ALTITUDE,w=SYS02,TF8,TF14)],
  by=c("ID","YEAR")
)

#statistics of missing values
EXCEL.list[["Statistics of missing values"]] = list()

EXCEL.list[["Statistics of missing values"]][["Number of cases with NA values (per crop)"]] = dcast(
  rbindlist(list(
    TABLE_I[,.(variable="Obs.",.N),by=.(CROP)],
    TABLE_I[is.na(A),.(variable="A.na",.N),by=.(CROP)],
    TABLE_I[is.na(YIELD),.(variable="YIELD.na",.N),by=.(CROP)],
    TABLE_I[is.na(PRICE),.(variable="PRICE.na",.N),by=.(CROP)]
  )),
  CROP~variable,value.var="N")


EXCEL.list[["Statistics of missing values"]][["Number of cases with NA values (per year and crop)"]] = dcast(
  rbindlist(list(
    TABLE_I[,.(variable="Obs.",.N),by=.(YEAR,CROP)],
    TABLE_I[is.na(A),.(variable="A.na",.N),by=.(YEAR,CROP)],
    TABLE_I[is.na(YIELD),.(variable="YIELD.na",.N),by=.(YEAR,CROP)],
    TABLE_I[is.na(PRICE),.(variable="PRICE.na",.N),by=.(YEAR,CROP)]
  )),
  CROP~YEAR+variable,value.var="N")



## [CAPRI_DATA_TSERIES] ----
#'------------------------------------------------------------------------------

message("Reading CAPRI t-series data")

library(gdxrrw)
igdx(CONFIG$gams_executable)

gdx_files <- Sys.glob(file.path(CONFIG$external_data_dir, "capri_data/capreg2016/Capreg_tseries/*.gdx"))
tmp1 = read_from_many_gdxs(
  symbol = "DATA",
  gdxfile_patt = gdx_files,
  custom_colnames = c("NUTS","COLS","ROWS","YEAR")
 )$DATA

tmp2 = merge(
  tmp1,
  data.table(
    openxlsx::read.xlsx(
      file.path(CONFIG$external_data_dir,"IFMCAP_CAPRI_mappings.xlsx"),
      "NUTS0"
    )
  )[,.(NUTS=CAPRI_NUTS0,NUTS0=IFMCAP_NUTS0)],
  by=c("NUTS"),all.x=T, allow.cartesian = T
)


tmp2[,YEAR.original:=copy(YEAR)]

tmp2[,YEAR:=as.integer(as.character(YEAR))]

CAPRI_DATA_TSERIES = copy(tmp2)


# Imputations on Yields and Prices ----
#'------------------------------------------------------------------------------




## Grassland ----
#'------------------------------------------------------------------------------
#'We will treat the grassland crops separately as there is a high proportion of missing values.
#'As it is evident from the following graphs and tables, the few values found in FADN data are not reliable.
#'for this, we are going to discard this information and use directly the CAPRI mean values in the NUTS2 level.
#'
#'Regarding prices, we will directly use CAPRI information while for yields we will apply a correction procedure.

EXCEL.list[["GRASSLAND_IMPUTATION"]] = list()


### [CAPRI_GRAS_DATA] Get the CAPRI data ----
#'------------------------------------------------------------------------------
#'
#'We use the GDX files found inside the 'Capreg_tseries' folder in the <DatabaseDirectory>/_capri_data/capreg_series2016. 
#'We use data for 2016. We have saved the relevant data in the excel file 'crops and variables of the module', sheet 'Grassland from CAPRI'.
#'
#'For the yields:
#'  - For RGRA, we use the dim2=GRASE, dim3=GRAS 
#'  - For PGRA, we use the dim2=GRASI, dim3=GRAS 
#'
#'The yields are in kg/ha, so we multiply them with 0.001.
#'
#'For the prices, we use the dim2=UVAG, dim3=GRAS values

tmp2 = CAPRI_DATA_TSERIES[COLS%in%c("GRAE","GRAI","UVAG") & ROWS=="GRAS" & YEAR==2016,.(
  NUTS0,variable=paste0(COLS,".",ROWS),value
)]


CAPRI_GRAS_DATA = dcast(tmp2[!is.na(NUTS0)],NUTS0~variable,value.var = "value")

CAPRI_GRAS_DATA[,GRAE.GRAS:=GRAE.GRAS*0.001]
CAPRI_GRAS_DATA[,GRAI.GRAS:=GRAI.GRAS*0.001]



### [GRASS_PY_TO_CORRECT] ----
#'------------------------------------------------------------------------------
#'We get only the grassland crops and merge with NUTS information and the CAPRI information.
#'In the case where for a NUTS2 areα there is no information available, we use the NUTS0 information.

tmp2 =  TABLE_I[CROP%in%CONFIG$crop.groups$grassland]

tmp3 = merge(
  tmp2,CAPRI_GRAS_DATA[,.(NUTS0,GRAE.GRAS,GRAI.GRAS,UVAG.GRAS)],
  all.x=T,by="NUTS0"
)


GRASS_PY_TO_CORRECT = rbindlist(use.names=T,list(
  tmp3[!is.na(GRAE.GRAS)],
  merge(
    tmp3[is.na(GRAE.GRAS)][,.(NUTS0,w,ID,YEAR,NUTS1,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE,NUTS2)],
    CAPRI_GRAS_DATA[,.(NUTS0,GRAE.GRAS,GRAI.GRAS,UVAG.GRAS)],
    all.x=T,by="NUTS0"
  )
))


EXCEL.list$GRASSLAND_IMPUTATION[["Quantile of yield difference between CAPRI GRAI.GRAS and FADN CCGSXGR (CAPRI-FADN/FADN)"]] = 
  GRASS_PY_TO_CORRECT[!is.na(YIELD) &!is.na(GRAI.GRAS) & CROP=="CGRSXRG",
                      as.list(quantile((GRAI.GRAS-YIELD)/YIELD)),
                      by=NUTS0]

EXCEL.list$GRASSLAND_IMPUTATION[["Quantile of yield difference between CAPRI GRAE.GRAS and FADN CCGSXGR (CAPRI-FADN/FADN)"]] =
  GRASS_PY_TO_CORRECT[!is.na(YIELD) &!is.na(GRAE.GRAS) & CROP=="CGRSXRG",
                      as.list(quantile((GRAE.GRAS-YIELD)/YIELD)),
                      by=NUTS0]




### [GRASS_PY_CORRECTED] Replace values of FADN from CAPRI ----
#'------------------------------------------------------------------------------
#'Regarding prices, we use the value provided from CAPRI. We also set FUV=YIELD\*AREA\*PRICE and delete OV, CV and FCV.
#'
#'Regarding yields, we will use the GRAE.GRAS and the GRAI.GRAS values to impute the yield for pasture (CGRSXRG) and rough grazing (CGR). These values are calculated in CAPRI as 1.4\*EUROSTAT_VALUE and 0.6\*EUROSTAT value of the grassland yield in NUTS2 level. Thus, in order to retrieve this initial EUROSTAT_VALUE we get the mean of GRAI.GRAS and GRAE.GRAS.
#'
#'We keep the assumption that the difference of the yields between GRAE.GRAS and GRAI.GRAS is that of 1.4 and 0.6 of the EUROSTAT.VALUE. Thus, GRAE.GRAS=1.4\*EUROSTAT.VALUE and GRAI.GRAS=0.6\*EUROSTAT.VALUE. If we divide those two, we get that GRAE.GRAS=(0.6\*GRAE.GRAI)/1.4=0.428\*GRAI.GRAS.
#'
#'Starting from EUROSTAT.VALUE and calculating the share of areas of CGRSXRG and CGR as SHARE.CGRSXRG and SHARE.CRG, we can compute the yields of those activities through the following formula. 
#'
#'EUROSTAT.VALUE=SHARE.CGRSXRG\*YIELD.CGRSXRG+SHARE.CGR\*YIELD.CGR
#'=> EUROSTAT.VALUE=SHARE.CGRSXRG\*YIELD.CGRSXRG+SHARE.CGR\*0.428\*YIELD.CGRSXRG
#'=>YIELD.CGRSXRG=EUROSTAT.VALUE/(SHARE.CGRSXRG+SHARE.CGR\*0.428)
#'
#'Apart from setting the We set the PRQ=YIELD\*AREA and FUV and TO

tmp1 = copy(GRASS_PY_TO_CORRECT)

#get weights
tmp.weights = TABLE_AB[,.(ID,YEAR,WEIGHT=SYS02)]

#Get areas of grass types
tmp.share.CGR = dcast(
  rbindlist(use.names=T,list(
    tmp1[CROP=="CGRSXRG",.(NUTS2,ID,YEAR,variable="CGRSXRG.area",value=A)],
    tmp1[CROP=="CRG",.(NUTS2,ID,YEAR,variable="CRG.area",value=A)]
  )),NUTS2+ID+YEAR~variable,value.var = "value",fill = 0)

#merge with weights
tmp.share.CGR = merge(
  tmp.share.CGR,tmp.weights,all.x=T,by=c("YEAR","ID")
)

#compute share in nuts2
share.CGR = tmp.share.CGR[,.(CGRSXRG.area=sum(CGRSXRG.area*WEIGHT),CRG.area=sum(CRG.area*WEIGHT)),by=.(YEAR,NUTS2)]
share.CGR[,":="(CGRSXRG.area.perc=CGRSXRG.area/(CGRSXRG.area+CRG.area),CRG.area.perc=CRG.area/(CGRSXRG.area+CRG.area))]


#merge with original data
tmp1 = merge(
  tmp1,
  share.CGR[,.(YEAR,NUTS2,CGRSXRG.area.perc,CRG.area.perc)],
  all.x = T,by=c("YEAR","NUTS2")
)


#compute YIELD.CGRSXRG
tmp1[,CAPRI.EUROSTAT.YIELD:=(GRAE.GRAS+GRAI.GRAS)/2]
tmp1[,YIELD.CGRSXRG:=CAPRI.EUROSTAT.YIELD/(CGRSXRG.area.perc+CRG.area.perc*0.428)]
tmp1[,YIELD.CRG:=YIELD.CGRSXRG*0.428]


#Replace yields and prices
tmp1[CROP=="CGRSXRG",":="(
  YIELD=YIELD.CGRSXRG,
  PRQ=YIELD.CGRSXRG*A,
  PRICE=UVAG.GRAS,
  FUV=UVAG.GRAS*YIELD.CGRSXRG*A,
  OV=0,CV=0,FCV=0,
  TO=UVAG.GRAS*YIELD.CGRSXRG*A
)]

tmp1[CROP=="CRG",":="(
  YIELD=YIELD.CRG,
  PRQ=YIELD.CRG*A,
  PRICE=UVAG.GRAS,
  FUV=UVAG.GRAS*YIELD.CRG*A,
  OV=0,CV=0,FCV=0,
  TO=UVAG.GRAS*YIELD.CRG*A
)]


GRASS_PY_CORRECTED=tmp1[,.(NUTS0,ID,YEAR,NUTS1,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]


EXCEL.list[["Statistics of missing values"]][["Areas of grassland types per NUTS0 (year=2020)"]] = 
  share.CGR[YEAR==2020,.(CGRSXRG.area=sum(CGRSXRG.area),CRG.area=sum(CRG.area)),by=.(NUTS0=substr(NUTS2,1,2))]

EXCEL.list[["Statistics of missing values"]][["Quantiles of shares of CGRSXRG"]] = 
  share.CGR[,as.list(quantile(CGRSXRG.area.perc, na.rm=TRUE))]


EXCEL.list[["Statistics of missing values"]][["Quantile of yield difference between CAPRI-corrected computation and FADN CCGSXGR (CAPRI-FADN/FADN)"]] = 
  tmp1[!is.na(YIELD) & CROP=="CGRSXRG",
       as.list(quantile((YIELD.CGRSXRG-YIELD)/YIELD)),
       by=NUTS0]


EXCEL.list[["Statistics of missing values"]][["Quantile of yield difference between CAPRI-corrected computation and FADN CRG (CAPRI-FADN/FADN)"]] = 
  tmp1[!is.na(YIELD) & CROP=="CRG",
       as.list(quantile((YIELD.CRG-YIELD)/YIELD)),
       by=NUTS0]








## Non-grassland ----
#'------------------------------------------------------------------------------
#' This doesn't include flowers

EXCEL.list[["Non-grassland IMPUTATION"]] = list()


### [I_CLEAN] ----
#'------------------------------------------------------------------------------
#'We do not impute anything for fallow land here.
#'We also remove grassland crops.
#'We also merge with NUTS-x information

I_CLEAN = TABLE_I[!CROP%in%c(CONFIG$crop.groups$fallow,CONFIG$crop.groups$grassland)]



#### [FALLOW] Keep fallow somewhere
#'------------------------------------------------------------------------------
#'We set yield and price of fallow land = 0.

FALLOW = TABLE_I[CROP%in%c(CONFIG$crop.groups$fallow)]

FALLOW[,":="(
  PRICE=0,YIELD=0
)]



### [PY_TO_CORRECT] The data to be corrected for Prices, Yields -----
#'------------------------------------------------------------------------------
#'We will impute values for yields and prices of all observations that have NA for yields and prices.

PY_TO_CORRECT = I_CLEAN[is.na(PRICE) | is.na(YIELD)]

message(paste0("Observations to correct: ", nrow(PY_TO_CORRECT)," . Total observations: ", nrow(I_CLEAN)))

EXCEL.list[["Non-grassland IMPUTATION"]][["Observations with Yield-NA and Price-NA per crop"]] =
  dcast(
    rbindlist(list(
      PY_TO_CORRECT[is.na(PRICE),.(variable="PRICE.NA",value=.N),by=CROP],
      PY_TO_CORRECT[is.na(YIELD),.(variable="YIELD.NA",value=.N),by=CROP],
      I_CLEAN[,.(variable="All Obs",value=.N),by=CROP]
    )),
    CROP~variable,value.var = "value"
  )


### [NEIGHBORS] Median of neighbouring countries ----
#'------------------------------------------------------------------------------
#'If for some countries we cannot find a yield or a price estimation in the NUTS0 level, we will use countries that have borders with them.

NEIGHBORS.list = list(
  'BE' = c("NL","BE","LU"),
  'BG' = c("RO","BG"),
  'CY' = c("CY","MT"),
  'CZ' = c("AT","HU","SI","CZ","SK"),
  'DK' = c("DK","DE","SE"),
  'DE' = c("DE","DK","PL"),
  'EL' = c("EL","CY"),
  'ES' = c("ES","PT"),
  'EE' = c("EE","LV","LT"),
  'FR' = c("FR"),
  'HR' = c("HR","SI"),
  'HU' = c("AT","HU","SI","CZ","SK"),
  'IE' = c("IE"),
  'IT' = c("IT"),
  'LT' = c("EE","LV","LT"),
  'LU' = c("LU","NL","BE"),
  'LV' = c("EE","LV","LT"),
  'MT' = c("CY"),
  'NL' = c("NL","BE","LU"),
  'AT' = c("AT","HU","SI","CZ","SK"),
  'PL' = c("PL","DE"),
  'PT' = c("PT","ES"),
  'RO' = c("RO","BG","HU"),
  'FI' = c("SE","FI"),
  'SE' = c("SE","FI"),
  'SK' = c("AT","HU","SI","CZ","SK"),
  'SI' = c("AT","HU","SI","CZ","SK","HR")
)


NEIGHBORS = data.table(NUTS0=character(),
                       GEO=character(),
                       CROP=character(),
                       measure=character(),
                       YEAR=numeric(),
                       variable=character(),
                       value=numeric())



#Neighboring countries level
for(c in names(NEIGHBORS.list)) {
  
  NEIGHBORS = rbindlist(list(
    NEIGHBORS,
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(YIELD),
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="YIELD.neigb",
              measure="MEDIAN",
              value=median(YIELD)), 
            by=.(CROP,YEAR)],
    
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(YIELD),
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="YIELD.neigb",
              measure="MEAN",
              value=mean(YIELD)), 
            by=.(CROP,YEAR)],
    
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(YIELD),
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="YIELD.neigb",
              measure="N",
              value=.N), 
            by=.(CROP,YEAR)],
    
    
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(PRICE) & SQ>=.1,
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="PRICE.neigb",
              measure="MEDIAN",
              value=median(PRICE)), 
            by=.(CROP,YEAR)],
    
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(PRICE) & SQ>=.1,
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="PRICE.neigb",
              measure="MEAN",
              value=mean(PRICE)), 
            by=.(CROP,YEAR)],
    
    I_CLEAN[NUTS0%in%NEIGHBORS.list[[c]] & !is.na(PRICE) & SQ>=.1,
            .(NUTS0=c,
              GEO=paste0("NEIGB.",c),
              variable="PRICE.neigb",
              measure="N",
              value=.N), 
            by=.(CROP,YEAR)]
    
  ),
  use.names = T)
  
}




### Yields ----
#'------------------------------------------------------------------------------




#### [YIELDS_PER_NUTS] Mean and median pre NUTS0,1,2 for each crop ----
#'------------------------------------------------------------------------------



#find nuts0,nuts1,nuts2 PRICE medians of non-NA values
tmp1 = rbindlist(
  use.names=T,
  list(
    
    NEIGHBORS[variable=="YIELD.neigb"],
    
    #EU-YEAR level
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu",measure="MEDIAN",value=median(YIELD)), by=.(CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu",measure="MEAN",value=mean(YIELD)), by=.(CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu",measure="N",value=.N), by=.(CROP,YEAR)],
    
    #EU level
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu.ALL",measure="MEDIAN",value=median(YIELD),YEAR=NA), by=.(CROP)],
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu.ALL",measure="MEAN",value=mean(YIELD),YEAR=NA), by=.(CROP)],
    I_CLEAN[!is.na(YIELD),.(NUTS0="EU",GEO="EU",variable="YIELD.eu.ALL",measure="N",value=.N,YEAR=NA), by=.(CROP)],
    
    #NUTS0-YEAR level
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0",measure="MEDIAN",value=median(YIELD)), by=.(NUTS0,GEO=NUTS0,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0",measure="MEAN",value=mean(YIELD)), by=.(NUTS0,GEO=NUTS0,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0",measure="N",value=.N), by=.(NUTS0,GEO=NUTS0,CROP,YEAR)],
    
    #NUTS0 level
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0.ALL",measure="MEDIAN",value=median(YIELD),YEAR=NA), by=.(NUTS0,GEO=NUTS0,CROP)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0.ALL",measure="MEAN",value=mean(YIELD),YEAR=NA), by=.(NUTS0,GEO=NUTS0,CROP)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts0.ALL",measure="N",value=.N,YEAR=NA), by=.(NUTS0,GEO=NUTS0,CROP)],
    
    #NUTS1-YEAR level
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts1",measure="MEDIAN",value=median(YIELD)), by=.(NUTS0,GEO=NUTS1,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts1",measure="MEAN",value=mean(YIELD)), by=.(NUTS0,GEO=NUTS1,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts1",measure="N",value=.N), by=.(NUTS0,GEO=NUTS1,CROP,YEAR)],
    
    #NUTS2-YEAR level
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts2",measure="MEDIAN",value=median(YIELD)), by=.(NUTS0,GEO=NUTS2,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts2",measure="MEAN",value=mean(YIELD)), by=.(NUTS0,GEO=NUTS2,CROP,YEAR)],
    I_CLEAN[!is.na(YIELD),.(variable="YIELD.nuts2",measure="N",value=.N), by=.(NUTS0,GEO=NUTS2,CROP,YEAR)]
    
    
    
  )) 

YIELDS_PER_NUTS=dcast(
  tmp1,
  NUTS0+GEO+CROP+YEAR+variable~measure,
  value.var = "value"
)


EXCEL.list[["Yields per NUTS"]] = YIELDS_PER_NUTS




#### [PY_WITH_Y_MEDIANS] Merge Medians with Original data ----
#'------------------------------------------------------------------------------

PY_WITH_Y_MEDIANS = merge(
  PY_TO_CORRECT[,list(NUTS0,ID,w,YEAR,NUTS1,NUTS2,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)],
  YIELDS_PER_NUTS[variable=="YIELD.eu.ALL",.(CROP,EU.ALL.median=MEDIAN,EU.ALL.N=N)],
  all.x=T,
  by=c("CROP")
)


PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.eu",.(CROP,YEAR,EU.median=MEDIAN,EU.N=N)],
  all.x=T,
  by=c("CROP","YEAR")
)


PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.neigb",.(NUTS0,CROP,YEAR,NEIGB.median=MEDIAN,NEIGB.N=N)],
  all.x=T,
  by=c("NUTS0","CROP","YEAR")
)


PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.nuts0",.(NUTS0,CROP,YEAR,NUTS0.median=MEDIAN,NUTS0.N=N)],
  all.x=T,
  by=c("NUTS0","CROP","YEAR")
)

PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.nuts0.ALL",.(NUTS0,CROP,NUTS0.ALL.median=MEDIAN,NUTS0.ALL.N=N)],
  all.x=T,
  by=c("NUTS0","CROP")
)

PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.nuts1",.(NUTS1=GEO,CROP,YEAR,NUTS1.median=MEDIAN,NUTS1.N=N)],
  all.x=T,
  by=c("NUTS1","CROP","YEAR")
)

PY_WITH_Y_MEDIANS = merge(
  PY_WITH_Y_MEDIANS,
  YIELDS_PER_NUTS[variable=="YIELD.nuts2",.(NUTS2=GEO,CROP,YEAR,NUTS2.median=MEDIAN,NUTS2.N=N)],
  all.x=T,
  by=c("NUTS2","CROP","YEAR")
)




#### [PY_Y_CORRECTED] Replace Yields ----
#'------------------------------------------------------------------------------
#'We start from NUTS3 medians. If N>9, we set this value in place of the Price NA. If not, we test if N>9 for NUTS2. If it is, we use this value. Finally, if the value has not been set in the previous steps, we use the NUTS0 average. If there are less than 9 observations in the NUTS0 level, we use the NEIGHBORing countries level. NUTS0 The last resort is the EU median.
#'
#'the above process is YEAR-specific. If however aththe end of the process there are still NA yields, we replace them with the yild of the crop for all years of the data.
#'
#'Threshold of observations:
#'  - NUTS3 level: 3
#'  - NUTS2 level: 4
#'  - NUTS1 level: 7
#'  - NUTS0 level: 7
#'  - NEIGB level: 9
#'  
#'  We will correct PRQ in a later stage.


PY_Y_CORRECTED = copy(PY_WITH_Y_MEDIANS)
PY_Y_CORRECTED[,corr.stage.YIELD:="YIELD_EXIST"]

print(paste0("Initial number of NA yields: ", PY_Y_CORRECTED[is.na(YIELD),.N]))


PY_Y_CORRECTED[ is.na(YIELD) & NUTS2.N>3, 
                ":="(YIELD=NUTS2.median,
                     corr.stage.YIELD="NUTS2")]  

print(paste0("Number of NA yields, after NUTS2 replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))


PY_Y_CORRECTED[ is.na(YIELD) & NUTS1.N>6, 
                ":="(YIELD=NUTS1.median,
                     corr.stage.YIELD="NUTS1")]

print(paste0("Number of NA yields, after NUTS1 replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))


PY_Y_CORRECTED[ is.na(YIELD) & NUTS0.N>6, 
                ":="(YIELD=NUTS0.median,
                     corr.stage.YIELD="NUTS0")] 

print(paste0("Number of NA yields, after NUTS0 replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))


PY_Y_CORRECTED[ is.na(YIELD) & NEIGB.N>8, 
                ":="(YIELD=NEIGB.median,
                     corr.stage.YIELD="NEIGB")] 

print(paste0("Number of NA yields, after NEIGB replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))



PY_Y_CORRECTED[ is.na(YIELD) , 
                ":="(YIELD=NUTS0.ALL.median,
                     corr.stage.YIELD="NUTS0.ALL")]  

print(paste0("Number of NA yields, after NUTS0.ALL replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))



PY_Y_CORRECTED[ is.na(YIELD) , 
                ":="(YIELD=EU.median,
                     corr.stage.YIELD="EU")]  

print(paste0("Number of NA yields, after EU replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))



PY_Y_CORRECTED[ is.na(YIELD) , 
                ":="(YIELD=EU.ALL.median,
                     corr.stage.YIELD="EU.ALL")]  

print(paste0("Number of NA yields, after EU.ALL replacement: ", PY_Y_CORRECTED[is.na(YIELD),.N]))



EXCEL.list[["Non-grassland IMPUTATION"]][["Number of Yield-NA replacements per NUTS0"]] = 
  dcast(PY_Y_CORRECTED,NUTS0~corr.stage.YIELD,fun.aggregate = length)

EXCEL.list[["Non-grassland IMPUTATION"]][["Number of Yield-NA replacements per NUTS-Level and YEAR"]] = 
  dcast(PY_Y_CORRECTED,NUTS0~corr.stage.YIELD+YEAR,fun.aggregate = length)

EXCEL.list[["Non-grassland IMPUTATION"]][["Number of Yield-NA replacements per CROP-Level and YEAR"]] = 
  dcast(PY_Y_CORRECTED,CROP~corr.stage.YIELD+YEAR,fun.aggregate = length)




### Prices ----
#'------------------------------------------------------------------------------



#### [PRICES_PER_NUTS] Mean and median pre NUTS0,1,2 for each crop ----
#'------------------------------------------------------------------------------

#find nuts0,nuts1,nuts2 PRICE medians of non-NA values
tmp1 = rbindlist(
  use.names=T,
  list(
    
    NEIGHBORS[variable=="PRICE.neigb"],
    
    I_CLEAN[!is.na(PRICE),.(NUTS0="ALL_DATA",GEO="ALL_DATA",YEAR=NA,variable="PRICE.all_data",measure="MEDIAN",value=median(PRICE)), by=CROP],
    I_CLEAN[!is.na(PRICE),.(NUTS0="ALL_DATA",GEO="ALL_DATA",YEAR=NA,variable="PRICE.all_data",measure="MEAN",value=mean(PRICE)), by=CROP],
    I_CLEAN[!is.na(PRICE),.(NUTS0="ALL_DATA",GEO="ALL_DATA",YEAR=NA,variable="PRICE.all_data",measure="N",value=.N), by=CROP],
    
    
    I_CLEAN[!is.na(PRICE),.(NUTS0="EU",GEO="EU",variable="PRICE.eu",measure="MEDIAN",value=median(PRICE)), by=.(YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(NUTS0="EU",GEO="EU",variable="PRICE.eu",measure="MEAN",value=mean(PRICE)), by=.(YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(NUTS0="EU",GEO="EU",variable="PRICE.eu",measure="N",value=.N), by=.(YEAR,CROP)],
    
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts0",measure="MEDIAN",value=median(PRICE)), by=.(NUTS0,GEO=NUTS0,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts0",measure="MEAN",value=mean(PRICE)), by=.(NUTS0,GEO=NUTS0,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts0",measure="N",value=.N), by=.(NUTS0,GEO=NUTS0,YEAR,CROP)],
    
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts1",measure="MEDIAN",value=median(PRICE)), by=.(NUTS0,GEO=NUTS1,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts1",measure="MEAN",value=mean(PRICE)), by=.(NUTS0,GEO=NUTS1,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts1",measure="N",value=.N), by=.(NUTS0,GEO=NUTS1,YEAR,CROP)],
    
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts2",measure="MEDIAN",value=median(PRICE)), by=.(NUTS0,GEO=NUTS2,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts2",measure="MEAN",value=mean(PRICE)), by=.(NUTS0,GEO=NUTS2,YEAR,CROP)],
    I_CLEAN[!is.na(PRICE),.(variable="PRICE.nuts2",measure="N",value=.N), by=.(NUTS0,GEO=NUTS2,YEAR,CROP)]
    
  )) 

PRICES_PER_NUTS=dcast(
  tmp1,
  NUTS0+YEAR+GEO+CROP+variable~measure,
  value.var = "value"
)


EXCEL.list[["Prices per NUTS"]] = PRICES_PER_NUTS




#### [PY_WITH_P_MEDIANS] Merge Medians with Original data ----
#'------------------------------------------------------------------------------

PY_WITH_P_MEDIANS = merge(
  PY_Y_CORRECTED[,.(NUTS0,ID,w,YEAR,NUTS1,NUTS2,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE,corr.stage.YIELD)],
  PRICES_PER_NUTS[variable=="PRICE.all_data",.(CROP,ALL_DATA.median=MEDIAN,ALL_DATA.N=N)],
  all.x=T,
  by=c("CROP")
)


PY_WITH_P_MEDIANS = merge(
  PY_WITH_P_MEDIANS,
  PRICES_PER_NUTS[variable=="PRICE.eu",.(CROP,YEAR,EU.median=MEDIAN,EU.N=N)],
  all.x=T,
  by=c("CROP","YEAR")
)


PY_WITH_P_MEDIANS = merge(
  PY_WITH_P_MEDIANS,
  PRICES_PER_NUTS[variable=="PRICE.neigb",.(NUTS0,CROP,YEAR,NEIGB.median=MEDIAN,NEIGB.N=N)],
  all.x=T,
  by=c("NUTS0","CROP","YEAR")
)


PY_WITH_P_MEDIANS = merge(
  PY_WITH_P_MEDIANS,
  PRICES_PER_NUTS[variable=="PRICE.nuts0",.(NUTS0,CROP,YEAR,NUTS0.median=MEDIAN,NUTS0.N=N)],
  all.x=T,
  by=c("NUTS0","CROP","YEAR")
)

PY_WITH_P_MEDIANS = merge(
  PY_WITH_P_MEDIANS,
  PRICES_PER_NUTS[variable=="PRICE.nuts1",.(NUTS1=GEO,CROP,YEAR,NUTS1.median=MEDIAN,NUTS1.N=N)],
  all.x=T,
  by=c("NUTS1","CROP","YEAR")
)

PY_WITH_P_MEDIANS = merge(
  PY_WITH_P_MEDIANS,
  PRICES_PER_NUTS[variable=="PRICE.nuts2",.(NUTS2=GEO,CROP,YEAR,NUTS2.median=MEDIAN,NUTS2.N=N)],
  all.x=T,
  by=c("NUTS2","CROP","YEAR")
)



#### [PY_P_CORRECTED] Replace Prices -----
#'------------------------------------------------------------------------------
#'We start from NUTS3 medians. If N>9, we set this value in place of the Price NA. If not, we test if N>9 for NUTS2. If it is, we use this value. Finally, if the value has not been set in the previous steps, we use the NUTS0 average. If there are less than 9 observations in the EU level, we use the median of all years' observations.
#'
#'We will adjust the SQ and SV in a later stage
#'
#'
#'Threshold of observations:
#'- NUTS3 level: 4
#'- NUTS2 level: 4
#'- NUTS1 level: 7
#'- NUTS0 level: 7
#'- NEIGB level: 9
#'- EU level: 9

PY_P_CORRECTED = copy(PY_WITH_P_MEDIANS)
PY_P_CORRECTED[,corr.stage.PRICE:="PRICE_EXIST"]


print(paste0("Initial number of NA prices: ", PY_P_CORRECTED[is.na(PRICE),.N]))



PY_P_CORRECTED[ is.na(PRICE) & NUTS2.N>3, 
                ":="(PRICE=NUTS2.median,
                     corr.stage.PRICE="NUTS2")] 

print(paste0("Number of NA prices, after NUTS2 replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))


PY_P_CORRECTED[ is.na(PRICE) & NUTS1.N>6, 
                ":="(PRICE=NUTS1.median,
                     corr.stage.PRICE="NUTS1")] 

print(paste0("Number of NA prices, after NUTS1 replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))


PY_P_CORRECTED[ is.na(PRICE) & NUTS0.N>6, 
                ":="(PRICE=NUTS0.median,
                     corr.stage.PRICE="NUTS0")]


print(paste0("Number of NA prices, after NUTS0 replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))


PY_P_CORRECTED[ is.na(PRICE) & NEIGB.N>8, 
                ":="(PRICE=NEIGB.median,
                     corr.stage.PRICE="NEIGB")]


print(paste0("Number of NA prices, after NEIGB replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))



PY_P_CORRECTED[ is.na(PRICE) & EU.N>8 , 
                ":="(PRICE=EU.median,
                     corr.stage.PRICE="EU")]

print(paste0("Number of NA prices, after EU replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))


PY_P_CORRECTED[ is.na(PRICE) , 
                ":="(PRICE=ALL_DATA.median,
                     corr.stage.PRICE="ALL_DATA")]

print(paste0("Number of NA prices, after DATA_ALL replacement: ", PY_P_CORRECTED[is.na(PRICE),.N]))


if(nrow(PY_P_CORRECTED[is.na(PRICE),])>0) {
  kable_print(
    dcast( PY_P_CORRECTED[is.na(PRICE)],CROP~NUTS0,length),
    caption="Number of NA prices after the end of imputing prices"
  )
}


EXCEL.list$`Non-grassland IMPUTATION`[["Number of Price-NA replacements per NUTS-Level and YEAR"]] =
  dcast(PY_P_CORRECTED,NUTS0~corr.stage.PRICE+YEAR,fun.aggregate = length)


EXCEL.list$`Non-grassland IMPUTATION`[["Number of Price-NA replacements per CROP-Level and YEAR"]] =  
  dcast(PY_P_CORRECTED,CROP~corr.stage.PRICE+YEAR,fun.aggregate = length)


EXCEL.list$`Non-grassland IMPUTATION`[["Type of YIELD and PRICE imputations per crop"]] = 
  table(PY_P_CORRECTED[,.(corr.stage.YIELD,corr.stage.PRICE,CROP)])




### Consolidate corrections ----
#'------------------------------------------------------------------------------



#### [I_CLEAN_CORRECTED] ----
#'------------------------------------------------------------------------------
#'We collect all corrections and replace them in the I_CLEAN data


message(
  paste0("Number of Yield-NA in PY_PY_CORRECTED: ", PY_P_CORRECTED[is.na(YIELD),.N],", ",
         "Number of Price-NA in PY_PY_CORRECTED: ", PY_P_CORRECTED[is.na(PRICE),.N])
)

I_CLEAN_CORRECTED = rbindlist(list(
  I_CLEAN[!paste(ID,YEAR,CROP,sep="_")%in%c(PY_P_CORRECTED[,paste(ID,YEAR,CROP,sep="_")])],
  PY_P_CORRECTED[,list(NUTS0,ID,w,YEAR,NUTS1,NUTS2,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]
),use.names = T)


message(
  paste0("Number of Yield-NA in I_CLEAN_CORRECTED: ", I_CLEAN_CORRECTED[is.na(YIELD),.N],", ",
         "Number of Price-NA in I_CLEAN_CORRECTED: ", I_CLEAN_CORRECTED[is.na(PRICE),.N])
)

message(
  paste0("Number of records in I_CLEAN: ", nrow(I_CLEAN),
         ", Number of records in I_CLEAN_CORRECTED: ", nrow(I_CLEAN_CORRECTED))
)



#### [I_RAW_CORRECTED] Raw data with changes up to now incorporated ----
#'------------------------------------------------------------------------------
#'the number of the records here should be equal to #I_RAW + #CGRSNOUSESUB


I_RAW_CORRECTED = rbindlist(list(
  FALLOW[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)],
  GRASS_PY_CORRECTED[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)],
  I_CLEAN_CORRECTED[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]
  
), use.names = T)

message(
  paste0("Number of records in I_RAW: ", nrow(TABLE_I),
         ", Number of records in I_RAW_CORRECTED: ", nrow(I_RAW_CORRECTED),
         ", Number of records in I_CLEAN_CORRECTED: ", nrow(I_CLEAN_CORRECTED),
         ", Number of records in GRASS_PY_CORRECTED: ", nrow(GRASS_PY_CORRECTED),
         ", Number of records in FALLOW: ", nrow(FALLOW),
         " I_CLEAN_CORRECTED+GRASS_PY_CORRECTED+FALLOW: ", nrow(I_CLEAN_CORRECTED)+nrow(GRASS_PY_CORRECTED)+ nrow(FALLOW)
  )
)





## Flowers and Nurseries ----
#'------------------------------------------------------------------------------
#'In the FADN data there is no information on the PRQ (production quantities). 
#'Thereis only information on the Total Output value.
#'
#'For this we will use the prices from the CAPRI time series.



### [CAPRI_FLOWER_PRICE] Prices from Capri on flowers ----
#'------------------------------------------------------------------------------
#' The prices from CAPRI are in thousand euros per ton. So we we need to divide them by 1000.
#' 
#' Also they have prices from 2011 to 2016.
#' 
#' for the subsequent year we use the prices of 2016.

tmp1 = CAPRI_DATA_TSERIES[COLS=="UVAG" & ROWS=="FLOW", .(NUTS0,YEAR,price.capri=value*0.001)]


#Add more years
tmp2 = copy(tmp1)

for(y in 2017:2025) {
  
  tmp2 = rbindlist(use.names = T,list(
    
    tmp2,
    tmp1[YEAR==2016,.(NUTS0,YEAR=y,price.capri)]
    
  ))
  
}

CAPRI_FLOWER_PRICE = copy(tmp2)[!is.na(NUTS0)]




### [CAPRI_NURS_PRICE] Prices from Capri on Nurseries ----
#'------------------------------------------------------------------------------
#' The prices from CAPRI are in thousand euros per ton. So we we need to divide them by 1000.
#' 
#' Also they have prices from 2011 to 2016.
#' 
#' for the subsequent year we use the prices of 2016.


tmp1 = CAPRI_DATA_TSERIES[COLS=="UVAG" & ROWS=="NURS", .(NUTS0,YEAR,price.capri=value*0.001)]


#Add more years
tmp2 = copy(tmp1)

for(y in 2017:2025) {
  
  tmp2 = rbindlist(use.names = T,list(
    
    tmp2,
    tmp1[YEAR==2016,.(NUTS0,YEAR=y,price.capri)]
    
  ))
  
}

CAPRI_NURS_PRICE = copy(tmp2)


### [CAPRI_FRUTTMP_PRICE] Prices from Capri on other fruits of temperate zones ----
#'------------------------------------------------------------------------------
#' We get the OFRU prices from CAPRI.
#' 
#' Also they have prices from 2011 to 2016.
#' 
#' for the subsequent year we use the prices of 2016.


tmp1 = CAPRI_DATA_TSERIES[COLS=="UVAG" & ROWS=="OFRU", .(NUTS0,YEAR,price.capri=value)]


#Add more years
tmp2 = copy(tmp1)

for(y in 2017:2025) {
  
  tmp2 = rbindlist(use.names = T,list(
    
    tmp2,
    tmp1[YEAR==2016,.(NUTS0,YEAR=y,price.capri)]
    
  ))
  
}

CAPRI_FRUTTMP_PRICE = copy(tmp2)




### [I_FLOWERS] ----
#'------------------------------------------------------------------------------
#'If CAPRI does not have data for prices we assign the median over all EU
#'
#'The price we take it from CAPRI
#'
#'The Yield is computed as follows:
#'
#'  A\*YIELD\*PRICE = TO  => YIELD = TO/(A\*PRICE)


flower.crops = CONFIG$crop.groups$flowers

tmp1 = I_RAW_CORRECTED[CROP%in%flower.crops]

tmp1 = merge(
  tmp1,
  TABLE_AB[,.(ID,YEAR,NUTS0)],
  all.x=T,by=c("ID","YEAR")
)


tmp2 = merge(
  tmp1,
  CAPRI_FLOWER_PRICE,
  all.x=T,by=c("NUTS0","YEAR")
)


kable_print(
  caption="Missing CAPRI flower prices per NUTS0 after merging with CAPRI",
  tmp2[is.na(price.capri),.N,by=NUTS0]
)

price.capri.median = tmp2[,median(price.capri,na.rm = T)]
tmp2[is.na(price.capri),price.capri:=price.capri.median]


tmp2[,PRICE:=price.capri]
tmp2[,YIELD:=TO/(PRICE*A)]
tmp2[YIELD<0,YIELD:=0] #In case of negtive TO


I_FLOWERS = rbindlist(use.names=T,list(
  
  I_RAW_CORRECTED[!CROP%in%flower.crops],
  
  tmp2[,-c("NUTS0","price.capri")]
  
  
))



### [I_NURS] ----
#'------------------------------------------------------------------------------
#'If CAPRI does not have data for prices we assign the median over all EU
#'
#'The price we take it from CAPRI
#'
#'The Yield is computed as follows:
#'
#'  A\*YIELD\*PRICE = TO  => YIELD = TO/(A\*PRICE)

nurs.crops = CONFIG$crop.groups$nurseries

tmp1 = I_FLOWERS[CROP%in%nurs.crops]

tmp1 = merge(
  tmp1,
  TABLE_AB[,.(ID,YEAR,NUTS0)],
  all.x=T,by=c("ID","YEAR")
)


tmp2 = merge(
  tmp1,
  CAPRI_NURS_PRICE,
  all.x=T,by=c("NUTS0","YEAR")
)


knitr::kable(
  caption="Missing CAPRI nurseries prices per NUTS0 after merging with CAPRI",
  tmp2[is.na(price.capri),.N,by=NUTS0]
)

price.capri.median = tmp2[,median(price.capri,na.rm = T)]
tmp2[is.na(price.capri),price.capri:=price.capri.median]


tmp2[,PRICE:=price.capri]
tmp2[,YIELD:=TO/(PRICE*A)]
tmp2[YIELD<0,YIELD:=0] #In case of negtive TO


I_NURS = rbindlist(use.names=T,list(
  
  I_FLOWERS[!CROP%in%nurs.crops],
  
  tmp2[,-c("NUTS0","price.capri")]
  
  
))



knitr::kable(
  caption = "Crops with NA yields and prices before manual correction (and after all previous steps",
  I_NURS[is.na(YIELD),.N,by=CROP]
)





### [I_CFRUTTMP] ----
#'------------------------------------------------------------------------------
#' CFRUTTMP_A		I_A_40114_AA	Other fruit of temperate zones Area 
#' 
#' For some reason, there are no prices and yields of these
#'
#'If CAPRI does not have data for prices we assign the median over all EU
#'
#'The price we take it from CAPRI
#'
#'The Yield is computed as follows:
#'
#'  A\*YIELD\*PRICE = TO  => YIELD = TO/(A\*PRICE)

fruttmp.crops = "CFRUTTMP"

tmp1 = I_NURS[CROP%in%fruttmp.crops]

tmp1 = merge(
  tmp1,
  TABLE_AB[,.(ID,YEAR,NUTS0)],
  all.x=T,by=c("ID","YEAR")
)


tmp2 = merge(
  tmp1,
  CAPRI_FRUTTMP_PRICE,
  all.x=T,by=c("NUTS0","YEAR")
)


knitr::kable(
  caption="Missing CAPRI other fruits of temporary zones prices per NUTS0 after merging with CAPRI",
  tmp2[is.na(price.capri),.N,by=NUTS0]
)

price.capri.median = tmp2[,median(price.capri,na.rm = T)]
tmp2[is.na(price.capri),price.capri:=price.capri.median]


tmp2[,PRICE:=price.capri]
tmp2[,YIELD:=TO/(PRICE*A)]
tmp2[YIELD<0,YIELD:=0] #In case of negtive TO


I_CFRUTTMP = rbindlist(use.names=T,list(
  
  I_NURS[!CROP%in%fruttmp.crops],
  
  tmp2[,-c("NUTS0","price.capri")]
  
  
))



knitr::kable(
  caption = "Crops with NA yields and prices before manual correction (and after all previous steps",
  I_CFRUTTMP[is.na(YIELD),.N,by=CROP]
)




## Other corrections and imputations ----
#'------------------------------------------------------------------------------



### [I_NO_TO] Handle zero TO value ----
#'------------------------------------------------------------------------------
#' - For crops not belonging to grassland or green crops,  If TO=CV=OV=FUV=FC=0, I remove PRICE/YIELD imputed





EXCEL.list[["CORRECT_TO"]] = list()


EXCEL.list[["CORRECT_TO"]][["Number of observations before any corrections, where PRQ==0 & SQ==0 & SV==0 & OV==0 & CV==0 & FUV==0 & FCV==0 & TO==0"]] = 
  dcast(
    I_CFRUTTMP[!CROP%in%c(CONFIG$crop.groups$grassland,CONFIG$crop.groups$crops_harv_green),
            .N,by=.(CROP,ALL.zero=(PRQ==0 & SQ==0 & SV==0 & OV==0 & CV==0 & FUV==0 & FCV==0 & TO==0))],
    CROP~ALL.zero,value.var="N",fill=0
  )[,zero.perc:=`TRUE`/(`TRUE`+`FALSE`)][]


I_NO_TO = copy(I_CFRUTTMP)

I_NO_TO[!CROP%in%c(CONFIG$crop.groups$grassland,CONFIG$crop.groups$crops_harv_green) & PRQ==0 & SQ==0 & SV==0 & OV==0 & CV==0 & FUV==0 & FCV==0 & TO==0,
           ":="(PRICE=0,YIELD=0)]







### [I_BALANCED] Validate Total Output Balance ----
#'------------------------------------------------------------------------------
#'
#'Total output = Production Value = Sales Value + Farm consumption Value + Farm Use Value + Stock change (CV-OV)
#'
#'The derived Prices and Yields should be compatible with the reported Total output.
#'
#'Thus we test if A*PRICE\*YIELD is close to TO.
#'
#'For farms that have a TO>0, if it is below 80% or above 80%, we take action to correct it.
#'
#'This is how we do it:
#'  
#'  Assume the (TO/TO.est) = r   =>  (TO/ (A\*P\*Y) ) = r
#'
#'=> TO = r \* (A\*P\*Y)
#'
#'The problem is to allocate the change r to P and Y and at the same time, Pmin<P<Pmax and Ymin<Y<Ymax.
#'
#'We will always correct both P and Y in the same direction that r is. If r>0, then P and Y can only increase. If r<0, P and Y can only decrease.
#'
#'We will increase more the component (P or Y) that is further from the limit towards the increase must be done (Ymax if r>1, Ymin if r<1).
#'
#'Thus, assume that r>0:
#'  
#'  Y.pos = (Ymax-Y)/(Ymax-Ymin)   and P.pos=(Pmax-P)/(Pmax-Pmin)
#'
#'Both of the above numbers are in [0,1] and express the relative posistion of the current Y or P in the min,max range.
#'
#'Thus, we will allocate r as follows:
#'  
#'  r.Y = Y.pos/(Y.pos+P.pos)   and  r.P = P.pos/(Y.pos+P.pos)    (both numbers are in [0,1])
#'
#'Thus, since we need r.Y\*r.P = r  => log(r.Y\*r.P) = log(r)  => log(r.Y) + log(r.P) = log(r) 
#'
#'
#'Also, we correct the CVEGUG, where we let the yield move freely so as to satisfy the observed TO. For this crop, we will set an aritrary threshold of X and Y.
#'
#'We exclude CGRSTMP and CFLAND from these calculations, since the TO data is missing anyway.
#'We also exclude CARALNDSED, since the original data seem strange.

tmp1 = merge(
  I_NO_TO,
  TABLE_AB[,.(ID,YEAR,NUTS0)],
  by=c("ID","YEAR"),
  all.x=T
)


I_BALANCED = rbindlist(use.names = T,list(
  
  merge(   #all excep CVEGUG
    tmp1[CROP!="CVEGUG"],
    tmp1[CROP!="CVEGUG",.(YIELD.min=min(YIELD),YIELD.max=max(YIELD),PRICE.min=min(PRICE),PRICE.max=max(PRICE)),
         by=.(NUTS0,CROP)],
    by=c("NUTS0","CROP"), all.x=T
  ),
  
  merge(   # CVEGUG
    tmp1[CROP=="CVEGUG"],
    tmp1[CROP=="CVEGUG",.(YIELD.min=min(YIELD),YIELD.max=max(YIELD),PRICE.min=min(PRICE),PRICE.max=max(PRICE)),
         by=.(CROP)],
    by=c("CROP"), all.x=T
  )
  
))

I_BALANCED[YIELD.min==YIELD.max,YIELD.max:=1.001*YIELD.max]
I_BALANCED[PRICE.min==PRICE.max,PRICE.max:=1.001*PRICE.max]


I_BALANCED[,":="(
  TO=SV+FUV+FCV+CV-OV,
  TO.est=A*PRICE*YIELD
)]


I_BALANCED[,":="(
  TO.diff=TO.est-TO,
  TO.diff.perc=(TO.est-TO)/TO,
  TO.to.TO_set = TO/TO.est
)]

I_BALANCED[,APPLY_BALANCE:=ifelse(CROP%in%c("CFLND","CNURS","CFLWUG","CFLWOUT"),FALSE,TRUE)]  #select which crops to apply the procedure for

I_BALANCED[TO.to.TO_set<1 & abs(PRICE-PRICE.min)<.01 & abs(YIELD-YIELD.min)<.01, APPLY_BALANCE:=F]  #if we are already in the lower limit
I_BALANCED[TO.to.TO_set>1 & abs(PRICE-PRICE.max)<.01 & abs(YIELD-YIELD.max)<.01, APPLY_BALANCE:=F] #if we are already in the upper limit

I_BALANCED[TO.to.TO_set>=0.98 & TO.to.TO_set<=1.02, APPLY_BALANCE:=F]
I_BALANCED[TO==0 | TO<0, APPLY_BALANCE:=F]


I_BALANCED[APPLY_BALANCE==T & TO.to.TO_set>1, ":="(
  Y.pos=(YIELD.max-YIELD)/(YIELD.max-YIELD.min),
  P.pos=(PRICE.max-PRICE)/(PRICE.max-PRICE.min)
)]

I_BALANCED[APPLY_BALANCE==T & TO.to.TO_set<1 , ":="(
  Y.pos=(YIELD.min-YIELD)/(YIELD.min-YIELD.max),
  P.pos=(PRICE.min-PRICE)/(PRICE.min-PRICE.max)
)]

I_BALANCED[APPLY_BALANCE==T,":="(
  r.Y = Y.pos/(Y.pos+P.pos) ,
  r.P = P.pos/(Y.pos+P.pos)  
)]

I_BALANCED[APPLY_BALANCE==T,
           ":="(
             YIELD.old =  YIELD,
             PRICE.old = PRICE,
             YIELD.new = (TO.to.TO_set^r.Y) * YIELD,
             PRICE.new = (TO.to.TO_set^r.P)  * PRICE 
           )]


I_BALANCED[APPLY_BALANCE==T,
           ":="(
             YIELD = ifelse(YIELD.new>YIELD.max, YIELD.max,  ifelse(YIELD.new<YIELD.min ,YIELD.min, YIELD.new  )      ),
             PRICE = ifelse(PRICE.new>PRICE.max, PRICE.max,  ifelse(PRICE.new<PRICE.min ,PRICE.min, PRICE.new  )      )
           )]

I_BALANCED[, To.est.new:=ifelse(APPLY_BALANCE==T,A*PRICE*YIELD,TO)]





### [I_MANUAL] Manual corrections of Yield and Prices ----
#'------------------------------------------------------------------------------
#'
#'If after all we have done, we still observe absurd Yield and/or Price values, we will apply manual corrections.
#'
#'The corrections we apply are:
#'
#'  * There are still absurd Yields for CARALNDSED in Croatia (e.g. 20000 tn/ha). We set a hard limit of Yield=2 tn/ha
#'  
#'  * For some activities there is still no data on Yields and Prices:  CCRPPERMOTH


I_MANUAL = copy(I_BALANCED)


# There are still absurd Yields for CARALNDSED in Croatia (e.g. 20000 tn/ha). We set a hard limit of Yield=2 tn/ha
I_MANUAL[CROP=="CARALNDSED" & YIELD>2, YIELD:=2]


#   CCRPPERMOTH
#We set an arbitrary price of 100 euro per ton
I_MANUAL[CROP=="CCRPPERMOTH",PRICE:=100]
I_MANUAL[CROP=="CCRPPERMOTH",YIELD:=TO/(A*PRICE)]


#Still zero
knitr::kable(
  caption = "Crops with NA yields and prices after manual correction (last step; all will be set to PRICE=0 now)",
  I_MANUAL[is.na(YIELD),.N,by=CROP]
)


#For grassland and green-harvested crops, set TO and FUV explicitly.

I_MANUAL[CROP%in%c(CONFIG$crop.groups$grassland,CONFIG$crop.groups$crops_harv_green) &  To.est.new==0 &!is.na(YIELD) & !is.na(PRICE),
         ":="(
           FUV=A*PRICE*YIELD,
           To.est.new=A*PRICE*YIELD
         )]
  
  


#Set all na(YIELD) to 0
I_MANUAL[is.na(YIELD),":="(YIELD=0,PRICE=0)]
I_MANUAL[is.na(PRICE),":="(YIELD=0,PRICE=0)]


#Remove To.est.new=0
EXCEL.list[["I_MANUAL"]] = list(
  "Crops with To.est.new after manual correction; TRUE means the To.est.new (everything will be removed except FALLOW)"=
    dcast(
      I_MANUAL[,.N,by=.(To.est.new.zro=(To.est.new==0),CROP)],
      CROP~To.est.new.zro,
      value.var="N",fill=0
    )
)


I_MANUAL = I_MANUAL[(!CROP=="CFLND" & To.est.new>0) | CROP=="CFLND"]



## [TABLE_I.new] The new table I with the imputed values ----
#'------------------------------------------------------------------------------

TABLE_I.new=I_MANUAL[,.(ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO=To.est.new,YIELD,PRICE)]




# Validation of imputations ----
#'------------------------------------------------------------------------------

#Check if the original TO equals to the yield and price we have estimated
EXCEL.list[["VALIDATION_TABLE"]] = list(
  "Total output from TO (original) and from A*YIELD*PRICE (estimations); in mil eur; represented farms (after multiplication with weights)" = 
    dcast(
      rbindlist(use.names=T,list(
        
        merge(
          TABLE_I,
          TABLE_AB[,.(ID,YEAR)],
          all.x=T,by=c("ID","YEAR")
        )[,.(variable="fadn_TO",value=sum(0.000001*w*TO,na.rm=T)),by=CROP],
        
        merge(
          TABLE_I.new,
          TABLE_AB[,.(ID,YEAR,w)],
          all.x=T,by=c("ID","YEAR")
        )[,.(variable="own_TO",value=sum(0.000001*w*TO,na.rm=T)),by=CROP]
        
      )),
      CROP~variable
    ),
  
  
  "Total output from FUV (original) and from A*YIELD*PRICE (estimations); in mil eur; represented farms (after multiplication with weights)" = 
    dcast(
      rbindlist(use.names=T,list(
        
        merge(
          TABLE_I,
          TABLE_AB[,.(ID,YEAR)],
          all.x=T,by=c("ID","YEAR")
        )[,.(variable="fadn_FUV",value=sum(0.000001*w*FUV,na.rm=T)),by=CROP],
        
        merge(
          TABLE_I.new,
          TABLE_AB[,.(ID,YEAR,w)],
          all.x=T,by=c("ID","YEAR")
        )[,.(variable="own_FUV",value=sum(0.000001*w*FUV,na.rm=T)),by=CROP]
        
      )),
      CROP~variable
    )
)


#Review how initial and own TABLE_I differ
tmp1 = merge(
  TABLE_I[,.(ID,YEAR,CROP,FUV.orig=FUV,TO.orig=TO)],
  TABLE_I.new[,.(ID,YEAR,CROP,FUV.own=FUV,TO.own=TO)],
  all.x=T,by=c("ID","YEAR","CROP")
)

tmp1[,TO.perc:=(TO.own-TO.orig)/TO.orig]
tmp1[,FUV.perc:=(FUV.own-FUV.orig)/FUV.orig]

EXCEL.list[["VALIDATION_TABLE"]][["Quantile of TO-own minus TO-original TO (% of original"]] =
  tmp1[TO.orig>0 | TO.own>0,as.list(quantile(TO.perc,na.rm=T)),by=CROP]

EXCEL.list[["VALIDATION_TABLE"]][["Quantile of FUV-own minus FUV-original TO (% of original"]] =
  tmp1[FUV.orig>0 | FUV.own>0,as.list(quantile(FUV.perc,na.rm=T)),by=CROP]










# Save data ----
#'------------------------------------------------------------------------------





#table A+B
message("Copying table A+B ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_AB.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_AB.RDS"),
  overwrite = TRUE
)


#table C
message("Copying table C ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_C.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_C.RDS"),
  overwrite = TRUE
)


#table D
message("Copying table D ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_D.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_D.RDS"),
  overwrite = TRUE
)



#table SE
message("Copying table SE ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_SE.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_SE.RDS"),
  overwrite = TRUE
)


#table H
message("Copying table H ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_H.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_H.RDS"),
  overwrite = TRUE
) 


message("Saving new table I ... ")
saveRDS(TABLE_I.new,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_I.RDS"))


#table M
message("Copying table M ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_M.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_M.RDS"),
  overwrite = TRUE
) 





save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,"_report.xlsx"))

