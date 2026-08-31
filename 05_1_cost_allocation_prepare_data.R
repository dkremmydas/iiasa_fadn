#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to allocate farm-level costs into the various cost categories
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 15/April/2026
#'
#' ------------------------------------------------------------------------------


# Setup ----
#' ------------------------------------------------------------------------------


# Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)




# Add data to save to the debug excel here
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
EXCEL.list <- list()

GDX.list <- list()


## ..[CONFIG] Any other script configuration not in parameters ----

CONFIG <- list(
  # Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  # what is the directory to load the data
  load_folder = "04_impute",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation",

  # Where the external data is
  external_data_dir = Sys.getenv("EXTERNAL_DATA_DIR", "external_data"),

  # The minimum observations to accept a cell for defining the yield quantiles
  yield_cell_min_size = 60,

  # Whether the labour will include the opportunity cost of labour (based on our own estimations) or only the paid labour (based on FADN data) or none (in this case, we will not include any labor cost in the allocation and we will not add the wage as a separate cost category)
  labour_type = "paid_labor", # options: "opportunity_cost" or "paid_labor" or "none"


  # Costs groups in relation to allocation to crop/livestock sector
  costs_groups = list(
    costs_crop_spec = c("IPROT_V", "ICRPOTH_V", "IFERT_V", "ISED_V"),
    costs_lvst_spec = c("ILOTH_VET_V", "ILVOTH_V", "IVET_V", "IPLTRFEDFPR_V", "IPIGFEDFPR_V", "ILVFEDFPR_V", "IPLTRFEDPUR_V", "IPIGFEDPUR_V", "IGRFEDCRSPUR_V", "IGRFEDCNCTRPUR_V"),
    costs_to_allocate = c("ICNTR_V", "IFULS_V", "IELE_V", "IHFULS_V", "IWATR_V", "LABOR_VALUE"),
    overheads = c("IINSOTH_V", "IINT_V", "IOTHINS_AGR_V", "IOVHSOTH_V", "ITAX_V", "IUPKPLND_V", "IUPKP_V")
  ),  #we do not use: "ILNDRNT_V", "ILNDTAX_V", "INUSE_Q", "IKUSE_Q", , "IOGAOTH_V", "IPUSE_Q", "IWGSS_V", "WAGE_PER_HOUR", "IRNT_V"

  #The farm types to include on the estimations
  tf14.to.include = c(15,16),

  # Each cost corresponds to some crops. For example seeds correspond to all crops except permanent crops
  costs_to_crops = list(
    "ICNTR_V" = c(
      "CAPL", "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "IELE_V" = c(
      "CAPL",  "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "IFULS_V" = c(
      "CAPL",  "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "LABOR_VALUE" = c(
      "CAPL", "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "ICRPOTH_V" = c(
      "CAPL",  "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "IFERT_V" = c(
      "CAPL", "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "IPROT_V" = c(
      "CAPL", "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "IWATR_V" = c(
      "CAPL",  "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "ISED_V" = c(
      "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "COAT", "CPEA", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CRICE",
      "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    #       "CNUT",,"CCITRFRUT","CFRUTTRPL"
    #       "CAPL","CBERRY","CNURS","CPEACH","CPEAR","CWINE","CGRPTAB",
    #        "COLV","COLVOIL",
    "IHFULS_V" = c(
      "CAPL",  "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", 
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG"
    ), # remove "CGRSTMP","CFLND","CRG","CGRSXRG","CARALNDSED","CARAOTH"
    "VALUE_ADDED" = c(
      "CAPL", "CARALNDSED", "CARAOTH", "CBERRY", "CBRL", "CCEROTH", "CCRPOILOTH", "CFLAX", "CFLWOUT", "CFODMZ", "CFODOTH", "CFODRTBR", "CGRSTMP",
      "CHEMP", "CLEG", "CMEDIC", "CMZ", "CNURS", "COAT", "CPEA", "CPEACH", "CPEAR", "CPOT", "CRAPE", "CRYE", "CSNFL", "CSOYA", "CSUGBT", "CVEGMG", "CVEGOF", "CWHTC",
      "CWHTD", "CWINE", "CCRPINDOTH", "CCRPPROTOTH", "CFLWUG", "CGRPTAB", "CHOP", "CMUSH", "CTOBAC", "CCOTN", "CLINSED", "CLNTL", "CNUT", "CRICE", "CCITRFRUT", "CFRUTTRPL",
      "COLV", "COLVOIL", "CRAISIN", "CFIBOTH", "CSUGCN", "CVEGUG", "CFLND", "CRG", "CGRSXRG"
    ) # all activities
  ),

  # The years we are going to make input allocation estimations
  years = list(
    "2020" = c(2020),
    "2014-2020" = c(2014:2020)
  ),

  # Where to save the gdx file that contains the input data
  hpd_input_data_gdx = "hpd_input_data.gdx",

  # Where to save a report file of this step
  report_file = "_report.xlsx"
)

CONFIG = ifmcapRtools::resolve_config(CONFIG,env_vars=list(database_dir="IIASA_FADN_DATABASE_DIR"))

print(CONFIG)




## Create directories ----
#' ------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "hpd"), recursive = TRUE)
dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "validation","maps"), recursive = TRUE)


# Load data ----
#' ------------------------------------------------------------------------------


