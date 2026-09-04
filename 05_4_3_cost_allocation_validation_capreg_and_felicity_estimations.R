#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to cross-check the HPD cost estimations against other,
#' independently produced cost estimates. This file compares the HPD estimates directly, not
#' the GLOBIOM estimates derived from them. This is in contrast to `05_4_1`, which validates the
#' GLOBIOM estimates against the external cost-allocation-paper benchmark, and `05_4_2`, which
#' checks the internal dispersion of the GLOBIOM estimates.
#'
#' Details:
#' - We compare the HPD cost estimation against each of these alternative sources:
#' 1. An **alternative cost estimation**, produced independently by Felicity using a different
#'    estimation method, to see how closely the two approaches agree.
#' 2. The **cost-allocation-paper benchmark** data (also used in `05_4_1`).
#' 3. A **strawman** allocation that splits each farm's costs in proportion to crop output value.
#' 4. A **ChatGPT-compiled** set of per-crop mineral-fertiliser, seed and crop-protection
#'    cost estimates (NUTS0-level), on a 2020 and a 2024 cost basis, kept as two
#'    reference sets `chatgpt2020` and `chatgpt2024`.
#'
#'
#' Author: Dimitrios Kremmydas
#' Created: 27/August/2026
#'
#' ------------------------------------------------------------------------------


# Setup ----
#' ------------------------------------------------------------------------------


# Necessary libraries
library(data.table)
library(ifmcapRtools)
library(ggplot2)
library(sf)

options(width = 200, scipen = 999)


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

PLOT.list <- list()


## ..[CONFIG] Any other script configuration not in parameters ----

