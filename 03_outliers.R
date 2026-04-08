#.....................................................................................................................
#'
#'
# The purpose of this file is to detect and correct the outliers in YIELDS and PRICES of the raw FADN data.
#
# In case we detect yields/price outlier for an observation (i.e. a farm-crop combination), we set this value to NA in order for the next step (input_values) to estimate it.
#
# Apart from changing the PRICE and YIELD columns, we do not do any other data alterations.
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
  load_folder =  "02_convert_to_tables",

  #what is the directory to save the data from this step
  save_folder =  "03_outliers",

  #Where the external data is
  external_data_dir="E:/iiasa_fadn/external_data",

  #Where to save a report file of this step
  report_file="_report.xlsx",

  #The IQR thresholds
  iqr_coeff = list(

    default = list(
      yield.low = 0.15,
      yield.high = 2.5,
      price.low = 0.15,
      price.high = 1.35
    ),

    CVEGUG = list(
      yield.low = .2,
      yield.high = 2.5,
      price.low = 0.55,
      price.high = 1.35
    ),

    CFLWOUT = list(
      yield.low = .2,
      yield.high = 2.5,
      price.low = 0.55,
      price.high = 1.35
    ),

    CFLWUG = list(
      yield.low = .2,
      yield.high = 2.5,
      price.low = 0.55,
      price.high = 1.35
    ),

    CWINE = list(
      yield.low = .6,
      yield.high = 1.5,
      price.low = 0.55,
      price.high = 1.35
    ),

    CBERRY = list(
      yield.low = 0.15,
      yield.high = 2.5,
      price.low = 0.15,
      price.high = 2.5
    )


  ),


  #Groups of crops to deal as one for o
  crop.groups = list(
    cereals = c("CWHTC", "CWHTD", "CRYE", "CBRL", "COAT", "CMZ", "CRICE"),
    `other arable` = c("CPOT", "CSUGBT", "CFODRTBR","CCEROTH"),
    `vegetables, pulses, flowers` = c("CPEA", "CLNTL", "CCRPPROTOTH", "CVEGOF", "CVEGMG", "CVEGUG", "CFLWOUT", "CFLWUG"),
    industrial=c("CTOBAC", "CHOP", "CCOTN", "CRAPE", "CSNFL", "CSOYA", "CLINSED", "CCRPOILOTH", "CFLAX", "CHEMP", "CFIBOTH", "CMEDIC", "CSUGCN", "CCRPINDOTH"),
    feed=c("CGRSTMP", "CFODMZ", "CLEG", "CFODOTH", "CARALNDSED", "CARAOTH"),
    permanent=c("CAPL", "CPEAR", "CPEACH", "CFRUTTMP", "CFRUTTRPL", "CBERRY", "CNUT", "CORANG", "CCITRSML", "CLMON", "CCITROTH"),
    `olives and grapes`=c("COLV", "COLVFR", "COLVOIL", "CWINE", "CGRPTAB", "CRAISIN", "CGRPWIN"),
    `other permanent`=c("CNURS", "CCRPPERMOTH", "CPERMUG")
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


print(CONFIG);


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

## [TABLE_H] ----
#'------------------------------------------------------------------------------

TABLE_H = readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_H.RDS"))





#Regression bivariate method costs and output value ----
#'------------------------------------------------------------------------------
#' We regress the output value (from table I) to the costs (from Table H)
#' We check per farm type and NUTS0
#' We remove farms that are outliers

tmp1 <- merge(
  TABLE_I[, .(TO = sum(TO)), by = .(ID, YEAR)],
  TABLE_H[, .(ID, YEAR, TC = ILVOTH_V +
    IVET_V +
    IPLTRFEDFPR_V +
    IPIGFEDFPR_V +
    ILVFEDFPR_V +
    IPLTRFEDPUR_V +
    IPIGFEDPUR_V +
    IGRFEDCRSPUR_V +
    IGRFEDCNCTRPUR_V +
    ICRPOTH_V +
    IPROT_V +
    IMAN_V +
    IFERT_V +
    ISEDPUR_V +
    ICAR_V +
    IFULS_V +
    IUPKP_V +
    ICNTR_V +
    IWGSS_V +
    IWATR_V +
    IHFULS_V +
    IELE_V)],
  by = c("ID", "YEAR")
)

tmp1 <- merge(
  tmp1,
  TABLE_AB[, .(ID, YEAR, TF8, TF14, NUTS0, ORGANIC)],
  by = c("ID", "YEAR")
)

#regress TO to TC by YEAR, TF14 and NUTS0
tmp1[, c("residuals", "outlier") := {
  if(.N < 5) {
    list(NA_real_, FALSE)
  } else {
    model <- lm(TO ~ TC)
    res <- resid(model)
    sd_res <- sd(res, na.rm = TRUE)
    list(res, abs(res) > 2*sd_res)
  }
}, by = .(YEAR, TF14, NUTS0, ORGANIC)]



#IQR univariate method for crops ----
#'------------------------------------------------------------------------------
#' We fix price and yield of table I


## Yields ----
#'------------------------------------------------------------------------------
#'In this section, for all the observations (FARM-CROP) that it was possible to calculate yield (there was PRQ and A), we do yield outlier detection based on IQR.
#'When we detect an outlier, we set the YIELD of the observation to NA (not available), so that it can be imputed in the next step (04.impute_values).



### [CROPS_YIELD.c] Crops included ----
#'------------------------------------------------------------------------------

CROPS_YIELD.c = c("CWHTC", "CWHTD", "CRYE", "CBRL", "COAT", "CMZ",
"CRICE", "CCEROTH", "CPEA", "CLNTL", "CCRPPROTOTH", "CPOT", "CSUGBT", "CFODRTBR",
"CTOBAC", "CHOP", "CCOTN", "CRAPE", "CSNFL", "CSOYA", "CLINSED", "CCRPOILOTH",
"CFLAX", "CHEMP", "CFIBOTH", "CMEDIC", "CSUGCN", "CCRPINDOTH", "CVEGOF", "CVEGMG",
"CVEGUG", "CGRSTMP", "CFODMZ", "CLEG", "CFODOTH", "CARALNDSED",
"CARAOTH", "CAPL", "CPEAR",
"CPEACH", "CFRUTTMP", "CFRUTTRPL", "CBERRY", "CNUT", "CORANG", "CCITRSML", "CLMON",
"CCITROTH", "COLV", "COLVFR", "COLVOIL", "CWINE", "CGRPTAB", "CRAISIN", "CGRPWIN",
"CCRPPERMOTH", "CPERMUG", "CFLWOUT", "CFLWUG", "CNURS")

#we do not include:
# Fallow: "CFLND"
# Grassland: "CGRSXRG", "CRG", "CGRSNOUSESUB"


### [YIELD_DATA] Yield data to work with ----
#'------------------------------------------------------------------------------
#'Keep yields of selected crops and also remove NA yield data

YIELD_DATA = TABLE_I[!is.na(YIELD) & CROP%in%CROPS_YIELD.c]



kable_print(
  data.table( NAs=sum(YIELD_DATA[is.na(YIELD),.N]),Infs=sum(YIELD_DATA[is.infinite(YIELD),.N])),
  caption = "Number of NAs and Infs in YIELDs"
)




### [YIELD_IQR] Calculate Interquantile range ----
#'------------------------------------------------------------------------------
#'We calculate the interquantile ranges for each CROP in the NUTS0 level.
#'We use all years to do so.

YIELD_IQR = YIELD_DATA[,as.list(quantile(YIELD)),by=.(CROP,NUTS0)]

YIELD_IQR[,IQR:=`75%`-`25%`]


#default (for all crops)
YIELD_IQR[,":="(
  Y.lower=`25%`-CONFIG$iqr_coeff$default$yield.low*IQR,
  Y.upper = `75%`+CONFIG$iqr_coeff$default$yield.high*IQR
)]

#replace with crop specific limits
for(cr in names(CONFIG$iqr_coeff)[names(CONFIG$iqr_coeff)!="default"]) {

  YIELD_IQR[CROP==cr,":="(
  Y.lower=`25%`-CONFIG$iqr_coeff[[cr]]$yield.low*IQR,
  Y.upper = `75%`+CONFIG$iqr_coeff[[cr]]$yield.high*IQR
)]

}

YIELD_IQR[Y.lower<0,Y.lower:=0]

EXCEL.list[["YIELD_IQR"]] = YIELD_IQR


kable_print(
  YIELD_IQR[,as.list(quantile(Y.lower)),by=CROP],
  caption = "Distribution of 'lower.accepted' YIELD per CROP",
  digits.cur = 1
)


kable_print(
  YIELD_IQR[,as.list(quantile(Y.upper)),by=CROP],
  caption = "Distribution of 'upper.accepted' YIELD per CROP",
  digits.cur = 1
)




### [YIELD_OUTLIERS] Find outliers ----
#'------------------------------------------------------------------------------


YIELD_OUTLIERS = merge(
  YIELD_DATA,
  YIELD_IQR[,.(CROP,NUTS0,Y.lower,Y.upper,Y.25q=`25%`,Y.75q=`75%`)],
  by=c("CROP","NUTS0"),
  all.x=T
)

YIELD_OUTLIERS[YIELD<Y.lower,OUTLIER:="Lower"]
YIELD_OUTLIERS[YIELD>Y.upper,OUTLIER:="Upper"]
YIELD_OUTLIERS[is.na(OUTLIER),OUTLIER:="No"]


EXCEL.list[["YIELD_OUTLIERS"]] = list(
  "Frequency per type of YIELD-outlier and per CROP" = dcast( YIELD_OUTLIERS[,.N,by=.(CROP,OUTLIER)], CROP~OUTLIER  ,value.var="N")
)



### [YIELD_CORRECTED] Correct outliers ----
#'------------------------------------------------------------------------------
#'If a yield is above the upper threshold, we set this yield to NA

YIELD_CORRECTED = copy(YIELD_OUTLIERS)

#correct upper
YIELD_CORRECTED[OUTLIER%in%c("Lower","Upper"),YIELD:=NA]





###   Correction statistics -----
#'------------------------------------------------------------------------------

EXCEL.list[["Yield_statistics"]] = list()


EXCEL.list[["Yield_statistics"]][["% of YIELD-Outliers per NUTS0 and per Crop"]] =
  dcast(
    merge(
      YIELD_OUTLIERS[OUTLIER%in%c("Lower","Upper"),.(Outlier.obs=.N),by=.(NUTS0,CROP)],
      YIELD_OUTLIERS[,.(Total.obs=.N),by=.(NUTS0,CROP)],
      all.y=T,by=c("NUTS0","CROP")
    )[is.na(Outlier.obs),Outlier.obs:=0][,Outlier.perc:=Outlier.obs/Total.obs],
    CROP~NUTS0,value.var = "Outlier.perc",fun.aggregate = sum
  )


#Quantiles before and after the correction, for each NUTS0
data.stat = rbind(
  YIELD_OUTLIERS[,as.list(quantile(YIELD)),
                                           by=.(NUTS0,CROP)][,TYPE:='before.correction'],
   YIELD_CORRECTED[,as.list(quantile(YIELD,na.rm=T)),
                                           by=.(NUTS0,CROP)][,TYPE:='after.correction'],

  YIELD_OUTLIERS[,c(NUTS0="EU",as.list(quantile(YIELD))),
                                           by=.(CROP)][,TYPE:='before.correction'],
   YIELD_CORRECTED[,c(NUTS0="EU",as.list(quantile(YIELD,na.rm=T))),
                                           by=.(CROP)][,TYPE:='after.correction']
)

data.stat = melt(data.stat,id.vars = c("NUTS0", "CROP", "TYPE"))

EXCEL.list[["Yield_statistics"]][["Quantiles of YIELD, per NUTS0 and per crop, before and after the outlier correction"]] =
  dcast(data.stat,NUTS0+CROP+TYPE~variable,value.var = "value")








## Prices ----
#'------------------------------------------------------------------------------
#'In this section, for all the observations (FARM-CROP) that it was possible to calculate price (see I_PRICES section on 02.filtered_load), we do yield outlier detection based on IQR.
#'When we detect an outlier, we set the PRICE of the observation to NA (not available), so that it can be imputed in the next step (04.impute_values).



### [CROPS_PRICE.c] Crops included ----
#'------------------------------------------------------------------------------

CROPS_PRICE.c = c("CWHTC", "CWHTD", "CRYE", "CBRL", "COAT", "CMZ",
"CRICE", "CCEROTH", "CPEA", "CLNTL", "CCRPPROTOTH", "CPOT", "CSUGBT", "CFODRTBR",
"CTOBAC", "CHOP", "CCOTN", "CRAPE", "CSNFL", "CSOYA", "CLINSED", "CCRPOILOTH",
"CFLAX", "CHEMP", "CFIBOTH", "CMEDIC", "CSUGCN", "CCRPINDOTH", "CVEGOF", "CVEGMG",
"CVEGUG", "CGRSTMP", "CFODMZ", "CLEG", "CFODOTH", "CARALNDSED",
"CARAOTH", "CFLND", "CAPL", "CPEAR",
"CPEACH", "CFRUTTMP", "CFRUTTRPL", "CBERRY", "CNUT", "CORANG", "CCITRSML", "CLMON",
"CCITROTH", "COLV", "COLVFR", "COLVOIL", "CWINE", "CGRPTAB", "CRAISIN", "CGRPWIN",
"CCRPPERMOTH", "CPERMUG")

#we do not include:
# Flowers & Nursery: "CFLWOUT", "CFLWUG", "CNURS"
# Fallow: "CFLND"
# Grassland: "CGRSXRG", "CRG", "CGRSNOUSESUB"



### [PRICE_DATA] Price data to work with ----
#'------------------------------------------------------------------------------
#'Keep yields of selected crops and also remove NA yield data.

PRICE_DATA = TABLE_I[!is.na(PRICE) & CROP%in%CROPS_PRICE.c]


kable_print(
  data.table( NAs=sum(PRICE_DATA[is.na(PRICE),.N]),Infs=sum(PRICE_DATA[is.infinite(PRICE),.N])),
  caption = "Number of NAs and Infs in PRICEs"
)





### [PRICE_IQR] Calculate Interquantile range ----
#'------------------------------------------------------------------------------
#'We calculate the interquantile ranges for each CROP in the NUTS0 level.
#'We use all years to do so.


PRICE_IQR = PRICE_DATA[,as.list(quantile(PRICE)),by=list(CROP,NUTS0)]

PRICE_IQR[,IQR:=`75%`-`25%`]

#default (for all crops)
PRICE_IQR[,":="(
  P.lower=`25%`-CONFIG$iqr_coeff$default$price.low*IQR,
  P.upper=`75%`+CONFIG$iqr_coeff$default$price.high*IQR
)]


#replace with crop specific limits
for(cr in names(CONFIG$iqr_coeff)[names(CONFIG$iqr_coeff)!="default"]) {

  PRICE_IQR[CROP==cr,":="(
  P.lower=`25%`-CONFIG$iqr_coeff[[cr]]$price.low*IQR,
  P.upper = `75%`+CONFIG$iqr_coeff[[cr]]$price.high*IQR
)]

}



PRICE_IQR[P.lower<0,P.lower:=0]

EXCEL.list[["PRICE_IQR"]] = PRICE_IQR




### [PRICE_OUTLIERS] Find outliers ----
#'------------------------------------------------------------------------------

PRICE_OUTLIERS = merge(
  PRICE_DATA,
  PRICE_IQR[,.(CROP,NUTS0,P.lower,P.upper,P.25q=`25%`,P.75q=`75%`)],
  by=c("CROP","NUTS0"),
  all.x=T
)

PRICE_OUTLIERS[PRICE<P.lower,OUTLIER:="Lower"]
PRICE_OUTLIERS[PRICE>P.upper,OUTLIER:="Upper"]
PRICE_OUTLIERS[is.na(OUTLIER),OUTLIER:="No"]



EXCEL.list[["PRICE_OUTLIERS"]] = list(
  "Frequency per type of PRICE-outlier and per CROP" =  dcast( PRICE_OUTLIERS[,.N,by=.(CROP,OUTLIER)], CROP~OUTLIER  )
)






### [PRICE_CORRECTED] Correct outliers
#'------------------------------------------------------------------------------
#'We will set the PRICe to NA, so that it can imputed from observations close to the farm.


PRICE_CORRECTED = copy(PRICE_OUTLIERS)

#correct lower
PRICE_CORRECTED[ OUTLIER%in%c("Lower","Upper"),PRICE:=NA]




### Correction statistics ----
#'------------------------------------------------------------------------------

EXCEL.list[["Price_statistics"]] = list()


EXCEL.list[["Price_statistics"]][["% of PRICE-Outliers per NUTS0 and per Crop"]] = dcast(
    merge(
      PRICE_OUTLIERS[OUTLIER%in%c("Lower","Upper"),.(Outlier.obs=.N),by=.(NUTS0,CROP)],
      PRICE_OUTLIERS[,.(Total.obs=.N),by=.(NUTS0,CROP)],
      all.y=T,by=c("NUTS0","CROP")
    )[is.na(Outlier.obs),Outlier.obs:=0][,Outlier.perc:=Outlier.obs/Total.obs],
    CROP~NUTS0,value.var = "Outlier.perc",fun.aggregate = sum
  )


#Quantiles before and after the correction, for each NUTS0
data.stat = rbindlist(use.names = T,list(
  PRICE_OUTLIERS[,as.list(quantile(PRICE,na.rm=T)),
                 by=.(NUTS0,CROP)][,TYPE:='before.correction'],
  PRICE_CORRECTED[,as.list(quantile(PRICE,na.rm=T)),
                 by=.(NUTS0,CROP)][,TYPE:='after.correction'],

  PRICE_OUTLIERS[,c(NUTS0="EU",as.list(quantile(PRICE,na.rm=T))),
                 by=.(CROP)][,TYPE:='before.correction'],
  PRICE_CORRECTED[,c(NUTS0="EU",as.list(quantile(PRICE,na.rm=T))),
                 by=.(CROP)][,TYPE:='after.correction']
))

data.stat = melt(data.stat,id.vars = c("NUTS0", "CROP", "TYPE"))

EXCEL.list[["Price_statistics"]][["Quantiles of PRICE, per NUTS0 and per crop, before and after the outlier correction"]]=
  dcast(data.stat,NUTS0+CROP+TYPE~variable,value.var = "value")




## Merge Yield and Price corrections ----
#'------------------------------------------------------------------------------


### [SAVE_YIELD] Save Yields ----
#'------------------------------------------------------------------------------
#'We replace the columns of PRQ, YIELD of observations of TABLE_I, with the ones we corrected.


#remove from TABLE_I, the observations that we corrected in YIELD_CORRECTED

#get corrections
tmp.obs.corr.in.yield = YIELD_CORRECTED[!OUTLIER=="No"]

#get records affected from yield correction
tmp1 = TABLE_I[paste0(ID,"_",CROP,"_",YEAR)%in%tmp.obs.corr.in.yield[,paste0(ID,"_",CROP,"_",YEAR)]]

#remove the PRQ,YIELD coluns
tmp1[,c("PRQ", "YIELD") := NULL]

#replace the columns YIELD,PRQ of those records
tmp2=merge(tmp1,
           tmp.obs.corr.in.yield[,.(ID,YEAR,CROP,PRQ,YIELD)],
           by=c("ID","YEAR","CROP"))



#Add records  affected from Yield correction back to the initial table
SAVE_YIELD=rbindlist(use.names = T,list(
  TABLE_I[!paste0(ID,"_",CROP,"_",YEAR)%in%tmp.obs.corr.in.yield[,paste0(ID,"_",CROP,"_",YEAR)]],
  tmp2))


#check nothing is missing
print(paste0("Number of records in TABLE_I but not int SAVE_YIELD (should be 0): ",
             nrow(
               TABLE_I[!paste0(ID,"_",CROP,"_",YEAR)%in%SAVE_YIELD[,paste0(ID,"_",CROP,"_",YEAR)]]
             ))
      )







#### [SAVE_PRICE] Save Prices
#'------------------------------------------------------------------------------
#'We replace the columns of PRQ, YIELD of observations of the b dataset, with the ones we corrected.



#remove from LOAD_WITH_NUTS, the observations that we corrected in YIELD_CORRECTED

#get corrections
tmp.obs.corr.in.price = PRICE_CORRECTED[!OUTLIER=="No"]

#get records affected from yield correction
tmp1 = SAVE_YIELD[paste0(ID,"_",CROP,"_",YEAR)%in%tmp.obs.corr.in.price[,paste0(ID,"_",CROP,"_",YEAR)]]

#remove the SV,PRICE coluns
tmp1[,c("SV", "PRICE") := NULL]

#replace the columns YIELD,PRQ of those records
tmp2=merge(tmp1,
           tmp.obs.corr.in.price[,.(ID,YEAR,CROP,SV,PRICE)],
           by=c("ID","YEAR","CROP"))



#Put back those recrods to the table that holds all records (jncluding yield changes)
SAVE_PRICE=rbindlist(use.names = T,list(
  SAVE_YIELD[!paste0(ID,"_",CROP,"_",YEAR)%in%tmp.obs.corr.in.price[,paste0(ID,"_",CROP,"_",YEAR)]],
  tmp2))




### [TABLE_I.new] Table I
#'------------------------------------------------------------------------------
#'We have to remove the records in LOAD_WITH_NUTS from LOAD and append with the updated value

tmp1=TABLE_I[!paste(ID,YEAR,CROP,sep="_")%in%SAVE_PRICE[,paste(ID,YEAR,CROP,sep="_")]]

TABLE_I.new=rbindlist(use.names = T,list(
  tmp1[,.(NUTS0,ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)],
  SAVE_PRICE[,.(NUTS0,ID,YEAR,CROP,A,TA,IRA,PRQ,SQ,SV,OV,CV,FUV,FCV,TO,YIELD,PRICE)]
))





## Check consistency ----
#'------------------------------------------------------------------------------



### Value balance ----
#'------------------------------------------------------------------------------
#'In theory, PRQ*PRICE + OV = SV + FUV + FCV + CV


tmp1 = merge(
  TABLE_I.new,
  TABLE_I[ SV>0 & PRQ>0 & SQ>.001,
        c( YIELD=as.list(quantile(PRQ/A,.5)), PRICE=as.list(quantile(SV/SQ,.5))),
        by=CROP
  ],
  by="CROP",all.x=T
)



tmp1[!is.na(PRICE) & !is.na(YIELD),":="(
  prod.obs=PRQ*PRICE,
  prod.ref = A*`YIELD.50%`*`PRICE.50%` + OV,
  demand = SV + FUV + FCV + CV - OV,
  balance = PRQ*PRICE + OV - SV - FUV - FCV - CV,
  balance.r = (PRQ*PRICE + OV)/(SV + FUV + FCV + CV)
)][
  ,":="(
    demand.obs.diff.perc= (prod.ref-demand)/prod.ref,
    prod.obs.diff.perc= (prod.ref-prod.obs)/prod.ref
  )
]



kable_print(
  caption="Quantiles of %diff between median supply and reported demand, per YEAR",
  tmp1[!is.na(PRICE) & !is.na(YIELD),as.list(quantile(prod.obs.diff.perc,na.rm=T)),by=.(CROP)],
  digits.cur = 2
)




### Number of records ----
#'------------------------------------------------------------------------------

#Number of records in total
print( paste0(
  "rows in TABLE_I: ",nrow(TABLE_I),
  ", rows in SAVE_PRICE: ",nrow(SAVE_PRICE),
  ", rows in SAVE_YIELD: ",nrow(SAVE_YIELD),
  ", rows in TABLE_I.new: ",nrow(TABLE_I.new)
))

#check nothing is missing
print(paste0("Number of records in LOAD_WITH_NUTS but not in SAVE_PRICE (should be 0): ",
             nrow(
               TABLE_I.new[!paste0(ID,"_",CROP,"_",YEAR)%in%SAVE_PRICE[,paste0(ID,"_",CROP,"_",YEAR)]]
             ))
)

#check duplicate records
print(paste0("Number of duplicate records (ID+YEAR+CROP) in SAVE_PRICE (should be 0): ",
             nrow(
               SAVE_PRICE[,.N,by=.(ID,CROP,YEAR)][N>1]
             ))
)





# Save data ----
#'------------------------------------------------------------------------------




saveRDS(TABLE_I,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"table_I.RDS"))