## [TABLE_AB] ----
#' ------------------------------------------------------------------------------

tmp1 <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "table_AB.RDS"))[order(YEAR, decreasing = T)]

TABLE_AB <- list()

for (y in names(CONFIG$years)) {
  TABLE_AB <- rbindlist(use.names = T, list(
    TABLE_AB,
    tmp1[YEAR %in% CONFIG$years[[y]]][, .(
      YEAR = y, NUTS0 = head(NUTS0, 1), NUTS2 = head(NUTS2, 1), NUTS1 = head(NUTS1, 1),
      TF14 = head(TF14, 1), TF8 = head(TF8, 1), SIZ6 = head(SIZ6, 1), SIZC = head(SIZC, 1),
      ORGANIC = head(ORGANIC, 1), SYS02 = head(SYS02, 1)
    ), by = ID]
  ))
}

TABLE_AB <- merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), sheet = "ESC"))[, .(SIZC = ESC, ESC6.text = factor(ESC6.text))],
  all.x = T, by = "SIZC"
)

TABLE_AB <- merge(
  TABLE_AB,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), sheet = "TF14"))[, .(TF14, TF3.text = factor(TF3.text))],
  all.x = T, by = "TF14"
)


## [TABLE_I] ----
#' ------------------------------------------------------------------------------

tmp1 <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_I.RDS"))


TABLE_I <- list()

for (y in names(CONFIG$years)) {
  TABLE_I <- rbindlist(use.names = T, list(
    TABLE_I,
    tmp1[YEAR %in% CONFIG$years[[y]]][, .(
      YEAR = y, A = mean(A), TA = mean(TA), IRA = mean(IRA), PRQ = mean(PRQ),
      SQ = mean(SQ), SV = mean(SV), OV = mean(OV), CV = mean(CV),
      FUV = mean(FUV), FCV = mean(FCV), TO = mean(TO), YIELD = mean(YIELD),
      PRICE = mean(PRICE)
    ), by = .(ID, CROP)]
  ))
}


## [TABLE_SE] ----
#' ------------------------------------------------------------------------------

tmp1 <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_SE.RDS"))[, .(ID, YEAR, SE011, SE021, SE016, SE370, SE025, SE135, SE080, SE206)]


TABLE_SE <- list()

for (y in names(CONFIG$years)) {
  TABLE_SE <- rbindlist(use.names = T, list(
    TABLE_SE,
    tmp1[YEAR %in% CONFIG$years[[y]]][, .(
      YEAR = y, SE011 = mean(SE011), SE021 = mean(SE021), SE016 = mean(SE016), SE370 = mean(SE370),
      SE025 = mean(SE025), SE135 = mean(SE135), SE080 = mean(SE080), SE206 = mean(SE206)
    ), by = ID]
  ))
}


## [WAGES] Wages ----
#' ------------------------------------------------------------------------------
# SE011	Labour input	in hours
# SE015	Unpaid labour input	in AWU
# SE016	Unpaid labour input	in hours
# SE020	Paid labour input	in AWU
# SE021	Paid labour Input	in hours
#

tmp1 <- merge(
  TABLE_SE[, .(ID, YEAR, labor.all = SE011, labour.paid = SE021, labor.unpaid = SE016, wages.paid = SE370, wage = SE370 / SE021)],
  TABLE_AB[, .(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14, TF8)],
  by = c("ID", "YEAR")
)

# merge the median for NUTS1-TF14-YEAR with original data
tmp2 <- cascaded_aggregation(
  cascade_dt = tmp1,
  cascade_value_col = "wage",
  cascade_functions = "median",
  cascade_hierarchy = list(
    c("YEAR", "NUTS0", "NUTS1", "TF14"),
    c("YEAR", "NUTS0", "TF14"),
    c("YEAR", "NUTS0"),
    c("YEAR")
  )
)
setnames(tmp2, "median", "wage.aggr")


# do the cascade; get the final table with wages
tmp3 <- merge(
  tmp1,
  tmp2,
  c("YEAR", "NUTS0", "NUTS1", "TF14"),
  all.x = T
)


tmp3[is.infinite(wage), wage := NA]
tmp3[!is.na(wage), ":="(source = "own", wage.final = wage)]
tmp3[is.na(wage), ":="(source = source_group, wage.final = wage.aggr)]

# correct cases where labour.paid==0 & wages.paid>0
## impute the hours of labour.paid
tmp3[labour.paid == 0 & wages.paid > 0, labour.paid := wages.paid / wage.final]


WAGES <- tmp3[, .(ID, YEAR, labor.all, labour.paid, labor.unpaid, wages.paid, wage.used = wage.final)]


## [TABLE_H] ----
#' ------------------------------------------------------------------------------
#' Costs with all labour cost (including opportunity cost of labor)


tmp1 <- melt(
  readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "/TABLE_H.RDS"))[, -c("SOURCE_FILE")],
  id.vars = c("ID", "YEAR"),
  variable.name = "cost_category"
)


tmp2 <- list()

for (y in names(CONFIG$years)) {
  tmp2 <- rbindlist(use.names = T, list(
    tmp2,
    tmp1[YEAR %in% CONFIG$years[[y]]][, .(YEAR = y, value = mean(value)), by = .(ID, cost_category)]
  ))
}