CONFIG <- list(
  # Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  # what is the directory to load the data
  load_folder = "05_cost_allocation",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation",

  #The excel with the benchmark data
  benchmark_data_path = "%external_data_dir%\\validation_data_v2.xlsx",

  # Felicity estimation results
  felicity_econometric_method_csv = "%external_data_dir%\\distribution_nuts2_costs_and_input_quantity_econometric_with_pure_observed_benchmark_with_year_Fel.csv",

  # ChatGPT-compiled input-cost estimates (mineral fertiliser, seed, crop protection) by NUTS0 x crop x cost-year (2020 and 2024 bases; `Year` column).
  chatgpt_costs_xlsx = "%external_data_dir%\\validation_chatgpt_costs_by_crop.xlsx",

  # The GLOBIOM estimations with the HPD method
  cost_results_rds = "GLOBIOM_COSTS.RDS",

  # Master cost categories, used as the common vocabulary for comparing GLOBIOM and Felicity estimates.
  # This is the GLOBIOM_COST vocabulary of the FADN_GLOBIOM_mappings.xlsx "input_costs_FADN_to_GLOBIOM" sheet.
  master_cost_categories = c(
    "Seeds",
    "Fertilizers",
    "Crop protection",
    "Energy",
    "Labor",
    "Machinery",
    "Water",
    "Other crop",
    "Other overheads",
    "All estimated costs"
  ),

# Benchmark cost category -> master category
  map_benchmark_cost_to_master = list(
    "var_costs_seeds_and_planting_stock" = "Seeds",
    "aggr_cost_seed"                     = "Seeds",
    "var_costs_pesticides"               = "Crop protection",
    "var cost plant protection"          = "Crop protection",
    "aggr_cost_plant_protection"         = "Crop protection",
    "var cost labor"                     = "Labor",
    "aggr_cost_personnel"                = "Labor",
    "var cost fertilizer"                = "Fertilizers",
    "var_costs_fertilisers"              = "Fertilizers",
    "aggr_cost_fertilizer"               = "Fertilizers",
    "var_costs_others"                   = "Other crop",
    "var cost other"                     = "Other crop",
    "aggr_cost_other"                    = "Other crop"
  ),

  # FADN cost category -> master category.
  # Transcribed from the FADN_GLOBIOM_mappings.xlsx "input_costs_FADN_to_GLOBIOM" sheet
  # (FADN_common_name -> GLOBIOM_COST). LABOR_VALUE reuses IWGSS_V's target ("Labor")
  # because 05_1 emits LABOR_VALUE in place of IWGSS_V.
  map_fadn_cost_to_master = list(
    "ISED_V"      = "Seeds",
    "IFERT_V"     = "Fertilizers",
    "IPROT_V"     = "Crop protection",
    "ICRPOTH_V"   = "Other crop",
    "IFULS_V"     = "Energy",
    "IHFULS_V"    = "Energy",
    "IELE_V"      = "Energy",
    "IWATR_V"     = "Water",
    "ICNTR_V"     = "Machinery",
    "IUPKP_V"     = "Machinery",
    "ICAR_V"      = "Machinery",
    "IINSOTH_V"   = "Machinery",
    "IINS_V"      = "Other overheads",
    "IOVHSOTH_V"  = "Other overheads",
    #"IWGSS_V"     = "Labor",
    "LABOR_VALUE" = "Labor",
    "all costs"   = "All estimated costs"
  ),

  # Felicity cost category -> master category
  map_felicity_cost_to_master = list(
    "NPK"                  = "Fertilizers", #We will manually sum N+PK
    "Protection"           = "Crop protection",
    "Fuel"                 = "Energy",
    "Labour"               = "Labor",
    "Machinery"            = "Machinery",
    "Total six-input cost" = "All estimated costs"
  ),

  # ChatGPT file cost column -> master category.
  # "Total variable cost" is purchased inputs + variable machinery/contract work + fuel +
  # insurance + drying + transport + storage + interest; it EXCLUDES land, fixed overheads,
  # depreciation and unpaid labour - so it is a partial total, comparable to felicity's
  # "Total six-input cost" rather than to a full FADN cost.
  map_chatgpt_cost_to_master = list(
    "Mineral fertiliser cost" = "Fertilizers",
    "Seed cost"               = "Seeds",
    "Crop protection cost"    = "Crop protection",
    "Total variable cost"     = "All estimated costs"
  ),

  # Master crop categories, used as the common vocabulary for comparing HPD and Felicity estimates.
  # This is just Felicity's own 6 crops (her csv only ever has these 6 values in `crop`).
  master_crop_categories = c(
    "Barley",
    "Maize",
    "Oilseeds",
    "Potato",
    "Sugar beet",
    "Wheat",
    "Cotton",
    "Other Cereals"
  ),

  # Reference crop for the cross-method cost-ratio comparison (Ratio comparison section):
  # every crop's cost/ha is expressed relative to this crop's cost/ha, per method.
  ratio_reference_crop = "Wheat",

  # HPD/FADN crop code -> master crop category, restricted to the FADN codes that actually
  # correspond to a GLOBIOM crop (per the GLOBIOM_Species/FADN_crop dictionary), not every raw
  # crop code that happens to appear in HPD_COST_RESULTS.
  # NA = not yet assigned to one of master__crop_categories (fill in, or leave NA to exclude the crop from the comparison)
  map_fadn_crop_to_master = list(
    "CBRL"   = "Barley",
    "CMZ"    = "Maize",
    "CRAPE"  = "Oilseeds",
    "CSNFL"  = "Oilseeds",
    "CSOYA"  = "Oilseeds",
    "CPOT"   = "Potato",
    "CSUGBT" = "Sugar beet",
    "CWHTC"  = "Wheat",
    "CLEG"     = "Protein crops", # BeaD
    "CPEA"     = "Protein crops", # BeaD
    "CRICE"    = "Rice", # Rice
    "CCOTN"    = "Cotton", # Cott
    "CCEROTH"  = "Other Cereals", # Srgh
    "CLNTL"    = "Protein crops"  # ChkP
  ),

  map_benchmark_crop_to_master = list(
    "Barley"                  = "Barley",
    "Winter barley"           = "Barley",
    "Spring barley"           = "Barley",
    "Durum wheat"             = "Wheat",
    "Wheat"                   = "Wheat",
    "Winter wheat"            = "Wheat",
    "Spring wheat"            = "Wheat",
    "Common wheat and spelt"  = "Wheat",
    "Potatoes"                = "Potato",
    "Peas"                    = "Protein crops",
    "Cotton"                  = "Cotton",
    "Rapeseed"                = "Oilseeds",
    "Rape and turnip rape"    = "Oilseeds",
    "Soya"                    = "Oilseeds",
    "Rice"                    = "Rice",
    "Grain maize"             = "Maize",
    "Corn"                    = "Maize",
    "Other cereals"           = "Other Cereals",
    "Sunflower"               = "Oilseeds"
  ),

  # Benchmark `year` values to keep. validation_data_v2.xlsx spans 2000/01-2019/20;
  # input costs trended up over that span and DE (which is ~97% of the benchmark rows,
  # ~70% of them pre-2014) dominates, so pooling all years pulls the benchmark ~10-20%
  # below a 2020 price level (Crop protection ~-20%, Seeds ~-13%, Fertilizers ~-7%).
  # This list mirrors 05_4_1's years_map[["2020"]] so the two scripts use the same slice:
  # effectively DE 2019/20, CZ 2014+2015, ES 2016, AT 2015-2019.
  benchmark_years_keep = c("2015-2019", "2016", "2014", "2015", "2017", "2018", "2019", "2019/20"),

  # Felicity crop -> master crop category (identity map, kept for symmetry with map_fadn_crop_to_master)
  map_felicity_crop_to_master = list(
    "Barley"     = "Barley",
    "Maize"      = "Maize",
    "Oilseeds"   = "Oilseeds",
    "Potato"     = "Potato",
    "Sugar beet" = "Sugar beet",
    "Wheat"      = "Wheat"
  ),

  # ChatGPT crop label -> master crop category. Several raw crops map to the same
  # master (Common+Durum wheat -> Wheat; Rapeseed+Sunflower+Soybeans -> Oilseeds;
  # Oats+Rye/triticale -> Other Cereals); [ALL_METHODS_DATA] then collapses them to
  # one value per master with an unweighted mean, exactly as the benchmark and
  # felicity crop maps do. Cotton and Rice are not in the file.
  map_chatgpt_crop_to_master = list(
    "Potatoes"                 = "Potato",
    "Grain maize"              = "Maize",
    "Common wheat"             = "Wheat",
    "Durum wheat"              = "Wheat",
    "Barley"                   = "Barley",
    "Oats"                     = "Other Cereals",
    "Rye / triticale"          = "Other Cereals",
    "Rapeseed"                 = "Oilseeds",
    "Sunflower"                = "Oilseeds",
    "Soybeans"                 = "Oilseeds",
    "Field peas / broad beans" = "Protein crops",
    "Sugar beet"               = "Sugar beet"
  ),

  # Where to save a report file of this step
  report_file = "validation/_report_5_4_3_compare_all_methods.xlsx",


  #' The years we did allocation estimations. It should be the same as in the file 05_1_cost_allocation_prepare_data.R.
  years = list(
    "2020" = c(2020)
  )
)

CONFIG = ifmcapRtools::resolve_config(CONFIG,env_vars=list(database_dir="IIASA_FADN_DATABASE_DIR"))

print(CONFIG)




# Load data ----
#' ------------------------------------------------------------------------------
#' 


