#'------------------------------------------------------------------------------
#'
#' The purpose of this file is to allocate farm-level costs into the various cost categories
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
  load_folder =  "04_impute",
  
  #what is the directory to save the data from this step
  save_folder =  "05_cost_allocation",
  
  #The minimum observations to accept a cell for defining the yield quantiles
  yield_cell_min_size = 60,
  
  
  #Costs groups in relation to allocation to crop/livestock sector
  costs_groups = list(
    costs_crop_spec= c("IPROT_V","ICRPOTH_V","IFERT_V","ISEDFPR_V","ISEDPUR_V"),
    costs_lvst_spec = c("ILOTH_VET_V","ILVOTH_V","IVET_V","IPLTRFEDFPR_V","IPIGFEDFPR_V","ILVFEDFPR_V","IPLTRFEDPUR_V","IPIGFEDPUR_V","IGRFEDCRSPUR_V","IGRFEDCNCTRPUR_V"),
    costs_to_allocate = c("ICNTR_V","IFULS_V","IELE_V","IHFULS_V","IWATR_V","LABOR_VALUE")
  ),
  
  #Where to save a report file of this step
  report_file="_report.xlsx"
  
  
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

TABLE_AB = readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_AB.RDS"))

TABLE_AB = merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),sheet="ESC"))[,.(SIZC=ESC,ESC6.text=factor(ESC6.text))],
  all.x=T,by="SIZC"
)

TABLE_AB = merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),sheet="TF14"))[,.(TF14,TF3.text=factor(TF3.text))],
  all.x=T,by="TF14"
)



## [TABLE_I] ----
#'------------------------------------------------------------------------------

TABLE_I =   readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_I.RDS"))


## [TABLE_SE] ----
#'------------------------------------------------------------------------------

TABLE_SE =   readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_SE.RDS"))




## [WAGES] Wages ----
#'------------------------------------------------------------------------------
# SE011	Labour input	in hours
# SE015	Unpaid labour input	in AWU
# SE016	Unpaid labour input	in hours
# SE020	Paid labour input	in AWU
# SE021	Paid labour Input	in hours
# 

tmp1 = merge(
  TABLE_SE[,.(ID,YEAR,labor.all=SE011,labour.paid=SE021,labor.unpaid=SE016,wages.paid=SE370,wage=SE370/SE021)],
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS1,NUTS2,NUTS3,TF14,TF8)],
  by=c("ID","YEAR")
)

#merge the median for NUTS1-TF14-YEAR with original data
tmp2 = merge(
  tmp1,
  tmp1[labour.paid>0,.(wage.nuts1_tf14_year=quantile(wage,0.5)),by=.(NUTS1,TF14,YEAR)],
  all.x=T,
  by=c("NUTS1","TF14","YEAR")
)

tmp2 = merge(
  tmp2,
  tmp1[labour.paid>0,.(wage.nuts0_tf14_year=quantile(wage,0.5)),by=.(NUTS0,TF14,YEAR)],
  all.x=T,
  by=c("NUTS0","TF14","YEAR")
)

tmp2 = merge(
  tmp2,
  tmp1[labour.paid>0,.(wage.nuts0_year=quantile(wage,0.5)),by=.(NUTS0,YEAR)],
  all.x=T,
  by=c("NUTS0","YEAR")
)

tmp2 = merge(
  tmp2,
  tmp1[labour.paid>0,.(wage.year=quantile(wage,0.5)),by=.(YEAR)],
  all.x=T,
  by=c("YEAR")
)


#do the cascade; get the final table with wages
tmp3 = copy(tmp2)
tmp3[is.infinite(wage),wage:=NA]
tmp3[!is.na(wage),":="(source="own",wage.final=wage)]
tmp3[is.na(wage.final) & !is.na(wage.nuts1_tf14_year),":="(source="nuts1_tf14_year",wage.final=wage.nuts1_tf14_year)]
tmp3[is.na(wage.final) & !is.na(wage.nuts0_tf14_year),":="(source="nuts0_tf14_year",wage.final=wage.nuts0_tf14_year)]
tmp3[is.na(wage.final) & !is.na(wage.nuts0_year),":="(source="nuts0_year",wage.final=wage.nuts0_year)]
tmp3[is.na(wage.final) & !is.na(wage.year),":="(source="year",wage.final=wage.year)]