tmp3 <- melt(
  dcast(tmp2, ID + YEAR ~ cost_category),
  id.vars = c("ID", "YEAR"),
  variable.name = "cost_category"
)[value > 0]

tmp4 <- merge(
  tmp3,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), "TABLE_H"))[, .(cost_category = common.name, cost_descr = factor(paste0("(", code, ") ", description)))],
  all.x = T, by = "cost_category"
)


# add foreign+family labor cost depending on the configuration;
# if opportunity cost, we add the total labour (paid+unpaid) multiplied by the wage;
# if paid labor, we add only the paid labor multiplied by the wage.
# We also add the wage per hour as a separate cost category in both cases, as it is used for the allocation of other costs and it is interesting to see its distribution across farms and countries.
if (CONFIG$labour_type == "opportunity_cost") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp4,
    WAGES[, .(cost_category = "WAGE_PER_HOUR", ID, YEAR, value = wage.used, cost_descr = "The wage (euro per hour); based on our own estimations")],
    WAGES[, .(cost_category = "LABOR_VALUE", ID, YEAR, value = labor.all * wage.used, cost_descr = "The total of labour, including opportunity cost (euro); based on our own estimations")]
  ))
} else if (CONFIG$labour_type == "paid_labor") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp4,
    WAGES[, .(cost_category = "WAGE_PER_HOUR", ID, YEAR, value = ifelse(labour.paid > 0, wages.paid / labour.paid, NA), cost_descr = "The wage (euro per hour); based on FADN data")],
    WAGES[, .(cost_category = "LABOR_VALUE", ID, YEAR, value = wages.paid, cost_descr = "The total of labour, only paid (euro); based on TABLE H data from FADN")]
  ))
} else if (CONFIG$labour_type == "none") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp4
  ))
} else {
  stop("Invalid labour_type in CONFIG. Please choose one of 'opportunity_cost', 'paid_labor', or 'none'.")
}


## [UNDER_GLASS] Farms with crops under glass ----
#' ------------------------------------------------------------------------------

UNDER_GLASS <- TABLE_I[CROP %in% c("CFLWUG", "CVEGUG"), .(TO.under_glass = sum(TO)), by = .(ID, YEAR)]


### ..[IRRIGATED] Farms with irrigated crops ----
#' ------------------------------------------------------------------------------

IRRIGATED <- TABLE_I[, .(A.irrigated = sum(IRA)), by = .(ID, YEAR)]


# Split costs between crop and livestock sectors ----
#' ------------------------------------------------------------------------------
#' Take the ratio of the sum of the costs of each overhead category between the crop and the animal sector and use them as allocation key (per NUTS0 and ECS). We term this approach as MED.
#'
#' In both cases, if a farm has only crop or only animals, all costs are allocated to the corresponding category


## [COST_DATA_FOR_ALLOC] The cost data ----
#' ------------------------------------------------------------------------------

tmp1 <- merge(
  TABLE_H[cost_category %in% CONFIG$costs_groups$costs_to_allocate],
  TABLE_AB[, .(ID, YEAR, NUTS0, TF14, ESC6 = SIZ6, SYS02)],
  by = c("ID", "YEAR")
)

COST_DATA_FOR_ALLOC <- merge(
  tmp1,
  TABLE_SE[, .(ID, YEAR, uaa = SE025, TO.crop = SE135, lsu = SE080, TO.lvst = SE206)],
  all.x = T, by = c("ID", "YEAR")
)


## [TABLE_H_med] The allocation based n MED approach  ----
#' ------------------------------------------------------------------------------
#' ratios of the sum of costs between TF14 related to crop sector versus the ones related to animals
#'
#' x+y=value
#' x/y = ratio
#' ... y = value/(1+ratio)
#' ... x = value-y


tmp1 <- merge(
  TABLE_H[cost_category %in% CONFIG$costs_groups$costs_to_allocate],
  TABLE_AB[, .(ID, YEAR, NUTS0, TF3.text, ESC6 = SIZ6, SYS02)],
  by = c("ID", "YEAR")
)

tmp2 <- dcast(
  tmp1[, .(value = sum(value * SYS02)), by = .(TF3.text, ESC6, NUTS0, YEAR, cost_category)],
  YEAR + ESC6 + NUTS0 + cost_category ~ TF3.text,
  fill = 0
)[, alloc := `Crop sector` / `Animal sector`]


EXCEL.list[["CROP LVST ALLOCATION table"]] <- copy(tmp2)

tmp3 <- merge(
  COST_DATA_FOR_ALLOC,
  tmp2[, .(YEAR, NUTS0, ESC6, cost_category, alloc)],
  all.x = T, by = c("YEAR", "NUTS0", "ESC6", "cost_category")
)

tmp3 <- merge(
  tmp3,
  UNDER_GLASS,
  all.x = T, by = c("ID", "YEAR")
)[is.na(TO.under_glass), TO.under_glass := 0]


tmp3 <- merge(
  tmp3,
  IRRIGATED,
  all.x = T, by = c("ID", "YEAR")
)[is.na(A.irrigated), A.irrigated := 0]


# farms that are both crop and livestock
tmp3[lsu > 0 & uaa > 0 & TO.crop != 0 & TO.lvst != 0, ":="(value.lvst = value / (1 + alloc), value.crop = value * alloc / (1 + alloc))]

