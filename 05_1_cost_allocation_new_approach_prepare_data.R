#'------------------------------------------------------------------------------
#'
#' The purpose of this file is to allocate farm-level costs into the various cost categories
#' 
#' i activities, j costs, q yield quantiles
#' g group of activities (e.g cereals, cotton, oranges-lemons, etc ) that have similar cost structure
#' HPD:
#' 
#' priors:
#' - for each i, {share of total cost for activity i} -> {share of total output for activity i}  (it comes from the observed output values)
#' - for each j,jj, ratio of cost of i,j / cost of ii,j  (e.g. cost of fertilizers in trees is twice as the cost of fertilizers on arable land)
#'
#' Constraints:
#' - Farm level: for each j, {sum of all estimated costs over activities} = {observed cost}
#' - NUTS2 level: costs for specific i,j should be {lower,higher} than for the same i,j of different yield class
#'
#' Author: Dimitrios Kremmydas
#' Created: 26/April/2026
#'
#'------------------------------------------------------------------------------




#Setup ----
#'------------------------------------------------------------------------------


#Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)

options(width = 250,scipen = 999)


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
  load_folder =  "04_impute",

  #what is the directory to save the data from this step
  save_folder =  "05_cost_allocation",

  #The minimum observations to accept a cell for defining the yield quantiles
  yield_cell_min_size = 60,


  #Costs groups in relation to allocation to crop/livestock sector
  costs_groups = list(
    costs_crop_spec= c("IPROT_V","ICRPOTH_V","IFERT_V","ISED_V"),
    costs_lvst_spec = c("ILOTH_VET_V","ILVOTH_V","IVET_V","IPLTRFEDFPR_V","IPIGFEDFPR_V","ILVFEDFPR_V","IPLTRFEDPUR_V","IPIGFEDPUR_V","IGRFEDCRSPUR_V","IGRFEDCNCTRPUR_V"),
    costs_to_allocate = c("ICNTR_V","IFULS_V","IELE_V","IHFULS_V","IWATR_V","LABOR_VALUE")
  ),
  
  crops.no.cost = c( "CRG","CGRSXRG","CFLND" ),
  
  #Where to save the gdx file that contains the input data
  hpd_input_data_gdx = "hpd_input_data.new_approach.gdx",

  #Where to save a report file of this step
  report_file="_report.new_approach.xlsx",

  crop_categories = list(
  
        CEREAL = c(
          "CBRL", "CWHTC", "CWHTD", "CMZ", "COAT", "CCEROTH",
          "CRICE", "CRYE"
        ),
        
        FALLOW = c(
          "CFLND"
        ),
        
        INDUSTRIAL = c(
          "CMEDIC", "CCOTN", "CFLAX", "CFODRTBR", "CHEMP", "CHOP",
          "CLINSED", "CFIBOTH", "CCRPINDOTH", "CCRPOILOTH", "CRAPE",
          "CSOYA", "CSUGBT", "CSUGCN", "CSNFL", "CTOBAC"
        ),
        
        `FEEDS & GRASSLAND` = c(
          "CARALNDSED", "CFODMZ", "CLEG", "CARAOTH", "CFODOTH",
          "CGRSXRG", "CRG", "CGRSTMP"
        ),
        
        OTHER = c(
          "CPOT"
        ),
        
        PERMANENT = c(
          "CAPL", "CBERRY", "CCITRFRUT", "CFRUTTRPL", "CWINE",
          "CMUSH", "CNURS", "CNUT", "COLVOIL", "CFRUTTMP",
          "CCRPPERMOTH", "CPEACH", "CPEAR", "CRAISIN", "CGRPTAB",
          "COLV"
        ),
        
        PULSES = c(
          "CLNTL", "CCRPPROTOTH", "CPEA"
        ),
        
        `VEGETABLE AND FLOWERS` = c(
          "CFLWOUT", "CFLWUG", "CVEGMG", "CVEGOF", "CVEGUG"
        )
)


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


## Create directories ----
#'------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir,CONFIG$save_folder ), recursive = TRUE)





#Load data ----
#'------------------------------------------------------------------------------