#correct cases where labour.paid==0 & wages.paid>0
## impute the hours of labour.paid
tmp3[labour.paid==0 & wages.paid>0,labour.paid:=wages.paid/wage.final]


kable_print(tmp3[,.N,by=source],caption = "Imputation of hours of labour by source of estimation")

WAGES = tmp3[,.(ID,YEAR,labor.all,labour.paid,labor.unpaid,wages.paid,wage.used=wage.final)]



## [TABLE_H] ----
#'------------------------------------------------------------------------------
#'Costs with all labour cost (including opportunity cost of labor) 

tmp1 = melt(
  readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"/TABLE_H.RDS"))[,-c("SOURCE_FILE")],
  id.vars=c("ID","YEAR"),
  variable.name = "cost_category"
)[value>0]

tmp2 = merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),"TABLE_H"))[,.(cost_category=common.name,cost_descr=factor(paste0("(",code,") ",description)))],
  all.x=T,by="cost_category"
)


#add foreign+family labor cost
TABLE_H = rbindlist(use.names=T,list(
  
  tmp2,
  
  WAGES[,.(cost_category="WAGE_PER_HOUR",ID,YEAR,value=wage.used,cost_descr="The wage (euro per hour); based on our own estimations")],
  
  WAGES[,.(cost_category="LABOR_VALUE",ID,YEAR,value=labor.all*wage.used,cost_descr="The total of labour, including opportunity cost (euro); based on our own estimations")]
  
  
))



## [UNDER_GLASS] Farms with crops under glass ----
#'------------------------------------------------------------------------------

UNDER_GLASS = TABLE_I[CROP%in%c("CFLWUG","CVEGUG"),.(TO.under_glass=sum(TO)),by=.(ID,YEAR)]



### ..[IRRIGATED] Farms with irrigated crops ----
#'------------------------------------------------------------------------------

IRRIGATED = TABLE_I[,.(A.irrigated=sum(IRA)),by=.(ID,YEAR)]


# Split costs between crop and livestock sectors ----
#'------------------------------------------------------------------------------
#' Take the ratio of the sum of the costs of each overhead category between the crop and the animal sector and use them as allocation key (per NUTS0 and ECS). We term this approach as MED. 
#' 
#' In both cases, if a farm has only crop or only animals, all costs are allocated to the corresponding category


## [COST_DATA_FOR_ALLOC] The cost data ----
#'------------------------------------------------------------------------------

tmp1 =  merge(
  TABLE_H[cost_category%in%CONFIG$costs_groups$costs_to_allocate],
  TABLE_AB[,.(ID,YEAR,NUTS0,TF14,ESC6=SIZ6,SYS02)],
  by=c("ID","YEAR")
)

COST_DATA_FOR_ALLOC = merge(
  tmp1,
  TABLE_SE[,.(ID,YEAR,uaa=SE025,TO.crop=SE135,lsu=SE080,TO.lvst=SE206)],
  all.x=T,by=c("ID","YEAR")
)



## [TABLE_H_med] The allocation based n MED approach  ----
#'------------------------------------------------------------------------------
#' ratios of the sum of costs between TF14 related to crop sector versus the ones related to animals
#' 
#' x+y=value
#' x/y = ratio
#' ... y = value/(1+ratio)
#' ... x = value-y


tmp1 = merge(
  TABLE_H[cost_category%in%CONFIG$costs_groups$costs_to_allocate],
  TABLE_AB[,.(ID,YEAR,NUTS0,TF3.text,ESC6=SIZ6,ESC6.text,SYS02)],
  by=c("ID","YEAR")
)

tmp2 = dcast(
  tmp1[,.(value=sum(value*SYS02)),by=.(TF3.text,ESC6,NUTS0,YEAR,cost_category)],
  YEAR+ESC6+NUTS0+cost_category~TF3.text,fill=0
)[,alloc:=`Crop sector`/`Animal sector`]


EXCEL.list[["CROP LVST ALLOCATION table"]] = copy(tmp2)

tmp3 = merge(
  COST_DATA_FOR_ALLOC,
  tmp2[,.(YEAR,NUTS0,ESC6,cost_category,alloc)],
  all.x=T,by=c("YEAR","NUTS0","ESC6","cost_category")
)

tmp3 = merge(
  tmp3,
  UNDER_GLASS,all.x=T,by=c("ID","YEAR")
)[is.na(TO.under_glass),TO.under_glass:=0]