## [TABLE_AB] ----
#' ------------------------------------------------------------------------------
TABLE_AB <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "table_AB.RDS"))[order(YEAR, decreasing = T)]


## [BENCHMARK_DATA] ----
#' ------------------------------------------------------------------------------
#' The benchmark cost-allocation-paper data. The other estimation datasets are all
#' YEAR 2020, so we keep only the recent benchmark years (CONFIG$benchmark_years_keep,
#' = 05_4_1's years_map) rather than pooling 2000/01-2019/20 - the older years sit
#' well below a 2020 price level and would bias every benchmark comparison down.

tmp1 <- data.table(
  openxlsx::read.xlsx(file.path(CONFIG$benchmark_data_path),
    sheet = "validation_data_v2"
  )
)
tmp1[,LINE:= .I]

# Keep only rows carrying a NUTS code. `region_type == "crop_zone"` rows (CZ only) have
# no `nuts_code`; without this they would map to a synthetic "NA00" nuts2 below, surface
# as a spurious `<NA>` NUTS0 in the comparison tables and be pooled into the EU benchmark
# mean (materially so for Labor).
tmp1 <- tmp1[!is.na(nuts_code)]

# Keep only the recent benchmark years (see CONFIG$benchmark_years_keep) - year-consistent
# with the 2020 pipeline and with 05_4_1.
tmp1 <- tmp1[year %in% CONFIG$benchmark_years_keep]

# Map benchmark cost items -> master cost categories. Rows whose `item` is not in
# map_benchmark_cost_to_master are dropped (inner join).
tmp2 <- merge(
  tmp1,
  data.table(
    item      = names(CONFIG$map_benchmark_cost_to_master),
    input.txt = unlist(CONFIG$map_benchmark_cost_to_master)
  ),
  by = "item"
)

#Create a nuts2 column, where if the nuts_code does not have a length of 4 (most probably it has length 2 becuase it is a NUTS0),
#  then you add 00 to become 4
tmp2[, nuts2 := fifelse(
  nchar(nuts_code) >= 4L,
  nuts_code,
  paste0(nuts_code, strrep("0", pmax(4L - nchar(nuts_code), 0L)))
)]



# Map benchmark crop activities -> master crop categories. Rows whose `activity` is not in
# map_benchmark_crop_to_master are dropped (inner join).
BENCHMARK_DATA <- merge(
  tmp2,
  data.table(
    activity = names(CONFIG$map_benchmark_crop_to_master),
    crop.txt = unlist(CONFIG$map_benchmark_crop_to_master)
  ),
  by = "activity"
)


## [HPD_RESULTS] ----
#' ------------------------------------------------------------------------------
#' The HPD-level cost allocation results (05_3's `HPD_COST_RESULTS.RDS`), matched to the master
#' cost categories. Kept to the same shape as `FELICITY_DATA` below (NUTS2, YEAR, CROP, input.txt,
#' and a per-hectare unit-cost column) so the two can be `rbindlist`-ed together in `ALL_METHODS_DATA`.

tmp1 = readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "HPD_FARM_COST_RESULTS.RDS"))

# map FADN cost category -> master category (input.txt)
tmp2 = merge(
  tmp1,
  data.table(
    cost = names(CONFIG$map_fadn_cost_to_master),
    input.txt = unlist(CONFIG$map_fadn_cost_to_master)
  ),by="cost"
)

# map FADN crop code -> master crop category (crop.txt)
tmp3 = merge(
  tmp2,
  data.table(
    crop = names(CONFIG$map_fadn_crop_to_master),
    crop.txt = unlist(CONFIG$map_fadn_crop_to_master)
  ),by="crop"
)

# several FADN cost categories now share a master category (e.g. IFULS_V + IHFULS_V + IELE_V -> "Energy"),
# so sum their per-hectare costs within each farm x crop x master category
HPD_RESULTS = tmp3[, .(value = sum(value, na.rm = TRUE)),
  by = .(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14, crop, crop.txt, input.txt)]





## [STRAWMAN_COST_outval] ----
#' ------------------------------------------------------------------------------
#' We assume that the cost is proportional to the output value of the crop 

#find share of output value
#We will keep only farms that we have used for the estimations
tmp1 = readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_I.RDS"))[YEAR==2020 & ID %in% unique(HPD_RESULTS$ID)]
tmp1[,total.output:=sum(TO),by=.(ID,YEAR)]
tmp1[,TO.share:=TO/total.output]

#Get the costs
tmp2 = melt(
  readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "/TABLE_H.RDS"))[YEAR==2020 & ID %in% unique(HPD_RESULTS$ID),.(ID,YEAR,cost_category,value)],
  id.vars = c("ID", "YEAR","cost_category")
)

#merge the costs with the output value
tmp3 = merge(tmp2,tmp1[,.(ID,YEAR,CROP,A,TO.share)],by=c("ID","YEAR"),allow.cartesian=T)
tmp3[,cost:=value*TO.share]
tmp3[,cost.ha:=cost/A]


#Now get the quantile of the cost/ha
tmp4 = merge(
  tmp3,TABLE_AB,by=c("ID","YEAR")
)[,.(cost.ha = quantile(cost.ha,0.5,na.rm=T), quantile = "q50"),by=.(YEAR, NUTS2 , CROP , cost_category)]

tmp4 =  merge(
  tmp4,
  data.table(
    cost_category = names(CONFIG$map_fadn_cost_to_master),
    input.txt = unlist(CONFIG$map_fadn_cost_to_master)
  ),by="cost_category"
)[,.(YEAR , NUTS2, CROP, input.txt, cost.ha , quantile )]

