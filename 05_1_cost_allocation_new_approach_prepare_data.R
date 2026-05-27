#' ------------------------------------------------------------------------------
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
#' ------------------------------------------------------------------------------


# Setup ----
#' ------------------------------------------------------------------------------


# Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)

options(width = 250, scipen = 999)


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
CONFIG <- list(
  # Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  # what is the directory to load the data
  load_folder = "04_impute",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation",

  # The minimum observations to accept a cell for defining the yield quantiles
  yield_cell_min_size = 60,


  # Costs groups in relation to allocation to crop/livestock sector
  costs_groups = list(
    costs_crop_spec = c("IPROT_V", "ICRPOTH_V", "IFERT_V", "ISED_V"),
    costs_lvst_spec = c("ILOTH_VET_V", "ILVOTH_V", "IVET_V", "IPLTRFEDFPR_V", "IPIGFEDFPR_V", "ILVFEDFPR_V", "IPLTRFEDPUR_V", "IPIGFEDPUR_V", "IGRFEDCRSPUR_V", "IGRFEDCNCTRPUR_V"),
    costs_to_allocate = c("ICNTR_V", "IFULS_V", "IELE_V", "IHFULS_V", "IWATR_V", "LABOR_VALUE")
  ),
  crops.no.cost = c("CRG", "CGRSXRG", "CFLND"),

  # Where to save the gdx file that contains the input data
  hpd_input_data_gdx = "hpd_input_data_new_approach.gdx",

  # Where to save a report file of this step
  report_file = "_report.new_approach.xlsx",

  # crops with similar cost structure, so as to find the cost categories ratios
  crop_groups_cost_shares = list(
    small_grain_cereals = c(
      "CBRL", # Barley
      "CWHTC", # Common wheat and spelt
      "CWHTD", # Durum wheat
      "COAT", # Oats
      "CRYE", # Rye
      "CCEROTH" # Other cereals
    ),
    grain_maize = c(
      "CMZ"
    ),
    rice = c(
      "CRICE"
    ),
    oilseed_protein_field_crops = c(
      "CRAPE", # Rape and turnip rape
      "CSOYA", # Soya
      "CSNFL", # Sunflower
      "CLINSED", # Linseed
      "CCRPOILOTH", # Other oilseed crops
      "CPEA", # Peas, field beans and sweet lupines
      "CLNTL", # Lentils, chickpeas and vetches
      "CLEG", # Leguminous plants
      "CCRPPROOTH" # Other protein crops
    ),
    fibre_industrial_crops = c(
      "CCOTN", # Cotton
      "CFLAX", # Flax
      "CHEMP", # Hemp
      "CFIBOTH", # Other fibre plants
      "CTOBAC", # Tobacco
      "CCRPINDOTH" # Other industrial crops
    ),
    sugar_root_tuber_crops = c(
      "CSUGBT", # Sugar beet
      "CSUGCN", # Sugar cane
      "CPOT" # Potatoes
    ),
    fodder_and_grassland = c(
      "CFLND", # Fallow land
      "CFODRTBR", # Fodder roots and brassicas
      "CFODMZ", # Green maize
      "CFODOTH", # Other plants harvested green
      "CGRSXRG", # Pasture and meadow
      "CRG", # Rough grazing / permanent grassland
      "CGRSTMP" # Temporary grass
    ),
    open_field_vegetables_and_flowers = c(
      "CVEGMG", # Market gardening vegetables
      "CVEGOF", # Open-field vegetables
      "CFLWOUT" # Outdoor flowers
    ),
    protected_horticulture = c(
      "CVEGUG", # Under-glass vegetables
      "CFLWUG" # Under-glass flowers
    ),
    orchards_fruit_and_nuts = c(
      "CAPL", # Apples
      "CBERRY", # Berry species
      "CCITRFRUT", # Citrus fruits
      "CFRUITRPL", # Subtropical/tropical fruit
      "CNUT", # Nuts
      "CFRUITMP", # Other temperate fruit
      "CPEACH", # Peaches and nectarines
      "CPEAR" # Pears
    ),
    vineyards = c(
      "CWINE", # Grapes for wine
      "CGRPTAB", # Table grapes
      "CRAISIN" # Raisins
    ),
    olives = c(
      "COLVOIL", # Olives for oil
      "COLV" # Table olives
    ),
    nurseries_and_permanent_specialty = c(
      "CNURS", # Nurseries
      "CCRPPERMOTH" # Other permanent crops / permanent crops under glass
    ),
    mushrooms = c(
      "CMUSH"
    ),
    specialty_arable_crops = c(
      "CMEDIC", # Aromatic, medicinal and culinary plants
      "CHOP", # Hops
      "CARALNDSED", # Arable land seed and seedlings
      "CARAOTH" # Other arable land crops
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


# Replace the references to other CONFIG elements in the CONFIG list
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
#' ------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder), recursive = TRUE)


# Load data ----
#' ------------------------------------------------------------------------------


## [TABLE_AB] ----
#' ------------------------------------------------------------------------------

tmp1 <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "table_AB.RDS"))[order(YEAR, decreasing = T)]

TABLE_AB <- merge(
  tmp1,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data, "dictionary.xlsx"), "TF14"))[, .(TF14, TF14.text, TF8.text, TF3.text)],
  by = "TF14"
)