# farms that are only crop
tmp3[lsu == 0 & uaa > 0 & TO.crop != 0 & TO.lvst == 0, ":="(value.lvst = 0, value.crop = value)]

# farms that are only livestock
tmp3[lsu > 0 & uaa == 0 & TO.crop == 0 & TO.lvst != 0, ":="(value.lvst = value, value.crop = 0)]


#' Heating fuel cost (5030)
#' If there is both crop+livestock and no Under_GLASS crop, we assign it to the livestock sector
tmp3[cost_category == "IHFULS_V" & TO.lvst > 0 & TO.under_glass == 0 & TO.crop > 0, ":="(value.lvst = value, value.crop = 0)]


#' Water cost (5040)
#' If there is both crop+livestock and no Irrigated crops, we assign it to the livestock sector
tmp3[cost_category == "IWATR_V" & TO.lvst > 0 & A.irrigated == 0 & TO.crop > 0, ":="(value.lvst = value, value.crop = 0)]


# farms that have problems
tmp3[is.na(value.lvst) & TO.lvst > 0 & TO.crop > 0, ":="(value.lvst = value / (1 + alloc), value.crop = value * alloc / (1 + alloc))]

tmp3[is.na(value.lvst) & TO.lvst < 0 & TO.crop > 0, ":="(value.lvst = 0, value.crop = value)]

tmp3[is.na(value.lvst) & TO.lvst > 0 & TO.crop < 0, ":="(value.lvst = value, value.crop = 0)]

tmp3[is.na(value.lvst) & TO.lvst > 0 & TO.crop == 0, ":="(value.lvst = value, value.crop = 0)]

tmp3[is.na(value.lvst) & TO.lvst == 0 & TO.crop > 0, ":="(value.lvst = 0, value.crop = value)]

tmp3[is.na(value.lvst) & TO.lvst == 0 & lsu == 0 & uaa > 0, ":="(value.lvst = 0, value.crop = value)]

tmp3[is.na(value.lvst) & TO.crop == 0 & uaa == 0, ":="(value.lvst = value, value.crop = 0)]

tmp3[is.na(value.lvst), ":="(value.lvst = value / (1 + alloc), value.crop = value * alloc / (1 + alloc))]

tmp3[is.na(value.lvst), ":="(value.lvst = 0.5 * value, value.crop = 0.5 * value)] # alloc is undefined


# farms with alloc=inf (all goes to crop)
tmp3[is.infinite(alloc), ":="(value.lvst = 0, value.crop = value)]

# farms with alloc=0 (all goes to lvst)
tmp3[alloc == 0, ":="(value.lvst = value, value.crop = 0)]

cat("\nNumber of farms without allocation: ", nrow(tmp3[is.na(value.lvst)]), "\n")


TABLE_H_med <- rbindlist(use.names = T, list(
  tmp3[, .(ID, YEAR, cost_category, value, value.crop, value.lvst)], # allocated

  TABLE_H[
    cost_category %in% CONFIG$costs_groups$costs_crop_spec,
    .(ID, YEAR, cost_category, value, value.crop = value, value.lvst = 0)
  ],
  TABLE_H[
    cost_category %in% CONFIG$costs_groups$costs_lvst_spec,
    .(ID, YEAR, cost_category, value, value.crop = 0, value.lvst = value)
  ],
  TABLE_H[
    !cost_category %in% c(
      CONFIG$costs_groups$costs_crop_spec,
      CONFIG$costs_groups$costs_lvst_spec,
      CONFIG$costs_groups$costs_to_allocate
    ),
    .(ID, YEAR, cost_category, value, value.crop = 0, value.lvst = 0)
  ]
))

# check that the original TABLE_H and the new one has the same number of row
message("\nOriginal TABLE_H nrow = ", nrow(TABLE_H))
message("\nTABLE_H_med nrow = ", nrow(TABLE_H_med), "\n")


## Analysis - Cost per hectare against benchmark -----
#' ------------------------------------------------------------------------------


tmp1 <- rbindlist(use.names = T, list(
  # crop sector

  COST_DATA_FOR_ALLOC[uaa > 0 & TO.crop > 0 & lsu == 0 & TO.lvst == 0, .(ID, cost_category, YEAR, sector = "crop", method = "BENCH", value = value / uaa)],
  merge(
    TABLE_H_med[cost_category %in% CONFIG$costs_to_allocate],
    TABLE_SE[, .(ID, YEAR, uaa = SE025)],
    all.x = T, by = c("ID", "YEAR")
  )[uaa > 0, .(ID, cost_category, YEAR, sector = "crop", method = "MED", value = value.crop / uaa)],


  # animal sector

  COST_DATA_FOR_ALLOC[uaa == 0 & TO.crop == 0 & lsu > 0 & TO.lvst > 0, .(ID, cost_category, YEAR, sector = "animal", method = "BENCH", value = value / lsu)],
  merge(
    TABLE_H_med[cost_category %in% CONFIG$costs_to_allocate],
    TABLE_SE[, .(ID, YEAR, lsu = SE080)],
    all.x = T, by = c("ID", "YEAR")
  )[lsu > 0, .(ID, cost_category, YEAR, sector = "animal", method = "MED", value = value.lvst / lsu)]
))

tmp1 <- merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "dictionary.xlsx"), "TABLE_H"))[, .(cost_category = common.name, cost_descr = factor(paste0("(", code, ") ", description)))],
  all.x = T, by = "cost_category"
)