STRAWMAN_COST_outval = merge(
  tmp4,
  data.table(
    CROP = names(CONFIG$map_fadn_crop_to_master),
    crop.txt = unlist(CONFIG$map_fadn_crop_to_master)
  ),by="CROP"
)[,.(YEAR , NUTS2, crop.txt, input.txt, cost.ha , quantile )]


## [FELICITY_DATA] ----
#'------------------------------------------------------------------------------

tmp1 = data.table(
  read.csv(
    file.path(CONFIG$felicity_econometric_method_csv)
  )
)

tmp1 <- rbindlist(use.names = T, list(
  tmp1,
  tmp1[input %in% c("N", "PK"),
    .(
      input = "NPK", p5 = sum(p5), p10 = sum(p10), p25 = sum(p25), p50 = sum(p50),
      p75 = sum(p75), p90 = sum(p90), p95 = sum(p95), mean=sum(mean)
    ),
    by = .(level, method, country1, nuts2, year, crop, unit, measure)
  ]
))


tmp2 <- merge(
  tmp1[
    year == 2020 & input %in% names(CONFIG$map_felicity_cost_to_master) & unit == "EUR/ha",
    .(YEAR = year, NUTS2 = nuts2, CROP = crop, input, cost.ha = p50, quantile = "q50")
  ],
  data.table(
    input = names(CONFIG$map_felicity_cost_to_master),
    input.txt = unlist(CONFIG$map_felicity_cost_to_master)
  ),
  by = c("input"), all.x = T
)

FELICITY_DATA = merge(
  tmp2,
  data.table(
    CROP = names(CONFIG$map_felicity_crop_to_master),
    crop.txt = unlist(CONFIG$map_felicity_crop_to_master)
  ),by="CROP"
)[,.(YEAR , NUTS2, crop.txt, input.txt, cost.ha , quantile )]


## [CHATGPT_DATA] ----
#' ------------------------------------------------------------------------------
#' A ChatGPT-compiled set of input-cost estimates (EUR/ha) - mineral fertiliser, seed,
#' crop protection and a partial total - one value per NUTS0 x raw crop x cost basis
#' (see the file's Methodology sheet). The file's `Year` column carries two cost
#' bases, 2020 and 2024; we keep them as two separate reference sets, `chatgpt2020`
#' and `chatgpt2024` (`method = paste0("chatgpt", Year)`). Raw crops are mapped to
#' master categories via map_chatgpt_crop_to_master (12 raw -> 8 masters; several
#' raw crops share a master and are averaged in [ALL_METHODS_DATA]). The four cost
#' columns map to
#' masters "Fertilizers" / "Seeds" / "Crop protection" / "All estimated costs"; the
#' fertiliser column is narrower than FADN IFERT_V (mineral only, excludes lime /
#' organic manure / spreading - closest to Felicity's NPK), and the total is variable
#' costs only (no fixed overheads / depreciation / unpaid labour - see
#' map_chatgpt_cost_to_master). NUTS0-level, so placed on a synthetic NUTS2 code
#' "<NUTS0>00" exactly as BENCHMARK_DATA does. YEAR is forced to "2020" (the pipeline
#' year) for both bases so they line up with the other methods in the comparison.

tmp1 = data.table(
  openxlsx::read.xlsx(file.path(CONFIG$chatgpt_costs_xlsx), sheet = "Estimates")
)
setnames(tmp1, 1:7, c("NUTS0", "CROP", "Mineral fertiliser cost", "Seed cost", "Crop protection cost", "Total variable cost", "cost_year"))

tmp2 = melt(
  tmp1[, .(NUTS0, CROP, cost_year, `Mineral fertiliser cost`, `Seed cost`, `Crop protection cost`, `Total variable cost`)],
  id.vars = c("NUTS0", "CROP", "cost_year"), variable.name = "chatgpt_cost", value.name = "cost.ha"
)
tmp2[, `:=`(cost.ha = as.numeric(cost.ha), chatgpt_cost = as.character(chatgpt_cost))]

tmp3 = merge(tmp2, data.table(
  chatgpt_cost = names(CONFIG$map_chatgpt_cost_to_master),
  input.txt    = unlist(CONFIG$map_chatgpt_cost_to_master)
), by = "chatgpt_cost")

tmp4 = merge(tmp3, data.table(
  CROP     = names(CONFIG$map_chatgpt_crop_to_master),
  crop.txt = unlist(CONFIG$map_chatgpt_crop_to_master)
), by = "CROP")

CHATGPT_DATA = tmp4[, .(
  method    = paste0("chatgpt", cost_year),
  YEAR      = "2020",
  NUTS2     = paste0(NUTS0, "00"),
  crop.txt,
  input.txt = as.character(input.txt),
  cost.ha,
  quantile  = "q50"
)]


# Direct comparison -----
#' ------------------------------------------------------------------------------



## [ALL_METHODS_DATA] ----
#' ------------------------------------------------------------------------------
#' We will combine the HPD, Felicity, strawman, benchmark and ChatGPT data into a single data.table for easier comparison.