tmp3 = merge(
  tmp3,
  IRRIGATED,all.x=T,by=c("ID","YEAR")
)[is.na(A.irrigated),A.irrigated:=0]


#farms that are both crop and livestock
tmp3[lsu>0 & uaa>0 & TO.crop!=0 & TO.lvst!=0,":="(value.lvst=value/(1+alloc),value.crop=value*alloc/(1+alloc))]  

#farms that are only crop
tmp3[lsu==0 & uaa>0 & TO.crop!=0 & TO.lvst==0,":="(value.lvst=0,value.crop=value)]

#farms that are only livestock
tmp3[lsu>0 & uaa==0 & TO.crop==0 & TO.lvst!=0,":="(value.lvst=value,value.crop=0)]  


#' Heating fuel cost (5030) 
#' If there is both crop+livestock and no Under_GLASS crop, we assign it to the livestock sector
tmp3[cost_category=="IHFULS_V" & TO.lvst>0 & TO.under_glass==0 & TO.crop>0,":="(value.lvst=value,value.crop=0)]


#' Water cost (5040) 
#' If there is both crop+livestock and no Irrigated crops, we assign it to the livestock sector
tmp3[cost_category=="IWATR_V" & TO.lvst>0 & A.irrigated==0 & TO.crop>0,":="(value.lvst=value,value.crop=0)]



#farms that have problems
tmp3[is.na(value.lvst) & TO.lvst>0 & TO.crop>0, ":="(value.lvst=value/(1+alloc),value.crop=value*alloc/(1+alloc))]

tmp3[is.na(value.lvst) & TO.lvst<0 & TO.crop>0, ":="(value.lvst=0,value.crop=value)]

tmp3[is.na(value.lvst) & TO.lvst>0 & TO.crop<0, ":="(value.lvst=value,value.crop=0)]

tmp3[is.na(value.lvst) & TO.lvst>0 & TO.crop==0, ":="(value.lvst=value,value.crop=0)]

tmp3[is.na(value.lvst) & TO.lvst==0 & TO.crop>0, ":="(value.lvst=0,value.crop=value)] 

tmp3[is.na(value.lvst) & TO.lvst==0 & lsu==0 & uaa>0, ":="(value.lvst=0,value.crop=value)] 

tmp3[is.na(value.lvst) & TO.crop==0 & uaa==0, ":="(value.lvst=value,value.crop=0)] 

tmp3[is.na(value.lvst) , ":="(value.lvst=value/(1+alloc),value.crop=value*alloc/(1+alloc))]  

tmp3[is.na(value.lvst) , ":="(value.lvst=0.5*value,value.crop=0.5*value)]    #alloc is undefined


#farms with alloc=inf (all goes to crop)
tmp3[is.infinite(alloc),":="(value.lvst=0,value.crop=value)]

#farms with alloc=0 (all goes to lvst)
tmp3[alloc==0,":="(value.lvst=value,value.crop=0)]

cat("\nNumber of farms without allocation: ", nrow(tmp3[is.na(value.lvst)]),"\n")



TABLE_H_med = rbindlist(use.names=T,list(
  
  tmp3[,.(ID,YEAR,cost_category,value,value.crop,value.lvst)],   #allocated
  
  TABLE_H[cost_category%in%CONFIG$costs_groups$costs_crop_spec,
          .(ID,YEAR,cost_category,value,value.crop=value,value.lvst=0)],
  
  TABLE_H[cost_category%in%CONFIG$costs_groups$costs_lvst_spec,
          .(ID,YEAR,cost_category,value,value.crop=0,value.lvst=value)],
  
  TABLE_H[!cost_category%in%c(CONFIG$costs_groups$costs_crop_spec,
                              CONFIG$costs_groups$costs_lvst_spec,
                              CONFIG$costs_groups$costs_to_allocate),
          .(ID,YEAR,cost_category,value,value.crop=0,value.lvst=0)]
  
))

#check that the original TABLE_H and the new one has the same number of row
message("\nOriginal TABLE_H nrow = ",nrow(TABLE_H))
message("\nTABLE_H_med nrow = ",nrow(TABLE_H_med),"\n")



## Analysis - Cost per hectare against benchmark -----
#'------------------------------------------------------------------------------