tmp1[cost_category == "LABOR_VALUE", cost_descr := "The total of labour, including opportunity cost (euro); based on our own estimations"]


EXCEL.list[["CROP LVST ALLOCATION bench"]] <- list()

EXCEL.list[["CROP LVST ALLOCATION bench"]][["Cost per unit compared to benchmark values (all quantiles)"]] <-
  melt(
    tmp1[, as.list(quantile(value, c(0.25, 0.50, 0.75))), by = .(YEAR, sector, method, cost_descr)],
    id.vars = c("YEAR", "sector", "cost_descr", "method"), variable.name = "Q"
  )


EXCEL.list[["CROP LVST ALLOCATION bench"]][["Cost per unit compared to benchmark values (median)"]] <-
  dcast(
    tmp1[, as.list(quantile(value, c(0.50))), by = .(YEAR, sector, method, cost_descr)],
    YEAR + sector + cost_descr ~ method,
    value.var = "50%"
  )


# IFMCAP approach ----
#' ------------------------------------------------------------------------------


## Prepare data  ----
#' ------------------------------------------------------------------------------


### [FARM_COSTS] ----
### [FARMS_VALUE_ADDED_NEGATIVE] ----
#' ------------------------------------------------------------------------------
#' Farm COSTS
#' We will also add VALUE_ADDED here as an artificial input_Category

# tmp1 <- TABLE_H_med[
#   cost_category %in% c(CONFIG$costs_groups$costs_crop_spec, CONFIG$costs_groups$costs_to_allocate),
#   .(ID, YEAR, cost_category, cost = value.crop)
# ]
# We will use the TABLE_H with all costs, as we observe that the VALUE_ADDED was too high when using the subset of costs.
tmp1 <- TABLE_H[
  !cost_category %in% c(
    "WAGE_PER_HOUR", "IWGSS_V", "INUSE_Q", "IKUSE_Q", "ISEDFPR_V", "ISEDPUR_V",
    "IOGAOTH_V", "IMEATPRS_V", "IGOATDAIRPRS_V", "ISHEPDAIRPRS_V", "IBUFDAIRPRS_V", "ICOWDAIRPRS_V", "ICRP_V",
    "IFRST_V", "ILNDTAX_V", "ITAX_V"
  ),
  .(ID, YEAR, cost_category, cost = value)
]


# Find value added
tmp2 <- merge(
  tmp1[, .(TC = sum(cost)), by = .(YEAR, ID)],
  TABLE_I[, .(TO = sum(TO)), by = .(YEAR, ID)],
  by = c("ID", "YEAR")
)[, VALUE_ADDED := TO - TC]

FARMS_VALUE_ADDED_NEGATIVE <- tmp2[VALUE_ADDED < 0, .(ID, YEAR)]


tmp3 <- rbindlist(use.names = T, list(
  anti_join_dt(tmp1, FARMS_VALUE_ADDED_NEGATIVE),
  anti_join_dt(
    tmp2[, .(ID, YEAR, cost_category = "VALUE_ADDED", cost = VALUE_ADDED)],
    FARMS_VALUE_ADDED_NEGATIVE
  )
))

 FARM_COSTS = merge(
  tmp3, 
  TABLE_AB[TF14%in%CONFIG$tf14.to.include,.(ID)]
)


# Statistics on how many farms have a negative value added, for the whole of Europe and per NUTS0
EXCEL.list[["FARMS_VALUE_ADDED_NEGATIVE"]] <- list(
  "EU summary" = merge(
  tmp2[, .(ID, YEAR, VALUE_ADDED)],
  TABLE_AB[, .(ID, YEAR, NUTS0)],
  by = c("ID", "YEAR")
)[, .(
    N.farms = .N,
    N.negative = sum(VALUE_ADDED < 0),
    share.negative = sum(VALUE_ADDED < 0) / .N
  ), by = YEAR],

  "By NUTS0" = merge(
  tmp2[, .(ID, YEAR, VALUE_ADDED)],
  TABLE_AB[, .(ID, YEAR, NUTS0)],
  by = c("ID", "YEAR")
)[, .(
    N.farms = .N,
    N.negative = sum(VALUE_ADDED < 0),
    share.negative = sum(VALUE_ADDED < 0) / .N
  ), by = .(YEAR, NUTS0)][order(YEAR, -share.negative)],

  "By TF14" = merge(
  tmp2[, .(ID, YEAR, VALUE_ADDED)],
  TABLE_AB[, .(ID, YEAR, TF14)],
  by = c("ID", "YEAR")
)[, .(
    N.farms = .N,
    N.negative = sum(VALUE_ADDED < 0),
    share.negative = sum(VALUE_ADDED < 0) / .N
  ), by = .(YEAR, TF14)][order(TF14, -share.negative)]
)





### [FARM_ΤΟ] ----
#' ------------------------------------------------------------------------------
#' Farm TO depends on the cost category we are referring
#'

tmp1 <- list()

for (cost in unique(FARM_COSTS$cost_category)) {
  tmp1[[cost]] <- TABLE_I[CROP %in% CONFIG$costs_to_crops[[cost]], .(TO = sum(TO)), by = .(ID, YEAR)][, cost_category := cost]
}