ALL_METHODS_DATA = rbindlist(use.names=T,list(

  #Felicity data
  FELICITY_DATA[,.(method="felicity", cost.ha=mean( cost.ha)),by=.(NUTS2, YEAR, crop.txt, input.txt,quantile)],

  #HPD estimations
  HPD_RESULTS[YEAR==2020,.(method="hpd",cost.ha = quantile(value,0.5,na.rm=T), quantile = "q50"),by=.(YEAR, NUTS2 , crop.txt , input.txt)],
  
  #STRAWman - output values
  STRAWMAN_COST_outval[,.(method="outval.share", cost.ha=mean( cost.ha)),by=.(NUTS2, YEAR, crop.txt, input.txt,quantile)],

  #Benchmark data
  BENCHMARK_DATA[,.(method="benchmark", quantile="q50",YEAR="2020",cost.ha=mean( value)),by=.(NUTS2=nuts2, crop.txt, input.txt)],

  #ChatGPT crop-budget estimates - fertiliser/seed/protection + partial total, split into a 2020 and a 2024 cost basis (chatgpt2020 / chatgpt2024), both labelled YEAR 2020
  CHATGPT_DATA[,.(cost.ha=mean(cost.ha)),by=.(method, NUTS2, YEAR, crop.txt, input.txt, quantile)]

))

ALL_METHODS_DATA[,NUTS0:=substr(NUTS2,1,2)]


EXCEL.list[["COMPARISON"]] = list(

  
  "EU level (mean of quantiles)" = dcast(ALL_METHODS_DATA,YEAR+quantile+crop.txt+input.txt~method,value.var="cost.ha",fun.aggregate = mean, na.rm=T),

  "Per NUTS0 (mean of quantiles)" = dcast(ALL_METHODS_DATA,YEAR+quantile+NUTS0+crop.txt+input.txt~method,value.var="cost.ha",fun.aggregate = mean, na.rm=T),

  "Per NUTS2" = dcast(ALL_METHODS_DATA,YEAR+quantile+NUTS2+crop.txt+input.txt~method,value.var="cost.ha"),

  "Raw data" = ALL_METHODS_DATA
)


## [BENCHMARK_NUTS0] Benchmark reduced to one national point per country ----
#' ------------------------------------------------------------------------------
#' The [BENCHMARK_DATA] path pads nuts_code -> nuts2 with no region_type filter, so
#' the "Per NUTS0 (mean of quantiles)" benchmark for a country is an unweighted
#' blend of every region tier it has: for DE that is its native NUTS0 row plus ~13
#' NUTS1 and ~40 NUTS2 rows (and NUTS1 "DE1" pads to "DE10", colliding with the
#' real NUTS2 code); ES has no NUTS0 row at all. Since the benchmark is dominated
#' by Germany, that blend lets Germany's within-country spread drive the pooled
#' metrics.
#'
#' Here we take exactly ONE benchmark value per NUTS0 x crop x cost: the file's
#' native `region_type == "NUTS0"` rows where the country has them for that
#' crop x cost (AT, CZ, and DE for Seeds / Fertilizers / Crop protection / Other
#' crop - DE has no Labor benchmark at any tier), and an unweighted mean of the
#' `region_type == "NUTS2"` rows where it does not (ES). Years are pooled and the
#' YEAR label is forced to "2020", exactly as [ALL_METHODS_DATA] does for the
#' benchmark. The validation file carries no area / weight column, so the ES
#' roll-up is unweighted. The estimation methods keep the existing unweighted
#' NUTS0 aggregation (mean of the per-NUTS2 medians).
#'
#' Deliverable feeds a new "Per NUTS0 - benchmark aggregated to NUTS0" block in the
#' COMPARISON sheet; §4.1-§4.5 and every other block are unchanged.

# native NUTS0 rows + NUTS2 rows only (drop NUTS1; crop_zone is already gone)
tmp1 = BENCHMARK_DATA[region_type %in% c("NUTS0", "NUTS2")]
tmp1[, NUTS0 := substr(nuts_code, 1, 2)]

# per (NUTS0, crop, cost): does the country have a native NUTS0 row?
tmp2 = tmp1[, .(has_n0 = any(region_type == "NUTS0")), by = .(NUTS0, crop.txt, input.txt)]

# keep the native NUTS0 rows where they exist, else the NUTS2 rows
tmp3 = merge(tmp1, tmp2, by = c("NUTS0", "crop.txt", "input.txt"))
tmp4 = tmp3[(has_n0 & region_type == "NUTS0") | (!has_n0 & region_type == "NUTS2")]

# one benchmark value per NUTS0 x crop x cost (mean over years / item variants / NUTS2)
tmp5 = tmp4[, .(
  benchmark     = mean(value, na.rm = TRUE),
  benchmark_src = fifelse(any(region_type == "NUTS0"), "NUTS0", "NUTS2 mean"),
  n_src         = .N
), by = .(NUTS0, crop.txt, input.txt)]
tmp5[, `:=`(YEAR = "2020", quantile = "q50")]

# the other methods aggregated to NUTS0 exactly as "Per NUTS0 (mean of quantiles)";
# keep the blended benchmark alongside for a side-by-side reference
tmp6 = dcast(ALL_METHODS_DATA, YEAR + quantile + NUTS0 + crop.txt + input.txt ~ method,
             value.var = "cost.ha", fun.aggregate = mean, na.rm = TRUE)
setnames(tmp6, "benchmark", "benchmark_blended")

BENCHMARK_NUTS0 = merge(
  tmp6, tmp5,
  by = c("YEAR", "quantile", "NUTS0", "crop.txt", "input.txt"), all = TRUE
)
setcolorder(BENCHMARK_NUTS0, c(
  "YEAR", "quantile", "NUTS0", "crop.txt", "input.txt",
  "benchmark", "benchmark_src", "n_src", "benchmark_blended",
  "hpd", "felicity", "outval.share"
))

EXCEL.list[["COMPARISON"]][["Per NUTS0 - benchmark aggregated to NUTS0"]] = BENCHMARK_NUTS0


## [COMPARISON_PLOTS] ----
#' ------------------------------------------------------------------------------
#' Visual comparison of the three cost-estimation methods (hpd, felicity, outval.share)
#' for YEAR 2020, q50.