tmp1 =  rbindlist(use.names=T,list(
  
  
  #crop sector
  
  COST_DATA_FOR_ALLOC[ uaa>0 & TO.crop>0 & lsu==0 & TO.lvst==0,.(ID,cost_category,YEAR,sector="crop",method="BENCH",value=value/uaa)],
  
  merge(
    TABLE_H_med[cost_category%in%CONFIG$costs_to_allocate],
    TABLE_SE[,.(ID,YEAR,uaa=SE025)],
    all.x=T,by=c("ID","YEAR")
  )[ uaa>0 ,.(ID,cost_category,YEAR,sector="crop",method="MED",value=value.crop/uaa)],
  
  
  
  #animal sector
  
  COST_DATA_FOR_ALLOC[uaa==0 & TO.crop==0 & lsu>0 & TO.lvst>0,.(ID,cost_category,YEAR,sector="animal",method="BENCH",value=value/lsu)],
  
  merge(
    TABLE_H_med[cost_category%in%CONFIG$costs_to_allocate],
    TABLE_SE[,.(ID,YEAR,lsu=SE080)],
    all.x=T,by=c("ID","YEAR")
  )[ lsu>0 ,.(ID,cost_category,YEAR,sector="animal",method="MED",value=value.lvst/lsu)]
  
  
  
))

tmp1 = merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),"TABLE_H"))[,.(cost_category=common.name,cost_descr=factor(paste0("(",code,") ",description)))],
  all.x=T,by="cost_category"
)

tmp1[cost_category=="LABOR_VALUE",cost_descr:="The total of labour, including opportunity cost (euro); based on our own estimations"]


EXCEL.list[["CROP LVST ALLOCATION bench"]] = list()

EXCEL.list[["CROP LVST ALLOCATION bench"]][["Cost per unit compared to benchmark values (all quantiles)"]]= 
  
  melt(
    tmp1[,as.list(quantile(value,c(0.25,0.50,0.75))),by=.(YEAR,sector,method,cost_descr)],
    id.vars =c("YEAR","sector","cost_descr","method"),variable.name = "Q"
  )


EXCEL.list[["CROP LVST ALLOCATION bench"]][["Cost per unit compared to benchmark values (median)"]]= 
  
  dcast(
    tmp1[,as.list(quantile(value,c(0.50))),by=.(YEAR,sector,method,cost_descr)],
    YEAR+sector+cost_descr~method,value.var="50%"
  )







# Calculate priors ----
#'------------------------------------------------------------------------------



# [YIELD_QUANTILE] ----
#'------------------------------------------------------------------------------
#' The quantile of yields for each crop

tmp1 = merge(
  TABLE_I[,.(ID,YEAR,CROP,YIELD)],
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS2,ORGANIC)],
  all.x=T,by=c("ID","YEAR")
)


#Get yield quantiles for different cells
tmp2 = rbindlist(use.names=T,list(
  
  tmp1[,.(
    source="YEAR-NUTS0-NUTS2-ORGANIC",
    N=.N,
    YIELD.q33=quantile(YIELD,0.33),
    YIELD.q66=quantile(YIELD,0.66)
  ),by=.(YEAR,CROP,NUTS0,NUTS2,ORGANIC)],
  
  tmp1[,.(
    source="YEAR-NUTS0-ORGANIC",
    NUTS2=NA,
    N=.N,
    YIELD.q33=quantile(YIELD,0.33),
    YIELD.q66=quantile(YIELD,0.66)
  ),by=.(YEAR,CROP,NUTS0,ORGANIC)],
  
  tmp1[,.(
    source="NUTS0-ORGANIC",
    NUTS2=NA,
    YEAR=NA,
    N=.N,
    YIELD.q33=quantile(YIELD,0.33),
    YIELD.q66=quantile(YIELD,0.66)
  ),by=.(CROP,NUTS0,ORGANIC)],
  
  tmp1[,.(
    source="NUTS0",
    YEAR=NA,
    NUTS2=NA,
    ORGANIC=NA,
    N=.N,
    YIELD.q33=quantile(YIELD,0.33),
    YIELD.q66=quantile(YIELD,0.66)
  ),by=.(CROP,NUTS0)],
  
  
  tmp1[,.(
    source="EU",
    YEAR=NA,
    NUTS0=NA,
    NUTS2=NA,
    ORGANIC=NA,
    N=.N,
    YIELD.q33=quantile(YIELD,0.33),
    YIELD.q66=quantile(YIELD,0.66)
  ),by=.(CROP)]
  
))


