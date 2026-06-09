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

  # parameter for the transformation of the TO share; it gives less weight to the activities that have a higher share; the more negative, the more weight is given to the activities with lower share
  trans_exp_param = -5, 

  #maximum number of farms to include in a running cell
  max_farms_run_cell = 150,


  # Costs groups in relation to allocation to crop/livestock sector
  costs_groups = list(
    costs_crop_spec = c("IPROT_V", "ICRPOTH_V", "IFERT_V", "ISED_V"),
    costs_lvst_spec = c("ILOTH_VET_V", "ILVOTH_V", "IVET_V", "IPLTRFEDFPR_V", "IPIGFEDFPR_V", "ILVFEDFPR_V", "IPLTRFEDPUR_V", "IPIGFEDPUR_V", "IGRFEDCRSPUR_V", "IGRFEDCNCTRPUR_V"),
    costs_to_allocate = c("ICNTR_V", "IFULS_V", "IELE_V", "IHFULS_V", "IWATR_V", "LABOR_VALUE")
  ),
  crops.no.cost = c("CRG", "CGRSXRG", "CFLND"),

  # Whether the labour will include the opportunity cost of labour (based on our own estimations) or only the paid labour (based on FADN data) or none (in this case, we will not include any labor cost in the allocation and we will not add the wage as a separate cost category)
  labour_type = "paid_labor", # options: "opportunity_cost" or "paid_labor" or "none"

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
      "CCRPPROTOTH" # Other protein crops      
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
      #"CFLND", # Fallow land
      "CFODRTBR", # Fodder roots and brassicas
      "CFODMZ", # Green maize
      "CFODOTH", # Other plants harvested green
      #"CGRSXRG", # Pasture and meadow
      #"CRG", # Rough grazing / permanent grassland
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
      "CFRUTTRPL", # Subtropical/tropical fruit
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