method_colors = c(hpd = "#2166ac", felicity = "#b2182b", outval.share = "#1a9850", chatgpt2020 = "#762a83", chatgpt2024 = "#9970ab")

tmp1 = ALL_METHODS_DATA[YEAR == 2020 & quantile == "q50"]

# EU-level bars: mean cost/ha per crop x input, one bar per method
tmp2 = tmp1[, .(cost.ha = mean(cost.ha, na.rm = TRUE)), by = .(crop.txt, input.txt, method)]

PLOT.list[["5_4_3_EU level - cost per ha by crop and input"]] = ggplot(tmp2, aes(x = input.txt, y = cost.ha, fill = method)) +
  geom_col(position = position_dodge2(preserve = "single")) +
  scale_fill_manual(values = method_colors) +
  facet_wrap(~crop.txt, scales = "free_y") +
  labs(title = "EU-level cost per ha by method (2020, median across NUTS2)", x = NULL, y = "EUR/ha") +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 45, hjust = 1), plot.background = element_rect(fill = "white", color = NA))

# Pairwise agreement: hpd vs each of the other methods, one point per NUTS2 x crop x input
tmp3 = dcast(tmp1, NUTS2 + crop.txt + input.txt ~ method, value.var = "cost.ha")

for (other_method in c("felicity", "outval.share", "chatgpt2020", "chatgpt2024")) {

  tmp4 = tmp3[!is.na(hpd) & !is.na(get(other_method))]

  PLOT.list[[paste0("Scatter - hpd vs ", other_method)]] = ggplot(tmp4, aes(x = get(other_method), y = hpd, color = crop.txt)) +
    geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "grey50") +
    geom_point(alpha = 0.6) +
    facet_wrap(~input.txt, scales = "free") +
    labs(
      title = paste0("HPD vs ", other_method, " estimates per NUTS2 (2020)"),
      x = paste0(other_method, " (EUR/ha)"), y = "hpd (EUR/ha)", color = "Crop"
    ) +
    theme_bw() +
    theme(plot.background = element_rect(fill = "white", color = NA))
}

# Distribution of cost/ha per method by input category (spread across NUTS2 and crops)
# outliers are hidden, and each facet's y-scale is trained on the whisker range (not the
# outliers) so the boxes stay readable instead of being squashed by a few extreme points
tmp5 = tmp1[, {
  box_stats = boxplot.stats(cost.ha)$stats
  .(method = method[1], y = c(box_stats[1], box_stats[5]))
}, by = input.txt]

PLOT.list[["5_4_3_Distribution of cost per ha by method and input"]] = ggplot(tmp1, aes(x = method, y = cost.ha, fill = method)) +
  geom_boxplot(outlier.shape = NA) +
  geom_blank(data = tmp5, aes(x = method, y = y)) +
  scale_fill_manual(values = method_colors) +
  facet_wrap(~input.txt, scales = "free_y") +
  labs(title = "Distribution of cost per ha by method (2020, all NUTS2 and crops)", x = NULL, y = "EUR/ha") +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 45, hjust = 1), plot.background = element_rect(fill = "white", color = NA))


# Ratio of each estimate to a reference (estimate / reference) per method and cost
# category, at NUTS0 x crop grain - the visual complement to comparison.md 4.1
# (vs benchmark) and 4.2 (vs chatgpt2020). Mirrors metrics_helper.R: NUTS0-level
# values (mean of the per-NUTS2 medians), cells where both sides are > 0.
tmp6 = dcast(tmp1, NUTS0 + crop.txt + input.txt ~ method, value.var = "cost.ha", fun.aggregate = mean, na.rm = TRUE)

tmp7 = rbindlist(list(
  melt(tmp6[is.finite(benchmark) & benchmark > 0],
       id.vars = c("NUTS0", "crop.txt", "input.txt", "benchmark"),
       measure.vars = c("hpd", "felicity", "outval.share"), variable.name = "method", value.name = "est"
  )[is.finite(est) & est > 0, .(reference = "vs benchmark (4.1)", method, input.txt, ratio = est / benchmark)],
  melt(tmp6[is.finite(chatgpt2020) & chatgpt2020 > 0],
       id.vars = c("NUTS0", "crop.txt", "input.txt", "chatgpt2020"),
       measure.vars = c("hpd", "felicity", "outval.share"), variable.name = "method", value.name = "est"
  )[is.finite(est) & est > 0, .(reference = "vs chatgpt2020 (4.2)", method, input.txt, ratio = est / chatgpt2020)]
))
tmp7 = tmp7[(reference %like% "benchmark"  & input.txt %in% c("Seeds", "Fertilizers", "Crop protection", "Other crop", "Labor")) |
            (reference %like% "chatgpt2020" & input.txt %in% c("Seeds", "Fertilizers", "Crop protection"))]
tmp7[, input.txt := factor(input.txt, levels = c("Seeds", "Fertilizers", "Crop protection", "Other crop", "Labor"))]

PLOT.list[["5_4_3_ratio_to_reference_boxplot"]] = ggplot(tmp7, aes(x = input.txt, y = ratio, fill = method)) +
  geom_hline(yintercept = 1, linetype = "dashed", colour = "grey40") +
  geom_boxplot(outlier.shape = NA, linewidth = 0.3, position = position_dodge2(preserve = "single")) +
  scale_fill_manual(values = method_colors) +
  scale_y_log10(breaks = c(0.25, 0.5, 1, 2, 4)) +
  coord_cartesian(ylim = c(0.2, 5)) +
  facet_wrap(~reference, ncol = 1, scales = "free_x") +
  labs(
    title = "Cost estimate relative to each reference, per method and category",
    subtitle = "NUTS0 x crop cells, YEAR 2020, q50. Boxes are hpd / felicity / outval.share left-to-right. Box = IQR, bar = median, dashed line = exact agreement (ratio 1). Log y-axis; outliers hidden.",
    x = NULL, y = "estimate / reference  (log scale)", fill = NULL
  ) +
  theme_bw() +
  theme(plot.background = element_rect(fill = "white", color = NA), legend.position = "top",
        panel.grid.minor = element_blank())