#Keep the cell that has more than 30 farms and is as more detailed as possible 
YIELD_QUANTILE <- tmp2[N >= CONFIG$yield_cell_min_size]



EXCEL.list[["YIELD_QUANTILE"]] = list(
  
  "Distribution of number of farms per cell" = tmp2[,as.list(quantile(N)),by=source],
  
  "Distribution of number of farms per cropfor the case of NUTs0-ORGANIC cell" = tmp2[source=="NUTS0-ORGANIC",as.list(quantile(N)),by=CROP]
  
)



# [TABLE_I_WITH_QUANTILES] ----
#'------------------------------------------------------------------------------

tmp1 = merge(
  TABLE_I[,.(ID,YEAR,CROP,YIELD)],
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS2,ORGANIC)],
  all.x=T,by=c("ID","YEAR")
)


tmp2 = merge(
  tmp1,
  YIELD_QUANTILE[source=="YEAR-NUTS0-NUTS2-ORGANIC",.(YEAR,CROP,NUTS0,NUTS2,ORGANIC,N,YIELD.q33,YIELD.q66,source)],
  all.x=T,
  by=c("YEAR","CROP","NUTS0","NUTS2","ORGANIC")
)



tmp3 = rbindlist(use.names = T,list(
  
  tmp2[!is.na(N)],
  
  merge(
    tmp2[is.na(N),-c("N","YIELD.q33","YIELD.q66","source")],
    YIELD_QUANTILE[source=="YEAR-NUTS0-ORGANIC",.(YEAR,CROP,NUTS0,ORGANIC,N,YIELD.q33,YIELD.q66,source)],
    all.x=T,
    by=c("YEAR","CROP","NUTS0","ORGANIC")
  )
  
  
))


tmp4 = rbindlist(use.names = T,list(
  
  tmp3[!is.na(N)],
  
  merge(
    tmp3[is.na(N),-c("N","YIELD.q33","YIELD.q66","source")],
    YIELD_QUANTILE[source=="NUTS0-ORGANIC",.(CROP,NUTS0,ORGANIC,N,YIELD.q33,YIELD.q66,source)],
    all.x=T,
    by=c("CROP","NUTS0","ORGANIC")
  )
  
  
))



tmp5 = rbindlist(use.names = T,list(
  
  tmp4[!is.na(N)],
  
  merge(
    tmp4[is.na(N),-c("N","YIELD.q33","YIELD.q66","source")],
    YIELD_QUANTILE[source=="NUTS0",.(CROP,NUTS0,N,YIELD.q33,YIELD.q66,source)],
    all.x=T,
    by=c("CROP","NUTS0")
  )
  
  
))


tmp6 = rbindlist(use.names = T,list(
  
  tmp5[!is.na(N)],
  
  merge(
    tmp5[is.na(N),-c("N","YIELD.q33","YIELD.q66","source")],
    YIELD_QUANTILE[source=="EU",.(CROP,N,YIELD.q33,YIELD.q66,source)],
    all.x=T,
    by=c("CROP")
  )
  
  
))


EXCEL.list[["TABLE_I_WITH_QUANTILES"]] = list(
  "Source cell of the quantile information (number of observations)" = tmp6[,.N,by=source]
)


tmp6[,YIELD.q:=ifelse(YIELD<YIELD.q33,"Q0-Q33",ifelse(YIELD<=YIELD.q66,"Q33-Q66","Q66-Q100"))]


EXCEL.list[["TABLE_I_WITH_QUANTILES"]][["Number of observations according to the quantile they are"]] = 
  dcast(
    tmp6,
    CROP~YIELD.q,
    length
  )




TABLE_I_WITH_QUANTILES = merge(
  TABLE_I,
  tmp6[,.(ID,YEAR,CROP,YIELD.q)],
  all.x=T,
  by=c("ID","YEAR","CROP")
)


kable_print(
  caption = "CHECK: Number of NA Yield.q (should be zero)",
  TABLE_I_WITH_QUANTILES[is.na(YIELD.q)]
)




# [PRIOR_DATA_SOURCE] ----
#'------------------------------------------------------------------------------
#' The main data table we will use for the prior calculation