## [TABLE_AB] ----
#'------------------------------------------------------------------------------

tmp1 = readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"table_AB.RDS"))[order(YEAR,decreasing = T)]

TABLE_AB = merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),"TF14")),
  by="TF14"
)



## [TABLE_I] ----
#'------------------------------------------------------------------------------

TABLE_I =   readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_I.RDS"))



## [TABLE_SE] ----
#'------------------------------------------------------------------------------

TABLE_SE =   readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_SE.RDS"))[,.(ID,YEAR,SE011,SE021,SE016,SE370,SE025,SE135,SE080,SE206)]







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
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS1,NUTS2,TF14,TF8)],
  by=c("ID","YEAR")
)

#merge the median for NUTS1-TF14-YEAR with original data
tmp2 = cascaded_aggregation(
  cascade_dt = tmp1,
  cascade_value_col = "wage",
  cascade_functions = "median",
  cascade_hierarchy = list(
    c("YEAR","NUTS0","NUTS1","TF14"),
    c("YEAR","NUTS0","TF14"),
    c("YEAR","NUTS0"),
    c("YEAR")
  )
)
setnames(tmp2,"median","wage.aggr")



#do the cascade; get the final table with wages
tmp3 = merge(
  tmp1,
  tmp2,
  c("YEAR","NUTS0","NUTS1","TF14"),
  all.x=T
)


tmp3[is.infinite(wage),wage:=NA]
tmp3[!is.na(wage),":="(source="own",wage.final=wage)]
tmp3[is.na(wage),":="(source=source_group,wage.final=wage.aggr)]

#correct cases where labour.paid==0 & wages.paid>0
## impute the hours of labour.paid
tmp3[labour.paid==0 & wages.paid>0,labour.paid:=wages.paid/wage.final]


WAGES = tmp3[,.(ID,YEAR,labor.all,labour.paid,labor.unpaid,wages.paid,wage.used=wage.final)]



## [TABLE_H] ----
#'------------------------------------------------------------------------------
#'Costs with all labour cost (including opportunity cost of labor)


tmp1 =   melt(
  readRDS(file.path(CONFIG$database_dir,CONFIG$load_folder,"/TABLE_H.RDS"))[,-c("SOURCE_FILE")],
  id.vars = c("ID","YEAR"),
  variable.name = "cost_category"
)