# Ranges -----
#' ------------------------------------------------------------------------------
#' Compute the ranges of cost/ha. Better Q25 - Q75 range than min-max, because the latter is too sensitive to outliers.
#' The Q25-Q75 range is also more robust to the fact that some methods have a few extreme outliers
#'


## [COST_RANGES] Q25-Q75 spread of cost/ha per method ----
#' ------------------------------------------------------------------------------
#' For each method, the Q25-Q75 spread of cost/ha across regions, at EU level (all NUTS2
#' pooled) and at NUTS0 level (the country's NUTS2 pooled), per crop x input category.
#' Note: the quantiles are taken over the per-NUTS2 central values carried in
#' ALL_METHODS_DATA - for `hpd` and `felicity` that value is itself the NUTS2 q50 (median
#' farm), so this is the spread of NUTS2 medians, NOT the farm-level cost distribution.
#' Note: `benchmark`, `chatgpt2020` and `chatgpt2024` sit on a single synthetic NUTS2 per
#' country, so their NUTS0-level range is a point (q25 == q75); their EU-level range
#' (across countries) is real.

tmp1 <- ALL_METHODS_DATA[quantile == "q50" & is.finite(cost.ha) & cost.ha > 0]

tmp2 <- tmp1[, .(
  region_type = "EU", NUTS0 = "EU", n = .N,
  q25 = quantile(cost.ha, 0.25, na.rm = TRUE),
  q50 = quantile(cost.ha, 0.50, na.rm = TRUE),
  q75 = quantile(cost.ha, 0.75, na.rm = TRUE)
), by = .(YEAR, method, crop.txt, input.txt)]

tmp3 <- tmp1[, .(
  region_type = "NUTS0", n = .N,
  q25 = quantile(cost.ha, 0.25, na.rm = TRUE),
  q50 = quantile(cost.ha, 0.50, na.rm = TRUE),
  q75 = quantile(cost.ha, 0.75, na.rm = TRUE)
), by = .(YEAR, method, NUTS0, crop.txt, input.txt)]

COST_RANGES <- rbindlist(list(tmp2, tmp3), use.names = TRUE)
COST_RANGES[, iqr := q75 - q25]
setcolorder(COST_RANGES, c("region_type", "YEAR", "NUTS0", "method", "crop.txt", "input.txt", "n", "q25", "q50", "q75", "iqr"))


## [RANGE_OVERLAP] Do method pairs' Q25-Q75 ranges overlap ----
#' ------------------------------------------------------------------------------
#' For every (region, crop, input) cell and every unordered method pair, whether the two
#' Q25-Q75 ranges overlap (closed-interval test), and - when both methods have a genuine
#' spread - what fraction of the tighter range is shared. `pct_ranges_overlapping` is a
#' level-tolerant agreement check: two methods can disagree on the central value yet still
#' have overlapping spreads. For `benchmark` / `chatgpt2020` / `chatgpt2024` at NUTS0 level
#' the range is a point, so `overlaps` there just tests whether that single value falls
#' inside the other method's within-country IQR (and `shared_cover` is undefined).

tmp1 <- COST_RANGES[, .(region_type, YEAR, NUTS0, crop.txt, input.txt, method, n, q25, q75)]

tmp2 <- merge(
  tmp1[, .(region_type, YEAR, NUTS0, crop.txt, input.txt, m_a = method, n_a = n, a25 = q25, a75 = q75)],
  tmp1[, .(region_type, YEAR, NUTS0, crop.txt, input.txt, m_b = method, n_b = n, b25 = q25, b75 = q75)],
  by = c("region_type", "YEAR", "NUTS0", "crop.txt", "input.txt"), allow.cartesian = TRUE
)[m_a < m_b]

tmp2[, `:=`(
  overlaps      = a25 <= b75 & b25 <= a75,
  overlap_len   = pmax(0, pmin(a75, b75) - pmax(a25, b25)),
  min_iqr       = pmin(a75 - a25, b75 - b25)
)]
tmp2[, shared_cover := fifelse(min_iqr > 0, overlap_len / min_iqr, NA_real_)]

RANGE_OVERLAP <- tmp2[, .(
  n_cells                = .N,
  n_cells_both_spread    = sum(!is.na(shared_cover)),
  pct_ranges_overlapping = round(100 * mean(overlaps), 1),
  median_shared_cover    = round(median(shared_cover, na.rm = TRUE), 3)
), by = .(region_type, input.txt, m_a, m_b)][order(region_type, input.txt, m_a, m_b)]


EXCEL.list[["COST_RANGES"]] <- list(

  "Q25-Q75 ranges - EU level" =
    COST_RANGES[region_type == "EU"][order(input.txt, crop.txt, method)],

  "Q25-Q75 ranges - per NUTS0" =
    COST_RANGES[region_type == "NUTS0"][order(input.txt, crop.txt, NUTS0, method)],

  "Range overlap by method pair x input" = RANGE_OVERLAP,

  "Range overlap by method pair (pooled over inputs)" = tmp2[, .(
    n_cells                = .N,
    n_cells_both_spread    = sum(!is.na(shared_cover)),
    pct_ranges_overlapping = round(100 * mean(overlaps), 1),
    median_shared_cover    = round(median(shared_cover, na.rm = TRUE), 3)
  ), by = .(region_type, m_a, m_b)][order(region_type, m_a, m_b)]
)