# add foreign+family labor cost depending on the configuration;
# if opportunity cost, we add the total labour (paid+unpaid) multiplied by the wage;
# if paid labor, we add only the paid labor multiplied by the wage.
# We also add the wage per hour as a separate cost category in both cases, as it is used for the allocation of other costs and it is interesting to see its distribution across farms and countries.
if (CONFIG$labour_type == "opportunity_cost") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp1,
    WAGES[, .(cost_category = "WAGE_PER_HOUR", ID, YEAR, value = wage.used, cost_descr = "The wage (euro per hour); based on our own estimations")],
    WAGES[, .(cost_category = "LABOR_VALUE", ID, YEAR, value = labor.all * wage.used, cost_descr = "The total of labour, including opportunity cost (euro); based on our own estimations")]
  ))
} else if (CONFIG$labour_type == "paid_labor") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp1,
    WAGES[, .(cost_category = "WAGE_PER_HOUR", ID, YEAR, value = ifelse(labour.paid > 0, wages.paid / labour.paid, NA))],
    WAGES[, .(cost_category = "LABOR_VALUE", ID, YEAR, value = wages.paid)]
  ))
} else if (CONFIG$labour_type == "none") {
  TABLE_H <- rbindlist(use.names = T, list(
    tmp1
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
#' The optimization will be done at the farm level, so we need to create the necessary data for that. We will create a list of data.tables, one for each set of data that we need for the optimization. We will then save this list as an RDS file that can be loaded in the optimization script.
#' 




### [FARMS_TO_EXCLUDE] ----
#' ------------------------------------------------------------------------------
FARMS_TO_EXCLUDE <- unique(
  rbindlist(use.names = T, list(
    #' We will exclude farms that have livestock
    TABLE_SE[, .(ID, YEAR, lsu = SE080)][lsu > 0, .(ID, YEAR)],

     #' We will exclude farms that have no uaa
    TABLE_SE[, .(ID, YEAR, uaa = SE025 )][uaa == 0, .(ID, YEAR)],

    #' We will also exclude farms with losses (revenues - costs < 0)
    merge(
      TABLE_I[, .(TO = sum(PRICE * YIELD * A)), by = .(ID, YEAR)],
      TABLE_H_med[cost_category %in% c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec), .(COSTS = sum(value.crop)), by = .(ID, YEAR)],
      by = c("ID", "YEAR")
    )[(TO - COSTS) < 0, .(ID, YEAR)],

    #' We will also exclude farms that have zero total costs
    merge(
       TABLE_AB[, .(ID, YEAR)],
       TABLE_H_med[cost_category %in% c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec), .(COSTS = sum(value.crop)), by = .(ID, YEAR)],
        all.x = T, by = c("ID", "YEAR")
    )[is.na(COSTS) | COSTS == 0, .(ID, YEAR)],
    
    #' We will also exclude farms that have zero total output (TO)
    merge(
      TABLE_AB[, .(ID, YEAR)],
      TABLE_I[!CROP %in% CONFIG$crops.no.cost, .(TO = sum(PRICE * YIELD * A)), by = .(ID, YEAR)],
      all.x = T, by = c("ID", "YEAR")
    )[is.na(TO) | TO == 0, .(ID, YEAR)]
  ))
)



tmp1 = merge(FARMS_TO_EXCLUDE, TABLE_AB[, .(ID, YEAR, NUTS0, TF14)], by = c("ID", "YEAR"))

EXCEL.list[["FARMS_TO_EXCLUDE"]] <- list(
  "Farms to exclude (all EU)" = data.table(
    "N_excluded" = tmp1[, .N],
    "N_total" = TABLE_AB[, .N],
    "share" = round(tmp1[, .N] / TABLE_AB[, .N], 3)
  ),
  "Farms to exclude per NUTS0" = merge(
    tmp1[, .N, by = NUTS0],
    TABLE_AB[, .N, by = NUTS0],
    by = "NUTS0"
  )[, .(NUTS0, N_excluded = N.x, N_total = N.y, share = round(N.x / N.y, 3))],
  "Farms to exclude per TF14" = merge(
    tmp1[, .N, by = TF14],
    TABLE_AB[, .N, by = TF14],
    by = "TF14"
  )[, .(TF14, N_excluded = N.x, N_total = N.y, share = round(N.x / N.y, 3))],
  "Farms to exclude per year" = merge(
    tmp1[, .N, by = YEAR],
    TABLE_AB[, .N, by = YEAR],
    by = "YEAR"
  )[, .(YEAR, N_excluded = N.x, N_total = N.y, share = round(N.x / N.y, 3))]

)




### [RCELLS] ----
#' ------------------------------------------------------------------------------
#' We will create the running cells (RCELLS) for the optimization. 
#' The running cells are the combinations of YEAR, NUTS2, TF8 and TF14 
#' that we will use for the optimization. We will create three levels of running cells:
#' - Level 1: farm counts per YEAR+NUTS2
#' - Level 2: farm counts per YEAR+NUTS2+TF8
#' - Level 3: farm counts per YEAR+NUTS2+TF8+TF14
#'  We target that the number of farms per running cell is below a certain threshold (CONFIG$max_farms_run_cell), so we will keep the whole cell if it is below the threshold and we will disaggregate it to the next level if it is above the threshold. We will keep all cells at level 3, even if they are above the threshold, to avoid losing farms. We will then cascade the farms through the three levels to get the final mapping of YEAR+ID to running cell.

tmp1 = anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)

# Level 1: farm counts per YEAR+NUTS2
tmp2 = tmp1[, .(TF8 = NA, TF14 = NA, cell_type = "nuts2", .N), by = .(YEAR, NUTS0, NUTS2)]

# Level 2: farm counts per YEAR+NUTS2+TF8, for NUTS2 regions exceeding threshold
tmp3 = tmp1[
  NUTS2 %in% tmp2[N > CONFIG$max_farms_run_cell, NUTS2],
  .(TF14 = NA, cell_type = "nuts2+tf8", .N), by = .(YEAR, NUTS0, NUTS2, TF8)
]

# Level 3: farm counts per YEAR+NUTS2+TF8+TF14, for NUTS2+TF8 combinations still exceeding threshold
tmp4 = merge(
  tmp1,
  tmp3[N > CONFIG$max_farms_run_cell, .(YEAR, NUTS2, TF8)],
  by = c("YEAR", "NUTS2", "TF8")
)[, .(cell_type = "nuts2+tf14", .N), by = .(YEAR, NUTS0, NUTS2, TF8, TF14)]