tmp1 = merge(
  
  dcast(
    TABLE_H_med[cost_category%in%c(CONFIG$costs_groups$costs_crop_spec,CONFIG$costs_groups$costs_to_allocate),
              .(ID,YEAR,cost_category,value.crop)],
    ID+YEAR~cost_category,
    value.var="value.crop", fill=0
  ),
  
  dcast(
    TABLE_I_WITH_QUANTILES[,.(ID,YEAR,CROP,TO)],
    ID+YEAR~CROP,
    value.var="TO", fill=0
  ),
  
 by=c("ID","YEAR") 
  
)


tmp1 = merge(
  tmp1,
  TABLE_AB[,.(ID,YEAR,NUTS0,ORGANIC,TF14)],
  all.x=T,by=c("ID","YEAR")
)


#Estimate priors based on nnls - "YEAR", "NUTS0", "TF14", "ORGANIC"

cost_cols <- c(CONFIG$costs_groups$costs_crop_spec,
               CONFIG$costs_groups$costs_to_allocate)

group_cols <- c("YEAR", "NUTS0", "TF14", "ORGANIC")

activity_cols <- setdiff(names(tmp1), c("ID", group_cols, cost_cols))


library(nnls)

res1 <- tmp1[
  ,
  {
    Y <- as.matrix(.SD[, activity_cols, with = FALSE])
    storage.mode(Y) <- "double"
    
    rbindlist(lapply(cost_cols, function(cost_var) {
      C <- .SD[[cost_var]]
      
      fit <- nnls(Y, C)
      
      data.table(
        cost_category = cost_var,
        CROP = activity_cols,
        coef = fit$x,
        N = .N
      )
    }))
  },
  by = .(YEAR, NUTS0, TF14, ORGANIC)
]



#Estimate priors based on nnls - "NUTS0", "TF14", "ORGANIC"

cost_cols <- c(CONFIG$costs_groups$costs_crop_spec,
               CONFIG$costs_groups$costs_to_allocate)

group_cols <- c("NUTS0", "TF14", "ORGANIC")

activity_cols <- setdiff(names(tmp1), c("ID","YEAR", group_cols, cost_cols))


res2 <- tmp1[
  ,
  {
    Y <- as.matrix(.SD[, activity_cols, with = FALSE])
    storage.mode(Y) <- "double"
    
    rbindlist(lapply(cost_cols, function(cost_var) {
      C <- .SD[[cost_var]]
      
      fit <- nnls(Y, C)
      
      data.table(
        cost_category = cost_var,
        CROP = activity_cols,
        coef = fit$x,
        N = .N
      )
    }))
  },
  by = .( NUTS0, TF14, ORGANIC)
]


#Estimate priors based on nnls - "NUTS0", "TF14"

cost_cols <- c(CONFIG$costs_groups$costs_crop_spec,
               CONFIG$costs_groups$costs_to_allocate)

group_cols <- c("NUTS0", "TF14")

activity_cols <- setdiff(names(tmp1), c("ID","YEAR","ORGANIC", group_cols, cost_cols))


library(nnls)

res3 <- tmp1[
  ,
  {
    Y <- as.matrix(.SD[, activity_cols, with = FALSE])
    storage.mode(Y) <- "double"
    
    rbindlist(lapply(cost_cols, function(cost_var) {
      C <- .SD[[cost_var]]
      
      fit <- nnls(Y, C)
      
      data.table(
        cost_category = cost_var,
        CROP = activity_cols,
        coef = fit$x,
        N = .N
      )
    }))
  },
  by = .( NUTS0, TF14)
]



PRIOR_DATA_SOURCE = merge(
  tmp1,
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS1,NUTS2,TF14,ORGANIC,ALTITUDE)],
  all.x=T,
  by=c("ID","YEAR")
)




# Prepare data for HPD of cost allocation ----
#'------------------------------------------------------------------------------








# Save data ----
#'------------------------------------------------------------------------------




saveRDS(TABLE_I.new,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_I.RDS"))


#table A+B
message("Copying table A+B ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_A.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_A.RDS")
)


#table C
message("Copying table C ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_C.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_C.RDS")
)


#table D
message("Copying table D ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_D.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_D.RDS")
)



#table SE
message("Copying table SE ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_SE.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_SE.RDS")
)


#table H
message("Copying table H ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_H.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_H.RDS")
) 



#table M
message("Copying table M ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_M.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_M.RDS")
) 





save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,"_report.xlsx"))