# Ratio comparison -----
#' ------------------------------------------------------------------------------
#' Use `CONFIG$ratio_reference_crop` as the reference crop and express every other crop's
#' cost/ha as a ratio to it, separately for each of the 4 methods (hpd, felicity,
#' outval.share, benchmark). Cost ratios are invariant to a method-wide level bias, so this
#' isolates whether the methods agree on the *relative* cost structure across crops,
#' independently of the absolute-level differences shown in the Direct comparison section.


## [CROP_COST_RATIOS] Cost of each crop relative to the reference crop, per method ----
#' ------------------------------------------------------------------------------

ref_crop <- CONFIG$ratio_reference_crop

# one central value per (method, YEAR, NUTS2, input, crop); q50 only
tmp1 <- ALL_METHODS_DATA[
  quantile == "q50" & is.finite(cost.ha) & cost.ha > 0,
  .(cost.ha = mean(cost.ha, na.rm = TRUE)),
  by = .(method, YEAR, NUTS0, NUTS2, input.txt, crop.txt)
]

# attach the reference crop's cost/ha on the same (method, YEAR, NUTS2, input) key
tmp2 <- merge(
  tmp1[crop.txt != ref_crop],
  tmp1[crop.txt == ref_crop, .(method, YEAR, NUTS0, NUTS2, input.txt, ref_cost.ha = cost.ha)],
  by = c("method", "YEAR", "NUTS0", "NUTS2", "input.txt")
)
tmp2[, ratio := cost.ha / ref_cost.ha]

# methods side by side, one row per (YEAR, NUTS2, input, crop)
CROP_COST_RATIOS <- dcast(
  tmp2, YEAR + NUTS0 + NUTS2 + input.txt + crop.txt ~ method, value.var = "ratio"
)

# how each estimation method's ratio compares to the benchmark ratio (long form)
tmp3 <- melt(
  CROP_COST_RATIOS,
  id.vars       = c("YEAR", "NUTS0", "NUTS2", "input.txt", "crop.txt", "benchmark"),
  measure.vars  = intersect(c("hpd", "felicity", "outval.share", "chatgpt2020", "chatgpt2024"), names(CROP_COST_RATIOS)),
  variable.name = "method", value.name = "ratio"
)[is.finite(ratio) & is.finite(benchmark) & ratio > 0 & benchmark > 0]
tmp3[, `:=`(
  ratio_of_ratios   = ratio / benchmark,           # 1 = method and benchmark ratios agree
  abs_log_ratio_err = abs(log(ratio / benchmark))   # 0 = agree; 0.69 = out by a factor of 2
)]


EXCEL.list[["CROP_COST_RATIOS"]] <- list(

  "Ratio to reference crop by method (NUTS2)" =
    CROP_COST_RATIOS[order(input.txt, crop.txt, NUTS2)],

  "EU level - ratio to reference crop by method" = dcast(
    tmp2[, .(ratio = mean(ratio, na.rm = TRUE)), by = .(method, YEAR, input.txt, crop.txt)],
    YEAR + input.txt + crop.txt ~ method, value.var = "ratio"
  ),

  "Per NUTS0 - ratio to reference crop by method" = dcast(
    tmp2[, .(ratio = mean(ratio, na.rm = TRUE)), by = .(method, YEAR, NUTS0, input.txt, crop.txt)],
    YEAR + NUTS0 + input.txt + crop.txt ~ method, value.var = "ratio"
  ),

  "Method vs benchmark ratio - summary by method x input" = tmp3[, .(
    n                      = .N,
    median_method_ratio    = median(ratio, na.rm = TRUE),
    median_benchmark_ratio = median(benchmark, na.rm = TRUE),
    median_ratio_of_ratios = median(ratio_of_ratios, na.rm = TRUE),
    median_abs_log_err     = median(abs_log_ratio_err, na.rm = TRUE),
    share_within_1.5x      = mean(ratio_of_ratios > 1 / 1.5 & ratio_of_ratios < 1.5, na.rm = TRUE),
    corr_log_ratio         = if (.N > 2 && uniqueN(ratio) > 1 && uniqueN(benchmark) > 1) cor(log(ratio), log(benchmark)) else NA_real_
  ), by = .(method, input.txt)][order(input.txt, method)],

  "Method vs benchmark ratio - summary by method" = tmp3[, .(
    n                      = .N,
    median_ratio_of_ratios = median(ratio_of_ratios, na.rm = TRUE),
    median_abs_log_err     = median(abs_log_ratio_err, na.rm = TRUE),
    share_within_1.5x      = mean(ratio_of_ratios > 1 / 1.5 & ratio_of_ratios < 1.5, na.rm = TRUE),
    corr_log_ratio         = if (.N > 2 && uniqueN(ratio) > 1 && uniqueN(benchmark) > 1) cor(log(ratio), log(benchmark)) else NA_real_
  ), by = method][order(method)],

  "Method vs benchmark ratio - raw" = tmp3[order(input.txt, method, crop.txt, NUTS2)]
)


# Save data ----
#' ------------------------------------------------------------------------------

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "validation", "plots"), showWarnings = FALSE)

for (plot_name in names(PLOT.list)) {
  ggsave(
    filename = file.path(CONFIG$database_dir, CONFIG$save_folder, "validation", "plots", paste0(plot_name, ".png")),
    plot = PLOT.list[[plot_name]],
    width = 14, height = 10, dpi = 150, bg = "white"
  )
}