## [TABLE_I] ----
#' ------------------------------------------------------------------------------

TABLE_I <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_I.RDS"))


## [TABLE_SE] ----
#' ------------------------------------------------------------------------------

TABLE_SE <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_SE.RDS"))[, .(ID, YEAR, SE011, SE021, SE016, SE370, SE025, SE135, SE080, SE206)]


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

# add foreign+family labor cost
TABLE_H <- rbindlist(use.names = T, list(
  tmp1,
  WAGES[, .(cost_category = "WAGE_PER_HOUR", ID, YEAR, value = wage.used)],
  WAGES[, .(cost_category = "LABOR_VALUE", ID, YEAR, value = labor.all * wage.used)]
))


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
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data, "dictionary.xlsx"), "TABLE_H"))[, .(cost_category = common.name, cost_descr = factor(paste0("(", code, ") ", description)))],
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


# New approach ----
#' ------------------------------------------------------------------------------


## Create necessary data
#' ------------------------------------------------------------------------------



### [YIELD_QUANTILE] ----
#' ------------------------------------------------------------------------------
#' The quantile of yields for each crop
#' Assuming a Mitscherlich yield a very reasonable and interpretable partition is:

# | Class | Relative yield | Interpretation |
# |---|---|---|
# | Low | < 50% of \(A\) | Strongly input-limited |
# | Medium | 50%–85% of \(A\) | Transitional diminishing returns region |
# | High | > 85% of \(A\) | Near-plateau region |

# This works well because:
# - below 50% the curve is steep,
# - between 50–85% most economically relevant response occurs,
# - above 85–90% marginal returns become small.

# We use the 20% and 80% quantiles of the yield distribution as thresholds, as they correspond to the 50% and 85% of the Mitscherlich curve, respectively. 
# The 20% and 80% are the points in the x-axis ans the 50% and 85% are the points in the y-axis of the mitcherlich curve, which is the one that describes the yield response to inputs.


  tmp1 <- merge(
  TABLE_I[, .(ID, YEAR, CROP, YIELD)],
  TABLE_AB[, .(ID, YEAR, NUTS0, NUTS2, ORGANIC)],
  all.x = T, by = c("ID", "YEAR")
)


YIELD_QUANTILE <- cascaded_aggregation(
  cascade_dt = tmp1,
  cascade_functions = "quantile",
  cascade_value_col = "YIELD",
  cascade_threshold_N = 5,
  cascade_quantile_prob = c(0.2, 0.8),
  cascade_hierarchy = list(
    c("YEAR", "NUTS0", "NUTS2", "ORGANIC", "CROP"),
    c("YEAR", "NUTS0", "ORGANIC", "CROP"),
    c("NUTS0", "ORGANIC", "CROP"),
    c("NUTS0", "CROP")
  ),
  verbose = T
)

