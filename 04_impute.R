#.....................................................................................................................
#'
#'
#' The purpose of this file is to impute missing data.
#'
#'The purpose of this file is to impute data that is NA (not available). We impute:
#'
#'  - Grassland yields. We use CAPRI data for this
#'  - Yields and prices of non-grassland crop that is NA. That includes any yields and prices that were detected as outliers in the previous step (03 detect outliers) 
#'  - Farm use Quantity
#'  - Production of straw (and yield)
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 11/April/2026
#.....................................................................................................................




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
  load_folder =  "03_outliers",

  #what is the directory to save the data from this step
  save_folder =  "04_impute",

  #Where the external data is
  external_data_dir="E:/iiasa_fadn/external_data",

  #Where to save a report file of this step
  report_file="_report.xlsx",
  
  #Groups of crops to deal as one for o
  crop.groups = list(
    cereals = c("CWHTC", "CWHTD", "CRYE", "CBRL", "COAT", "CMZ", "CRICE"),
    `other arable` = c("CPOT", "CSUGBT", "CFODRTBR","CCEROTH"),
    `vegetables, pulses, flowers` = c("CPEA", "CLNTL", "CCRPPROTOTH", "CVEGOF", "CVEGMG", "CVEGUG", "CFLWOUT", "CFLWUG"),
    industrial=c("CTOBAC", "CHOP", "CCOTN", "CRAPE", "CSNFL", "CSOYA", "CLINSED", "CCRPOILOTH", "CFLAX", "CHEMP", "CFIBOTH", "CMEDIC", "CSUGCN", "CCRPINDOTH"),
    feed=c("CGRSTMP", "CFODMZ", "CLEG", "CFODOTH", "CARALNDSED", "CARAOTH"),
    permanent=c("CAPL", "CPEAR", "CPEACH", "CFRUTTMP", "CFRUTTRPL", "CBERRY", "CNUT", "CORANG", "CCITRSML", "CLMON", "CCITROTH"),
    `olives and grapes`=c("COLV", "COLVFR", "COLVOIL", "CWINE", "CGRPTAB", "CRAISIN", "CGRPWIN"),
    `other permanent`=c("CNURS", "CCRPPERMOTH", "CPERMUG"),
    grassland=c("CGRSXRG","CRG","CGRSNOUSESUB"  ),
    fallow=c("CFLND")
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


## Create directories ----
#'------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir,CONFIG$save_folder ), recursive = TRUE)





#Load data ----
#'------------------------------------------------------------------------------



## [TABLE_AB] ----
#'------------------------------------------------------------------------------

TABLE_AB =  readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_AB.RDS"))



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






# Imputations ----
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

message("Reading CAPRI grassland data")

tmp1 = read_from_many_gdxs(
  symbol = "DATA",
  gdxfile_patt = "E:/iiasa_fadn/external_data/capri_data/capreg2016/Capreg_tseries/*.gdx",
  custom_colnames = c("NUTS","COLS","ROWS","YEAR")
)

tmp2 = tmp1$DATA[COLS%in%c("GRAE","GRAI","UVAG") & ROWS=="GRAS" & YEAR==2016,.(
  NUTS,variable=paste0(COLS,".",ROWS),value
)]

tmp2[,NUTS0:=gsub("^(..)(.*)$","\\1",NUTS)]

#Split BL (Belgium+Luxemburg) into BE + LU
tmp2 = rbind(
  tmp2,
  tmp2[NUTS=="BL000000",.(NUTS="LU000000",variable,value,NUTS0="LU")]
)

tmp2[NUTS0=="BL",":="(NUTS0="BE",NUTS=gsub("^(..)(.*)$","BE\\2",NUTS))]


CAPRI_GRAS_DATA = dcast(tmp2,NUTS~variable,value.var = "value")

CAPRI_GRAS_DATA[,NUTS2:=gsub("^(....)(.*)$","\\1",NUTS)]

CAPRI_GRAS_DATA[,GRAE.GRAS:=GRAE.GRAS*0.001]
CAPRI_GRAS_DATA[,GRAI.GRAS:=GRAI.GRAS*0.001]



### [GRASS_PY_TO_CORRECT] ----
#'------------------------------------------------------------------------------
#'We get only the grassland crops and merge with NUTS information and the CAPRI information.
#'In the case where for a NUTS2 areα there is no information available, we use the NUTS0 information.

tmp2 =  TABLE_I[CROP%in%CONFIG$crop.groups$grassland]

tmp3 = merge(
  tmp2,CAPRI_GRAS_DATA[,.(NUTS2,GRAE.GRAS,GRAI.GRAS,UVAG.GRAS)],
  all.x=T,by="NUTS2"
)


GRASS_PY_TO_CORRECT = rbindlist(use.names=T,list(
  tmp3[!is.na(GRAE.GRAS)],
  merge(
    tmp3[is.na(GRAE.GRAS)][,.(NUTS2,w,ID,YEAR,NUTS1,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE,NUTS0=substr(NUTS2,1,2))],
    CAPRI_GRAS_DATA[grep(pattern = "..000000",NUTS)][,.(NUTS0=substr(NUTS,1,2),GRAE.GRAS,GRAI.GRAS,UVAG.GRAS)],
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
#'Apart from setting the We set the PRQ=YIELD\*AREA and 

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
  OV=0,CV=0,FCV=0
)]

tmp1[CROP=="CRG",":="(
  YIELD=YIELD.CRG,
  PRQ=YIELD.CRG*A,
  PRICE=UVAG.GRAS,
  FUV=UVAG.GRAS*YIELD.CRG*A,
  OV=0,CV=0,FCV=0
)]


GRASS_PY_CORRECTED=tmp1[,.(NUTS2,ID,YEAR,NUTS1,TF14,TF8,ALTITUDE,ORGANIC,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]


EXCEL.list[["Statistics of missing values"]][["Areas of grassland types per country (year=2020)"]] = 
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

print(paste0("Observations to correct: ", nrow(PY_TO_CORRECT)," . Total observations: ", nrow(I_CLEAN)))

kable(
  dcast(
    rbindlist(list(
      PY_TO_CORRECT[is.na(PRICE),.(variable="PRICE.NA",value=.N),by=CROP],
      PY_TO_CORRECT[is.na(YIELD),.(variable="YIELD.NA",value=.N),by=CROP],
      I_CLEAN[,.(variable="All Obs",value=.N),by=CROP]
    )),
    CROP~variable,value.var = "value"
  )
  ,
  caption = "Observations with Yield-NA and Price-NA per crop"
)


# Save data ----
#'------------------------------------------------------------------------------




saveRDS(TABLE_I.new,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_I.RDS"))



#We alsoload the tables and keep only the farms that are not outliers according to the bivariate method



#table A+B
message("Copying table A+B ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_AB.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_AB.RDS")
)


#table C
message("Copying table C ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_C.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),    
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_C.RDS")
)


#table D
message("Copying table D ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_D.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),    
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_D.RDS")
)




#table SE
message("Copying table SE ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_SE.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),    
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_SE.RDS")
)



#table H
message("Copying table H ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_H.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),    
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_H.RDS")
)



#table M
message("Copying table M ... ")
saveRDS(
  merge(
    readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_M.RDS")),
    BIVARIATE_ACCEPTED_FARMS,
    by=c("ID","YEAR")
  ),    
  file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_M.RDS")
)





save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,"_report.xlsx"))