# All run cells: levels 1 and 2 filtered by threshold; level 3 kept whole (no farms missed)
RCELLS = rbindlist(list(
  tmp2[N <= CONFIG$max_farms_run_cell],
  tmp3[N <= CONFIG$max_farms_run_cell],
  tmp4
), use.names = TRUE, fill = TRUE)

RCELLS[,name := paste0(YEAR, "_",  NUTS2, 
ifelse(is.na(TF8),"",ifelse(is.na(TF14),paste0("_tf8=", TF8), paste0("_tf14=", TF8))))]


### [YEAR_ID_RCELL] ----
#' ------------------------------------------------------------------------------

tmp1 = anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)

# Mapping of YEAR+ID to running cell — cascade farms through the three levels
tmp5 = merge(                                          # nuts2-level farms
  tmp1[, .(YEAR, ID, NUTS2, TF8, TF14)],
  RCELLS[cell_type == "nuts2", .(YEAR, NUTS0, NUTS2, cell_type,name)],
  by = c("YEAR", "NUTS2")
)
tmp5[, c("TF8", "TF14") := NA]

tmp6 = merge(                                          # nuts2+tf8-level farms
  anti_join_dt(
    tmp1[, .(YEAR, ID, NUTS2, TF8, TF14)],
    RCELLS[cell_type == "nuts2", .(YEAR, NUTS2)]
  ),
  RCELLS[cell_type == "nuts2+tf8", .(YEAR, NUTS0, NUTS2, TF8, cell_type,name)],
  by = c("YEAR", "NUTS2", "TF8")
)
tmp6[, TF14 := NA]

tmp7 = merge(                                          # nuts2+tf14-level farms
  anti_join_dt(
    anti_join_dt(
      tmp1[, .(YEAR, ID, NUTS2, TF8, TF14)],
      RCELLS[cell_type == "nuts2", .(YEAR, NUTS2)]
    ),
    RCELLS[cell_type == "nuts2+tf8", .(YEAR, NUTS2, TF8)]
  ),
  RCELLS[cell_type == "nuts2+tf14", .(YEAR, NUTS0, NUTS2, TF8, TF14, cell_type,name)],
  by = c("YEAR", "NUTS2", "TF8", "TF14")
)

YEAR_ID_RCELL = rbindlist(list(tmp5, tmp6, tmp7), use.names = TRUE, fill = TRUE)

EXCEL.list[["YEAR_ID_RCELL"]] <- list(
  "Distribution of number of farms per cell" = YEAR_ID_RCELL[, .N, by = cell_type]
)





### Sets ----
#' ------------------------------------------------------------------------------


#### 'year' ----
#' ------------------------------------------------------------------------------
#' years

GDX.list[["year"]] <- list(
  domains = c("year"),
  ts = paste0("years"),
  data = unique(TABLE_AB[, .(YEAR)])
)


#### 'f' ----
#' ------------------------------------------------------------------------------
#' farms

GDX.list[["f"]] <- list(
  domains = c("f"),
  ts = paste0("farms"),
  data = unique(
    anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)[,.(ID)]
    )
)


#### 'k' ----
#' ------------------------------------------------------------------------------
#' input categories

GDX.list[["k"]] <- list(
  domains = c("k"),
  ts = paste0("input categories"),
  data = data.table(cost_category = unique(CROPS_TO_COST_GROUPS$cost_category))
)


#### 'i' ----
#' ------------------------------------------------------------------------------
#' production activities

GDX.list[["i"]] <- list(
  domains = c("i"),
  ts = paste0("production activities"),
  data = unique(CROPS_TO_COST_GROUPS[, .(CROP)])[!CROP%in%CONFIG$crops.no.cost]
)


#### 'i_hfuels' ----
#' ------------------------------------------------------------------------------
#' production activities with heating fuels

GDX.list[["i_hfuels"]] <- list(
  domains = c("i_hfuels"),
  ts = paste0("production activities with heating fuels"),
  data = data.table(CROP = c('CCRPPERMOTH','CVEGUG','CFLWUG','CTOBAC'))
)  



#### 'rcell' ----
#' ------------------------------------------------------------------------------
#' rcells