EXCEL.list[["YIELD_QUANTILE"]] <- list(
  "Distribution of number of farms per cell" = attr(YIELD_QUANTILE, "cascade_source_stats")
)


### [TABLE_I_WITH_QUANTILES] ----
#' ------------------------------------------------------------------------------
tmp1 <- merge(
  TABLE_I[, .(ID, YEAR, CROP, YIELD)],
  TABLE_AB[, .(ID, YEAR, NUTS0, NUTS2, ORGANIC)],
  all.x = T, by = c("ID", "YEAR")
)

tmp2 <- merge(
  tmp1,
  YIELD_QUANTILE,
  all.x = T,
  by = c("YEAR", "CROP", "NUTS0", "NUTS2", "ORGANIC")
)

tmp2[, YIELD.q := ifelse(YIELD < q20, "Q.low", ifelse(YIELD <= q80, "Q.medium", "Q.high"))]


TABLE_I_WITH_QUANTILES <- merge(
  TABLE_I,
  tmp2[, .(ID, YEAR, CROP, YIELD.q)],
  all.x = T,
  by = c("ID", "YEAR", "CROP")
)


kable_print(
  caption = "CHECK: Number of NA Yield.q (should be zero)",
  TABLE_I_WITH_QUANTILES[is.na(YIELD.q)]
)


### [TO_RATIOS] ----
#' ------------------------------------------------------------------------------
#' We calcualte the Total Output rations for crops
#' - for each i, {share of total cost for activity i} -> {share of total output for activity i}  (it comes from the observed output values)

tmp1 <- TABLE_I_WITH_QUANTILES[!CROP %in% CONFIG$crops.no.cost]

tmp1[, TO.yp := PRICE * YIELD] # the estimated total output per crop

tmp1[, TO.yp.total := sum(TO.yp), by = .(ID, YEAR)] # the total output of the farm based on the estimations

tmp1[, TO.yp.share := TO.yp / TO.yp.total] # the share of each crop in the total output of the farm based on the estimations

tmp1[, TO.ha := TO / A]

TO_RATIOS <- tmp1[, .(ID, YEAR, CROP, YIELD.q, TO.yp.share)]



### [COST_COEFS] ----
#' ------------------------------------------------------------------------------

#Get Area per crop group and quantiless
tmp1 = dcast(
   merge(
      TABLE_I_WITH_QUANTILES[!CROP %in% CONFIG$crops.no.cost, .(ID, YEAR, CROP,A)],
      ifmcapRtools::list_flat_to_DT(CONFIG$crop_groups_cost_shares, c( "CROP", "crop_group")),
      by="CROP"
    )[,.(A=sum(A)), by=.(ID, YEAR, crop_group)],
    ID+YEAR~crop_group,
    value.var = "A",
    fill=0
)

# Add the cost per farm
tmp2 = merge(
   tmp1,
   dcast(
    TABLE_H_med[cost_category %in% c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec)],
    ID+YEAR~cost_category,
    value.var = "value.crop",
    fill=0
   ),
   by=c("ID", "YEAR")
)

# Add NUTS0 for stratified regression
tmp2 = merge(
  tmp2,
  TABLE_AB[, .(ID, YEAR, NUTS0)],
  by = c("ID", "YEAR")
)

#Now do an lm of each cost category against the Area of each crop group, with no intercept, and get the coefficients
cost_categories = c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec)
crop_groups = names(CONFIG$crop_groups_cost_shares)

# Replace NaN/Inf in cost columns with NA so lm can skip them cleanly
cost_cols_present <- intersect(cost_categories, names(tmp2))
for (.col in cost_cols_present) {
  set(tmp2, which(!is.finite(tmp2[[.col]])), .col, NA_real_)
}