#add foreign+family labor cost
TABLE_H = rbindlist(use.names=T,list(

  tmp1,

  WAGES[,.(cost_category="WAGE_PER_HOUR",ID,YEAR,value=wage.used)],

  WAGES[,.(cost_category="LABOR_VALUE",ID,YEAR,value=labor.all*wage.used)]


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
  TABLE_AB[,.(ID,YEAR,NUTS0,TF3.text,ESC6=SIZ6,SYS02)],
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







# New approach ----
#'------------------------------------------------------------------------------

 ## [YIELD_QUANTILE] ----
 ------------------------------------------------------------------------------
#' The quantile of yields for each crop
 
 tmp1 = merge(
   TABLE_I[,.(ID,YEAR,CROP,YIELD)],
   TABLE_AB[,.(ID,YEAR,NUTS0,NUTS2,ORGANIC)],
   all.x=T,by=c("ID","YEAR")
 )
 
 
 YIELD_QUANTILE = cascaded_aggregation(
   cascade_dt = tmp1,
   cascade_functions = "quantile",
   cascade_value_col = "YIELD",
   cascade_threshold_N = 5,
   cascade_quantile_prob = c(0.33,0.66),
   cascade_hierarchy = list(
     c("YEAR","NUTS0","NUTS2","ORGANIC","CROP"),
     c("YEAR","NUTS0","ORGANIC","CROP"),
     c("NUTS0","ORGANIC","CROP"),
     c("NUTS0","CROP")
   ),
   verbose = T
 )
 
 EXCEL.list[["YIELD_QUANTILE"]] = list(
 
   "Distribution of number of farms per cell" = attr(YIELD_QUANTILE,"cascade_source_stats")
 
 )
 
 
 
 ## [TABLE_I_WITH_QUANTILES] ----
 ------------------------------------------------------------------------------
 
 tmp1 = merge(
   TABLE_I[,.(ID,YEAR,CROP,YIELD)],
   TABLE_AB[,.(ID,YEAR,NUTS0,NUTS2,ORGANIC)],
   all.x=T,by=c("ID","YEAR")
 )
 
 tmp2 = merge(
   tmp1,
   YIELD_QUANTILE,
   all.x=T,
   by=c("YEAR","CROP","NUTS0","NUTS2","ORGANIC")
 )
 
 tmp2[,YIELD.q:=ifelse(YIELD<q33,"Q0-Q33",ifelse(YIELD<=q66,"Q33-Q66","Q66-Q100"))]
 
 
 TABLE_I_WITH_QUANTILES = merge(
   TABLE_I,
   tmp2[,.(ID,YEAR,CROP,YIELD.q)],
   all.x=T,
   by=c("ID","YEAR","CROP")
 )
 
 
 kable_print(
   caption = "CHECK: Number of NA Yield.q (should be zero)",
   TABLE_I_WITH_QUANTILES[is.na(YIELD.q)]
 )



 ## [TO_RATIOS] ----
 ------------------------------------------------------------------------------
#' We calcualte the Total Output rations for crops

tmp1 = merge(
  TABLE_I_WITH_QUANTILES[!CROP%in%CONFIG$crops.no.cost],
  TABLE_AB[,.(ID,YEAR,NUTS0,NUTS2,ORGANIC)],
  all.x=T,by=c("ID","YEAR")
)
tmp1[,TO.ha:=TO/A]

#remove outliers in TO.ha. Trim the bottom 5% and the top5% of the distribution of TO.ha per crop and per country and per year
tmp1[,q005:=quantile(TO.ha,0.05,na.rm=T),by=.(YEAR,NUTS0,CROP,ORGANIC)]
tmp1[,q995:=quantile(TO.ha,0.95,na.rm=T),by=.(YEAR,NUTS0,CROP,ORGANIC)]

tmp2 = tmp1[TO.ha>q005 & TO.ha<q995]


TO_RATIO = tmp2[
  tmp2,
  on  = c("ID", "YEAR","NUTS0"),
  allow.cartesian = TRUE
][
  CROP < i.CROP & i.TO.ha != 0
][
  , .(ID, YEAR, NUTS0, CROP1=CROP,CROPQ1 = paste0(CROP,"_",YIELD.q), 
                       CROP2=i.CROP,CROPQ2 = paste0(i.CROP,"_",i.YIELD.q), 
      to.ha_ratio = TO.ha / i.TO.ha)
]




## [TO_RATIOS.median] ----
 ------------------------------------------------------------------------------
#' We calculate the means per country and year

tmp1 = TO_RATIO[,.(median=median(to.ha_ratio),N=.N),by=.(NUTS0,CROP1,CROPQ1,CROP2,CROPQ2)]

make_consistent_ratios_gm <- function(
    dt,
    group_cols = c("NUTS0"),
    item1_col = "CROPQ1",
    item2_col = "CROPQ2",
    ratio_col = "median",
    weight_col = "N",
    min_N = 1
) {
  
  dt <- copy(dt)
  
  # Keep only valid ratios
  dt <- dt[
    !is.na(get(ratio_col)) &
      is.finite(get(ratio_col)) &
      get(ratio_col) > 0 &
      get(weight_col) >= min_N
  ]
  
  # Create reciprocal ratios:
  # if CROPQ1 / CROPQ2 = r,
  # then CROPQ2 / CROPQ1 = 1/r
  ratio_long <- rbindlist(list(
    
    dt[, .(
      item_from = get(item1_col),
      item_to   = get(item2_col),
      ratio     = get(ratio_col),
      weight    = get(weight_col)
    ), by = group_cols],
    
    dt[, .(
      item_from = get(item2_col),
      item_to   = get(item1_col),
      ratio     = 1 / get(ratio_col),
      weight    = get(weight_col)
    ), by = group_cols]
    
  ))
  
  # Geometric mean score per item
  #
  # score_i = exp(mean(log(ratio_ij)))
  #
  # Weighted version:
  # score_i = exp(weighted.mean(log(ratio_ij), N))
  scores <- ratio_long[
    ,
    .(
      score = exp(weighted.mean(log(ratio), w = weight, na.rm = TRUE)),
      n_pairs = .N,
      total_N = sum(weight, na.rm = TRUE)
    ),
    by = c(group_cols, "item_from")
  ]
  
  setnames(scores, "item_from", "item")
  
  # Normalize scores within each group.
  # This does not change any ratio, but makes scores easier to read.
  scores[
    ,
    score.norm := score / exp(mean(log(score), na.rm = TRUE)),
    by = group_cols
  ]
  
  # Create all consistent pairwise ratios
  consistent <- scores[
    scores,
    on = group_cols,
    allow.cartesian = TRUE
  ][
    item < i.item
  ][
    ,
    .(
      CROPQ1_consistent = item,
      CROPQ2_consistent = i.item,
      ratio_consistent = score / i.score,
      score1 = score,
      score2 = i.score
    ),
    by = group_cols
  ]
  
  return(list(
    scores = scores[],
    consistent_ratios = consistent[]
  ))
}

tmp2 = make_consistent_ratios_gm(tmp1)

tmp3=tmp2$consistent_ratios

#split CROPQ1 and CROPQ2 into CROP and YIELD.q
tmp3[,c("CROP1","YIELD1.q"):=tstrsplit(CROPQ1_consistent,"_",fixed=T)]
tmp3[,c("CROP2","YIELD2.q"):=tstrsplit(CROPQ2_consistent,"_",fixed=T)]

#Now add the crop categories for both CROP1 and CROP2
tmp3 = merge(
  tmp3,
  ifmcapRtools::list_flat_to_DT(CONFIG$crop_categories,c("CROP","CROP_category")) ,
  by.x="CROP1",by.y="CROP",
  all.x=T
)
setnames(tmp3,"CROP_category","CROP1_category")

tmp3 = merge(
  tmp3,
  ifmcapRtools::list_flat_to_DT(CONFIG$crop_categories,c("CROP","CROP_category")) ,
  by.x="CROP2",by.y="CROP",
  all.x=T
)
setnames(tmp3,"CROP_category","CROP2_category")


TO_RATIOS.median = tmp3[,.(NUTS0,CROP1,CRROPQ1=CROPQ1_consistent,CROP1_category,YIELD1.q,
                          CROP2,CROPQ2=CROPQ2_consistent,CROP2_category,YIELD2.q,
                          ratio_consistent,CROP1_category,CROP2_category)]


TO_RATIO.cat[NUTS0=="EL" & CROP1=="CBRL" & CROP2_category=="CEREAL",as.list(quantile(to.ha_ratio)),by=.(CROP1,CROP2)]  

TO_RATIO.cat[NUTS0=="EL" & CROP1=="CBRL" & CROP2_category=="CEREAL",.(N=.N),by=.(CROPQ1  ,CROPQ2)][,quantile(N,seq(0,1,0.1))] 


#for EL and all years use ggplot to make boxplot for the rations of all crops.
ggplot(merge(
  TO_RATIO[NUTS0=="EL"],
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data,"dictionary.xlsx"),"CROP"))[,.(CROP=common.name,CROP1=code,CROP2)],
), aes(x=CROP1, y=to.ha_ratio)) +
  geom_boxplot() +
  theme_bw() +
  labs(title="Distribution of TO/ha ratios for EL", x="Crop", y="TO/ha ratio")

#For EL show the 1uant

EXCEL.list[["TO_RATIO"]] = list(
  "Quantiles of ratios of crop yields" = TO_RATIO[,.(mean=mean(to.ha_ratio),sd=sd(to.ha_ratio),N=.N),by=.(CROP1,CROP2)]
)






# Save data ----
#'------------------------------------------------------------------------------

save_to_gdx(GDX.list,file.path(CONFIG$database_dir,CONFIG$save_folder,CONFIG$hpd_input_data_gdx))

save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,"_report.xlsx"))