GDX.list[["rcell"]] <- list(
  domains = c("rcell"),
  ts = paste0("running cells"),
  data = unique(RCELLS[, .(name)])
)



#### 'rcells_year' ----
#' ------------------------------------------------------------------------------
#' rcells

GDX.list[["year_rcell"]] <- list(
  domains = c("year","rcell"),
  ts = paste0("running cells"),
  data = RCELLS[, .(YEAR, name)]
)


#### 'nuts0_rcells_year' ----
#' ------------------------------------------------------------------------------
#' rcells

GDX.list[["year_nuts0_rcell"]] <- list(
  domains = c("year","nuts0","rcell"),
  ts = paste0("running cells to nuts0 and year"),
  data = RCELLS[, .(YEAR,NUTS0,name)]
)


#### 'year_nuts0_rcell_f' ----
#' ------------------------------------------------------------------------------
#' rcells

GDX.list[["year_nuts0_rcell_f"]] <- list(
  domains = c("year","nuts0","rcell"),
  ts = paste0("running cells to nuts0 and year"),
  data = YEAR_ID_RCELL[, .(YEAR,NUTS0,name,ID)]
)


#### 'year_rcell_f' ----
#' ------------------------------------------------------------------------------
#' rcells

GDX.list[["year_rcell_f"]] <- list(
  domains = c("year","rcell","f"),
  ts = paste0("running cells to nuts0 and year"),
  data = YEAR_ID_RCELL[, .(YEAR,name,ID)]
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
  data = unique(anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)[, .(NUTS2)])
)


#### 'year_f' ----
#' ------------------------------------------------------------------------------
#' farm to year

GDX.list[["year_f"]] <- list(
  domains = c("year", "f"),
  ts = paste0("farm to years"),
  data = anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)[, .(YEAR, ID)]
)



#### 'year_f_nuts2' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts2

GDX.list[["year_f_nuts2"]] <- list(
  domains = c("year", "f", "NUTS2"),
  ts = paste0("farm to years to NUTS2"),
  data = anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)[, .(YEAR, ID, NUTS2)]
)


#### 'year_f_nuts0' ----
#' ------------------------------------------------------------------------------
#' farm to year to nuts0

GDX.list[["year_f_nuts0"]] <- list(
  domains = c("year", "f", "NUTS0"),
  ts = paste0("farm to years to NUTS0"),
  data = anti_join_dt(TABLE_AB, FARMS_TO_EXCLUDE)[, .(YEAR, ID, NUTS0)]
)


#### 'year_f_i' ----
#' ------------------------------------------------------------------------------
#' farm to year to activity