COST_COEFS = lapply(unique(tmp2$NUTS0), function(nuts0) {
  tmp_nuts = tmp2[NUTS0 == nuts0]
  lapply(cost_categories, function(cost_cat){
    formula_str = paste0(cost_cat, " ~ -1 + ", paste(crop_groups, collapse = " + "))
    formula     = as.formula(formula_str)
    model       = lm(formula, data=tmp_nuts, na.action = na.omit)
    s           = summary(model)
    coeff      = coef(model)
    pvals       = s$coefficients[, "Pr(>|t|)"]
    data.table(
      NUTS0         = nuts0,
      cost_category = cost_cat,
      crop_group    = crop_groups,
      coeff         = coeff[crop_groups],
      p_value       = round(pvals[crop_groups], 4),
      r2            = s$r.squared,
      adj_r2        = s$adj.r.squared,
      n             = nobs(model),
      formula       = formula_str
    )
  }) |> rbindlist()
}) |> rbindlist()


EXCEL.list[["COST_COEFS"]] <- COST_COEFS


### [CROPS_TO_COST_GROUPS] ----
#' ------------------------------------------------------------------------------

tmp1 = COST_COEFS[,.(NUTS0,cost_category,crop_group,coeff)][!is.na(coeff)]

tmp1[,q33:=quantile(coeff, 0.33), by=.(NUTS0,cost_category)]
tmp1[,q66:=quantile(coeff, 0.66), by=.(NUTS0,cost_category)]

tmp1[,cost_group.coeff.q := ifelse(coeff < q33, "Q0-Q33", ifelse(coeff <= q66, "Q33-Q66", "Q66-Q100"))]

tmp1[,coef.mean:= mean(coeff), by=.(NUTS0,cost_category,cost_group.coeff.q)]


CROPS_TO_COST_GROUPS = merge(
  ifmcapRtools::list_flat_to_DT(CONFIG$crop_groups_cost_shares, c( "CROP", "crop_group")),
  tmp1[, .(NUTS0, cost_category, crop_group, cost_group.coeff.q,coef.mean)],
  by = "crop_group",
  all.x = T, allow.cartesian = T
)

EXCEL.list[["CROPS_TO_COST_GROUPS"]] <- dcast(
  unique(CROPS_TO_COST_GROUPS[,.(NUTS0, cost_category,crop_group,cost_group.coeff.q)]),
  NUTS0 + cost_category ~ crop_group,
  value.var = "cost_group.coeff.q",
  fun.aggregate = function(x) paste(x, collapse = ", ")
)


## Save data for the optimization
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
  data = unique(TABLE_AB[, .(ID)])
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
  data = unique(TABLE_AB[, .(TF14)])
)


#### 'year_f' ----
#' ------------------------------------------------------------------------------
#' farm to year

GDX.list[["year_f"]] <- list(
  domains = c("year", "f"),
  ts = paste0("farm to years"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_organic' ----
#' ------------------------------------------------------------------------------
#' farm to year to organic status

GDX.list[["year_f_organic"]] <- list(
  domains = c("year", "f", "ORGANIC"),
  ts = paste0("farm to years to ORGANIC status"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID, ORGANIC)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_tf14' ----
#' ------------------------------------------------------------------------------
#' farm to year to tf14

GDX.list[["year_f_tf14"]] <- list(
  domains = c("year", "f", "TF14"),
  ts = paste0("farm to years to TF14"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID, TF14)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_nuts2' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts2

GDX.list[["year_f_nuts2"]] <- list(
  domains = c("year", "f", "NUTS2"),
  ts = paste0("farm to years to NUTS2"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID, NUTS2)], FARMS_VALUE_ADDED_NEGATIVE)
)


#### 'year_f_nuts0' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts0

GDX.list[["year_f_nuts0"]] <- list(
  domains = c("year", "f", "NUTS0"),
  ts = paste0("farm to years to NUTS0"),
  data = anti_join_dt(TABLE_AB[, .(YEAR, ID, NUTS0)], FARMS_VALUE_ADDED_NEGATIVE)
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

save_to_gdx(GDX.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$hpd_input_data_gdx))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "_report.xlsx"))