FARM_TO <- merge(
  rbindlist(tmp1), 
  TABLE_AB[TF14%in%CONFIG$tf14.to.include,.(ID)]
)




### [RHO_DATA] ----
#' ------------------------------------------------------------------------------
#' The rho = [cost per category] / [total output of relevant production]
#'

#Although the FARM_COSTS contain all cost vategory, we wil calculate the RHO only for the cost categoies we find relevant.

RHO_DATA <- merge(
  FARM_COSTS[cost_category %in% c(CONFIG$costs_groups$costs_crop_spec, CONFIG$costs_groups$costs_to_allocate,"VALUE_ADDED")],
  anti_join_dt(FARM_TO, FARMS_VALUE_ADDED_NEGATIVE),
  by = c("ID", "YEAR", "cost_category")
)

RHO_DATA[, cost.perc := cost / TO]



### [THETA_PRIOR] The prior input output coefficient ----
#' ------------------------------------------------------------------------------
#' The main data table we will use for the prior calculation


tmp2 <- merge(
  RHO_DATA,
  TABLE_AB[TF14%in%CONFIG$tf14.to.include,.(ID, YEAR, NUTS0, NUTS2, TF14, ORGANIC, w = SYS02)],
  all.x = T, by = c("ID", "YEAR")
)


# Bring together the crops
tmp3 <- merge(
  anti_join_dt(TABLE_I[, .(ID, YEAR, CROP)], FARMS_VALUE_ADDED_NEGATIVE),
  tmp2[, .(ID, YEAR, cost_category, cost.perc, NUTS0, NUTS2, TF14, w)],
  by = c("ID", "YEAR"),
  allow.cartesian = T
)

#Remove crops that are not relevant to the costs
tmp4 = merge(
  tmp3,
  list_flat_to_DT(CONFIG$costs_to_crops,c("CROP","cost_category")),
  by=c("CROP","cost_category")
)



# Compute the weighted average theta coefficient
# Cascade: first YEAR-NUTS2-TF14-ORGANIC; if num of obs < 5, NUTS2-TF14; if num of obs <5, NUTS0 - TF14

THETA_PRIOR <- cascaded_aggregation(
  cascade_dt = tmp4,
  cascade_value_col = "cost.perc",
  cascade_function = "weighted.mean",
  cascade_weight_col = "w",
  cascade_threshold_N = 3,
  cascade_hierarchy = list(
    c("YEAR", "NUTS0", "NUTS2", "TF14", "CROP", "cost_category"),
    c("YEAR", "NUTS0", "TF14", "CROP", "cost_category"),
    c("YEAR", "NUTS0", "CROP", "cost_category"),
    c("NUTS0", "CROP", "cost_category")
  ),
  verbose = T
)


#' Summary statistics on the estimated theta priors: their distribution (overall,
#' by cost category, by cost category+crop), the sample size (N) backing each
#' estimate, and how much the cascade had to fall back to broader groups
#' (NUTS2/TF14 -> TF14 -> nothing -> NUTS0 only) to reach cascade_threshold_N.
EXCEL.list[["THETA_PRIOR"]] <- list(

  "Overall distribution" = THETA_PRIOR[, as.list(c(
  N.priors = .N,
  mean = mean(weighted.mean, na.rm = T),
  sd = sd(weighted.mean, na.rm = T),
  quantile(weighted.mean, c(0, 0.25, 0.5, 0.75, 1), na.rm = T, names = T)
))],

  "By cost category" = THETA_PRIOR[, as.list(c(
  N.priors = .N,
  mean = mean(weighted.mean, na.rm = T),
  sd = sd(weighted.mean, na.rm = T),
  quantile(weighted.mean, c(0, 0.25, 0.5, 0.75, 1), na.rm = T, names = T)
)), by = cost_category],

  "By cost category and crop" = THETA_PRIOR[, as.list(c(
  N.priors = .N,
  mean = mean(weighted.mean, na.rm = T),
  sd = sd(weighted.mean, na.rm = T),
  quantile(weighted.mean, c(0, 0.25, 0.5, 0.75, 1), na.rm = T, names = T)
)), by = .(cost_category, CROP)],

  "N observations per prior" = THETA_PRIOR[, .(
  N.priors = .N,
  N.obs.min = as.double(min(N)), N.obs.q25 = quantile(N, 0.25), N.obs.median = as.double(median(N)),
  N.obs.mean = mean(N), N.obs.q75 = quantile(N, 0.75), N.obs.max = as.double(max(N))
), by = cost_category],

  "Cascade level usage" =  attr(THETA_PRIOR, "cascade_source_stats")
  
)





### [THETA_SD] The prior input output coefficient ----
#' ------------------------------------------------------------------------------
#' The main data table we will use for the prior calculation


# Create the dt that was used to get the mean
tmp1 <- merge(
  RHO_DATA,
  anti_join_dt(TABLE_AB[, .(ID, YEAR, NUTS0, NUTS2, TF14, ORGANIC, w = SYS02)], FARMS_VALUE_ADDED_NEGATIVE),
  all.x = T, by = c("ID", "YEAR")
)

tmp2 <- merge(
  anti_join_dt(TABLE_I[, .(ID, YEAR, CROP)], FARMS_VALUE_ADDED_NEGATIVE),
  tmp1[, .(ID, YEAR, cost_category, cost.perc, NUTS0, NUTS2, TF14, w)],
  by = c("ID", "YEAR"),
  allow.cartesian = T
)