GDX.list[["year_f_i"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("farm to years to activity"),
  data =  unique(anti_join_dt(TABLE_I[, .(YEAR, ID, CROP)], FARMS_TO_EXCLUDE))
)



#### 'year_nuts0_nuts2' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2

GDX.list[["year_nuts0_nuts2"]] <- list(
  domains = c("year", "nuts0", "nuts2"),
  ts = paste0("farm to years to NUTS2"),
  data = unique(TABLE_AB[, .(YEAR, NUTS0, NUTS2)])
)




#### 'year_f_nuts0_nuts2' ----
#' ------------------------------------------------------------------------------
#' year and nuts0 to nuts2 

GDX.list[["year_f_nuts0_nuts2"]] <- list(
  domains = c("year", "f", "nuts0", "nuts2"),
  ts = paste0("farm to years to NUTS"),
  data = unique(anti_join_dt(TABLE_AB[, .(YEAR, ID, NUTS0, NUTS2)], FARMS_TO_EXCLUDE))
)



#### rainfed_file(year,f,i) ----
#' ------------------------------------------------------------------------------
#' "arable farms-activities that are rainfed"
#' exclude all activities that belong to groups
#' open_field_vegetables_and_flowers, protected_horticulture , orchards_fruit_and_nuts , vineyards , olives, nurseries_and_permanent_specialty , mushrooms

tmp1 = merge(
  TABLE_I[, .(YEAR, ID, CROP, IRA)],
  ifmcapRtools::list_flat_to_DT(CONFIG$crop_groups_cost_shares, c( "CROP", "crop_group")),
  by="CROP"
)[!crop_group%in%c("open_field_vegetables_and_flowers", "protected_horticulture", "orchards_fruit_and_nuts", "vineyards", "olives", "nurseries_and_permanent_specialty", "mushrooms")]

GDX.list[["rainfed_file"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("farms-activities that are rainfed"),
  data = anti_join_dt(
    tmp1[IRA == 0, .(YEAR, ID, CROP, IRA)],
    FARMS_TO_EXCLUDE
  )[IRA == 0, .(YEAR, ID, CROP)]
)



### Parameters ----
#' ------------------------------------------------------------------------------


#### 'obs_outval_file(year,f,i)' ----
#' ------------------------------------------------------------------------------
#' output value of activity i on farm f

GDX.list[["obs_outval_file"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("output value of activity i on farm f"),
  data = anti_join_dt(TABLE_I[, .(YEAR, ID, CROP, TO=PRICE*YIELD*A)], FARMS_TO_EXCLUDE)
)



#### 'trans_outval_share_file(year,f,i)' ----
#' ------------------------------------------------------------------------------
#' transformed share of output value of activity i on farm f
#' 

tmp1 = anti_join_dt(TABLE_I[!CROP %in% CONFIG$crops.no.cost], FARMS_TO_EXCLUDE)
tmp1[,TO.share := TO / sum(TO), by=.(ID, YEAR)]

# transform the share with an exponential function to give less weight to the activities that have a higher share
tmp1[,TO.share.trans.exp:=1-exp(CONFIG$trans_exp_param*TO.share)] 

tmp1[,TO.share.trans:=TO.share.trans.exp/sum(TO.share.trans.exp), by=.(ID, YEAR)] 

EXCEL.list[["OUTVAL_SHARES"]] <- list(
  "Distribution of output value shares" = tmp1[,as.list(quantile(TO.share)),by=CROP],
  "Distribution of transformed value shares" = tmp1[,as.list(quantile(TO.share.trans)),by=CROP]
)

GDX.list[["trans_outval_share_file"]] <- list(
  domains = c("year", "f", "i"),
  ts = "transformed share of output value of activity i on farm f",
  data = tmp1[ , .(YEAR, ID, CROP, TO.share.trans)]
)




#### 'obs_cost_file(year,f,k)' ----
#' ------------------------------------------------------------------------------
#' observed farm-level cost for input category k

GDX.list[["obs_cost_file"]] <- list(
  domains = c("year", "f", "k"),
  ts = paste0("observed farm-level cost for input category k"),
  data = anti_join_dt(
    TABLE_H_med[
      cost_category %in% c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec),
      .(YEAR, ID, cost_category, cost = value.crop)
    ],
    FARMS_TO_EXCLUDE
  )
)





#### 'obs_actlvl_file(year,f,i)' ----
#' ------------------------------------------------------------------------------
#' observed activity level (ha, head, etc.) for unit cost recovery

GDX.list[["obs_actlvl_file"]] <- list(
  domains = c("year", "f", "i"),
  ts = paste0("observed activity level (ha, head, etc.) for unit cost recovery"),
  data = anti_join_dt(TABLE_I[, .(YEAR, ID, CROP, A)], FARMS_TO_EXCLUDE)
)


#### 'upper_bound_cost_ha(f,k,i) ' ----
#' ------------------------------------------------------------------------------
#' the upper bound on the cost per hectare
#' Estimated across all years, as the 75% quantile of the total cost per ha across all costs, farms and years. 
#' We use the 75% quantile to exclude outliers and get a more reasonable upper bound.

#Get the sum of the relevant costs per farm and year
tmp1 = anti_join_dt(
    TABLE_H_med[
      cost_category %in% c(CONFIG$costs_groups$costs_to_allocate, CONFIG$costs_groups$costs_crop_spec),
      .(YEAR, ID, cost_category, value.crop)
    ],
    FARMS_TO_EXCLUDE
  )


#merge with NUTS0 the farms belongs and the area
tmp2 = merge(
  tmp1[,.(TC=sum(value.crop)), by=.(ID, YEAR)],
  TABLE_AB[, .(ID, YEAR, NUTS0, uaa=UAAOWNED+UAARENTED+UAASHARED)],
  by = c("ID", "YEAR")
)[,TC.ha:=TC/uaa][, .(TC.ha.upper = quantile(TC.ha, 0.75)), by = .(NUTS0)]

tmp3 = merge(
  merge(tmp1,TABLE_AB[, .(ID, YEAR, NUTS0)], by=c("ID", "YEAR")),
  tmp2,
  by="NUTS0"
)


GDX.list[["upper_bound_cost_ha"]] <- list(
  domains = c("f"),
  ts = paste0("the upper bound on the cost per hectare"),
  data = unique(tmp3[,.(ID, TC.ha.upper)])
)



#### 'cost_precedence_file(year,f,i,k,cost_group)' ----
#' ------------------------------------------------------------------------------
#' "The cost group each cost category belongs according to the relevant crop"
#' For heating fuels, under glass crops and tobacco have always precedence

#Get for each crop, the cost coefficient each cost category belongs to, per NUTS0
tmp1 = merge(
  merge(
    anti_join_dt(TABLE_I_WITH_QUANTILES[, .(ID, YEAR, CROP, YIELD.q)], FARMS_TO_EXCLUDE),
    TABLE_AB[, .(ID, YEAR, NUTS0)],
    by = c("ID", "YEAR")
  ),
  CROPS_TO_COST_GROUPS[,.(CROP,NUTS0,cost_category, cost_group.coeff.q)],
  by=c("CROP", "NUTS0"),
  allow.cartesian = T 
)

#Adjust for heating fuels, where crops under glass crops and tobacco have precedence, so they are always in the highest cost group
tmp1[CROP %in% GDX.list[["i_hfuels"]]$data$CROP  & cost_category == "IHFULS_V", cost_group.coeff.q := "Q66-Q100"]
tmp1[!CROP %in% GDX.list[["i_hfuels"]]$data$CROP  & cost_category == "IHFULS_V", cost_group.coeff.q := "Q33-Q66"]



GDX.list[["cost_group_q"]] <- list(
  domains = c("cost_group_q"),
  ts = paste0("the cost quantile groups"),
  data = data.table(CROPS_TO_COST_GROUPS[,.(cost_group_q = unique(cost_group.coeff.q))])
)

GDX.list[["cost_precedence_file"]] <- list(
  domains = c("year", "f", "i","k", "cost_group_q"),
  ts = paste0("the cost group each cost category belongs according to the relevant crop"),
  data = tmp1[, .(YEAR, ID, CROP,cost_category, cost_group.coeff.q)]
)





#### 'crop_intensity_file(year,f,i,k,yield_q)' ----
#' ------------------------------------------------------------------------------
#' "At least % higher the cost /ha of farm1 than farm2. This is becuase farm1 belongs 
#' to a higher yield class than farm2 for the same crop-i"

costs.intensity_relevant = c("IFERT_V","IPROT_V")

tmp1 = merge(
  merge(
    anti_join_dt(TABLE_I_WITH_QUANTILES[, .(ID, YEAR, CROP, YIELD.q)], FARMS_TO_EXCLUDE),
    YEAR_ID_RCELL[, .(ID, YEAR, RCELL=name)],
    by = c("ID", "YEAR")
  ),
  TABLE_H_med[cost_category %in% costs.intensity_relevant, .(ID, YEAR, cost_category)],
  by=c("ID", "YEAR"),
  allow.cartesian = T 
)

GDX.list[["crop_intensity_ks"]] <- list(
  domains = c("k"),
  ts = paste0("The costs that ar relevant for crop intensity"),
  data = data.table(k=costs.intensity_relevant  )
)


GDX.list[["yield_q"]] <- list(
  domains = c("yield_q"),
  ts = paste0("the yield quantile groups"),
  data = data.table(TABLE_I_WITH_QUANTILES[,.(yield_q = unique(YIELD.q))])
)

GDX.list[["crop_intensity_file"]] <- list(
  domains = c("year", "f","nuts2", "i","k", "yield_q"),
  ts = paste0("the yield quantile groups"),
  data = tmp1[, .(YEAR, ID, RCELL, CROP,cost_category, YIELD.q)]
)




# Save data ----
#' ------------------------------------------------------------------------------

save_to_gdx(GDX.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$hpd_input_data_gdx))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "_report.xlsx"))