#Since we do not do any correction, we just copy the other tables

#table A+B
print(paste0(
  "Copying table A+B ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_AB.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_AB.RDS"),
    overwrite = T
  )
))

#table C
print(paste0(
  "Copying table C ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_C.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_C.RDS"),
    overwrite = T
  )
))

#table D
print(paste0(
  "Copying table D ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_D.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_D.RDS"),
    overwrite = T
  )
))

#table E
print(paste0(
  "Copying table E ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_E.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_E.RDS"),
    overwrite = T
  )
))

#table SE
print(paste0(
  "Copying table SE ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_SE.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_SE.RDS"),
    overwrite = T
  )
))


#table H
print(paste0(
  "Copying table H ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_H.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_H.RDS"),
    overwrite = T
  )
))

#table K
print(paste0(
  "Copying table K ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_K.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_K.RDS"),
    overwrite = T
  )
))

#table J
print(paste0(
  "Copying table J ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_J.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_J.RDS"),
    overwrite = T
  )
))

#table L
print(paste0(
  "Copying table L ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_L.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_L.RDS"),
    overwrite = T
  )
))

#table M
print(paste0(
  "Copying table M ... ",
  file.copy(
    file.path(CONFIG$database_dir,CONFIG$load_folder,"table_M.RDS"),
    file.path(CONFIG$database_dir,CONFIG$save_folder,"table_M.RDS"),
    overwrite = T
  )
))



save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,"_report.xlsx"))