# add the theta prior
tmp3 <- merge(
  tmp2,
  THETA_PRIOR[, .(YEAR, NUTS0, NUTS2, TF14, CROP, cost_category, theta_prior = weighted.mean)],
  by = c("YEAR", "NUTS0", "NUTS2", "TF14", "CROP", "cost_category")
)

#Remove crops that are not relevant to the costs
tmp3 = merge(
  tmp3,
  list_flat_to_DT(CONFIG$costs_to_crops,c("CROP","cost_category")),
  by=c("CROP","cost_category")
)


# estimate the sd
tmp4 <- tmp3[, .(theta_prior = head(theta_prior, 1), theta_var = sum(w * (cost.perc - theta_prior)^2) / (sum(w) - 1)), by = c("YEAR", "NUTS0", "NUTS2", "TF14", "CROP", "cost_category")]
tmp4[, theta_sd := sqrt(theta_var)]

kable_print(
  caption = "CHECK: Number of records with NA sd (should be zero)",
  tmp4[is.na(theta_sd), .N]
)

THETA_SD <- tmp4[!is.na(theta_sd), .(YEAR, NUTS0, NUTS2, TF14, CROP, cost_category, theta_sd)]


## HPD data ----
#' ------------------------------------------------------------------------------


### Sets ----
#' ------------------------------------------------------------------------------


#### 'year' ----
#' ------------------------------------------------------------------------------
#' years

GDX.list[["year"]] <- list(
  domains = c("year"),
  ts = paste0("years"),
  data = unique(THETA_PRIOR[, .(YEAR)])
)


#### 'f' ----
#' ------------------------------------------------------------------------------
#' farms

GDX.list[["f"]] <- list(
  domains = c("f"),
  ts = paste0("farms"),
  data = unique(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(ID)])
)


#### 'k' ----
#' ------------------------------------------------------------------------------
#' input categories including value added

GDX.list[["k"]] <- list(
  domains = c("k"),
  ts = paste0("input categories including value added"),
  data = data.table(k = unique(THETA_PRIOR$cost_category))
)


#### 'i' ----
#' ------------------------------------------------------------------------------
#' production activities

GDX.list[["i"]] <- list(
  domains = c("i"),
  ts = paste0("production activities"),
  data = unique(THETA_PRIOR[, .(CROP)])
)


#### 'nuts0' ----
#' ------------------------------------------------------------------------------
#' nuts0

GDX.list[["nuts0"]] <- list(
  domains = c("nuts0"),
  ts = paste0("NUTS0"),
  data = unique(TABLE_AB[, .(NUTS0)])
)


#### 'nuts2' ----
#' ------------------------------------------------------------------------------
#' nuts2

GDX.list[["nuts2"]] <- list(
  domains = c("nuts2"),
  ts = paste0("NUTS2"),
  data = unique(TABLE_AB[, .(NUTS2)])
)


#### 'tf14' ----
#' ------------------------------------------------------------------------------
#' tf14

GDX.list[["tf14"]] <- list(
  domains = c("tf14"),
  ts = paste0("TF14"),
  data = unique(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(TF14)])
)


#### 'year_f' ----
#' ------------------------------------------------------------------------------
#' farm to year

GDX.list[["year_f"]] <- list(
  domains = c("year", "f"),
  ts = paste0("farm to years"),
  data = anti_join_dt(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(YEAR, ID)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_organic' ----
#' ------------------------------------------------------------------------------
#' farm to year to organic status

GDX.list[["year_f_organic"]] <- list(
  domains = c("year", "f", "ORGANIC"),
  ts = paste0("farm to years to ORGANIC status"),
  data = anti_join_dt(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(YEAR, ID, ORGANIC)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_tf14' ----
#' ------------------------------------------------------------------------------
#' farm to year to tf14

GDX.list[["year_f_tf14"]] <- list(
  domains = c("year", "f", "TF14"),
  ts = paste0("farm to years to TF14"),
  data = anti_join_dt(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(YEAR, ID, TF14)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_nuts2' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts2

GDX.list[["year_f_nuts2"]] <- list(
  domains = c("year", "f", "NUTS2"),
  ts = paste0("farm to years to NUTS2"),
  data = anti_join_dt(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(YEAR, ID, NUTS2)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_nuts0' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts0

GDX.list[["year_f_nuts0"]] <- list(
  domains = c("year", "f", "NUTS0"),
  ts = paste0("farm to years to NUTS0"),
  data = anti_join_dt(TABLE_AB[TF14%in%CONFIG$tf14.to.include, .(YEAR, ID, NUTS0)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_i' ----
#' ------------------------------------------------------------------------------
#' farm to year to activity

GDX.list[["year_f_i"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("farm to years to activity"),
  data = unique(anti_join_dt(TABLE_I[, .(YEAR, ID, CROP)], FARMS_VALUE_ADDED_NEGATIVE))
)


#### 'year_f_k' ----
#' ------------------------------------------------------------------------------
#' farm to year to cost

GDX.list[["year_f_k"]] <- list(
  domains = c("year", "f", "k"),
  ts = paste0("farm to years to cost"),
  data = unique(RHO_DATA[, .(YEAR, ID, cost_category)])
)


#### 'year_nuts0_nuts2' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2

GDX.list[["year_nuts0_nuts2"]] <- list(
  domains = c("year", "nuts0", "nuts2"),
  ts = paste0("farm to years to NUTS2"),
  data = unique(TABLE_AB[, .(YEAR, NUTS0, NUTS2)])
)


#### 'year_nuts0_nuts2_tf14' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2 and tf14

GDX.list[["year_nuts0_nuts2_tf14"]] <- list(
  domains = c("year", "nuts0", "nuts2", "tf14"),
  ts = paste0("farm to years to NUTS2"),
  data = unique(TABLE_AB[, .(YEAR, NUTS0, NUTS2, TF14)])
)


#### 'year_nuts0_nuts2_tf14_i_k' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2 and tf14 and activities and k

GDX.list[["year_nuts0_nuts2_tf14_i_k"]] <- list(
  domains = c("year", "nuts0", "nuts2", "tf14", "i", "k"),
  ts = paste0("year and nuts0 to nuts2 and tf14 and activities and k"),
  data = merge(
    merge(
      RHO_DATA[, .(ID, YEAR, cost_category)],
      TABLE_AB[, .(ID, YEAR, NUTS0, NUTS2, TF14)],
      all.x = T, by = c("ID", "YEAR")
    ),
    anti_join_dt(TABLE_I[, .(ID, YEAR, CROP)], FARMS_VALUE_ADDED_NEGATIVE),
    by = c("ID", "YEAR"),
    allow.cartesian = T
  )[, .(YEAR, NUTS0, NUTS2, TF14, CROP, cost_category)]
)


#### 'year_f_nuts0_nuts2_tf14' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2 and tf14

GDX.list[["year_f_nuts0_nuts2_tf14"]] <- list(
  domains = c("year", "f", "nuts0", "nuts2", "tf14"),
  ts = paste0("farm to years to NUTS and TF14"),
  data = unique(anti_join_dt(TABLE_AB[, .(YEAR, ID, NUTS0, NUTS2, TF14)], FARMS_VALUE_ADDED_NEGATIVE))
)


### Parameters ----
#' ------------------------------------------------------------------------------


#### 'y(year,f,i)' ----
#' ------------------------------------------------------------------------------
#' output value of activity i on farm f

GDX.list[["y"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("output value of activity i on farm f"),
  data = anti_join_dt(TABLE_I[, .(YEAR, ID, CROP, TO)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'c(year,f,k)' ----
#' ------------------------------------------------------------------------------
#' observed farm-level cost for input category k


GDX.list[["c"]] <- list(
  domains = c("year", "f", "k"),
  ts = paste0("observed farm-level cost for input category k"),
  data = FARM_COSTS[, .(YEAR, ID, cost_category, cost)]
)


#### 'beta0(year,k,i)' ----
#' ------------------------------------------------------------------------------
#' prior mean of input-output coefficient

GDX.list[["beta0"]] <- list(
  domains = c("year", "nuts2", "tf14", "k", "i"),
  ts = paste0("the theta prior"),
  data = THETA_PRIOR[, .(YEAR, NUTS2, TF14, cost_category, CROP, `weighted.mean`)]
)


#### 'sd0(year,k,i)' ----
#' ------------------------------------------------------------------------------
#' prior standard deviation of coefficient

GDX.list[["sd0"]] <- list(
  domains = c("year", "nuts2", "tf14", "k", "i"),
  ts = paste0("the standard deviation of the theta prior"),
  data = THETA_SD[, .(YEAR, NUTS2, TF14, cost_category, CROP, theta_sd)]
)


#### 'w(year,f)' ----
#' ------------------------------------------------------------------------------
#' farm sampling weight


GDX.list[["w"]] <- list(
  domains = c("year", "f"),
  ts = paste0("farm sampling weight"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID, SYS02)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'actlvl(year,f,i)' ----
#' ------------------------------------------------------------------------------
#' observed activity level (ha, head, etc.) for unit cost recovery

GDX.list[["actlvl"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("observed activity level (ha, head, etc.) for unit cost recovery"),
  data = anti_join_dt(TABLE_I[, .(YEAR, ID, CROP, A)], FARMS_VALUE_ADDED_NEGATIVE)
)





# Save data ----
#' ------------------------------------------------------------------------------
#' 

## Save HPD data ----
#' ------------------------------------------------------------------------------


save_to_gdx(GDX.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "hpd", CONFIG$hpd_input_data_gdx))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "hpd", "_report.xlsx"))




## Save FADN tables ----
#' ------------------------------------------------------------------------------


#table A+B
message("Saving table A+B ... ")
saveRDS(TABLE_AB,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_AB.RDS"))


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
message("Saving table SE ... ")
saveRDS(TABLE_SE,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_SE.RDS"))


#table H
message("Saving table H ... ")
saveRDS(TABLE_H,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_H.RDS"))



message("Saving new table I ... ")
saveRDS(TABLE_I,file=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_I.RDS"))


#table M
message("Copying table M ... ")
file.copy(
  from=file.path(CONFIG$database_dir,CONFIG$load_folder,"TABLE_M.RDS"),
  to=file.path(CONFIG$database_dir,CONFIG$save_folder,"TABLE_M.RDS"),
  overwrite = TRUE
) 


