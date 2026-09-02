#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to cross-check the HPD cost estimations against two other,
#' independently produced cost estimates. This file compares the HPD estimates directly, not
#' the GLOBIOM estimates derived from them. This is in contrast to `05_4_1`, which validates the
#' GLOBIOM estimates against the external cost-allocation-paper benchmark, and `05_4_2`, which
#' checks the internal dispersion of the GLOBIOM estimates.
#'
#' Details:
#' - We compare the HPD cost estimation against each of these alternative sources:
#' 1. The **CAPRI capreg** based cost estimates.
#' 2. An **alternative cost estimation**, produced independently by Felicity using a different
#'    estimation method, to see how closely the two approaches agree.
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

  # The GDXs with the CAPRI capreg results
  capreg_gdx = "%external_data_dir%\\capri_data\\capreg2016\\Capreg_tseries\\*.gdx",

  # Felicity estimation results
  felicity_econometric_method_csv = "%external_data_dir%\\distribution_nuts2_costs_and_input_quantity_econometric_with_pure_observed_benchmark_with_year_Fel.csv",

  # ChatGPT-compiled mineral-fertiliser cost estimates by NUTS0 x crop (2024 basis).
  chatgpt_fertiliser_xlsx = "%external_data_dir%\\validation_chatgpt_mineral_fertiliser_costs_by_crop.xlsx",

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

  # ChatGPT file: single cost column -> master category
  map_chatgpt_cost_to_master = list("Mineral fertiliser" = "Fertilizers"),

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

  # Felicity crop -> master crop category (identity map, kept for symmetry with map_fadn_crop_to_master)
  map_felicity_crop_to_master = list(
    "Barley"     = "Barley",
    "Maize"      = "Maize",
    "Oilseeds"   = "Oilseeds",
    "Potato"     = "Potato",
    "Sugar beet" = "Sugar beet",
    "Wheat"      = "Wheat"
  ),

  # ChatGPT crop label -> master crop category
  map_chatgpt_crop_to_master = list(
    "Potatoes"     = "Potato",
    "Grain maize"  = "Maize",
    "Common wheat" = "Wheat",
    "Barley"       = "Barley",
    "Rapeseed"     = "Oilseeds"
  ),

  # Where to save a report file of this step
  report_file = "validation/_report_5_4_3_against_capreg_and_felicity.xlsx",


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
#' We pool data for all years. This is a caveat as the other estimation datasets are only for 2020

tmp1 <- data.table(
  openxlsx::read.xlsx(file.path(CONFIG$benchmark_data_path),
    sheet = "validation_data_v2"
  )
)
tmp1[,LINE:= .I]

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


## [CAPRI_DATA_TSERIES] ----
#'------------------------------------------------------------------------------

# message("Reading CAPRI t-series data")

# library(gdxrrw)
# igdx(CONFIG$gams_executable)

# gdx_files <- Sys.glob(file.path(CONFIG$external_data_dir, "capri_data/capreg2016/Capreg_tseries/*.gdx"))
# tmp1 = read_from_many_gdxs(
#   symbol = "DATA",
#   gdxfile_patt = gdx_files,
#   custom_colnames = c("NUTS","COLS","ROWS","YEAR")
#  )$DATA

# tmp2 = merge(
#   tmp1,
#   data.table(
#     openxlsx::read.xlsx(
#       file.path(CONFIG$external_data_dir,"IFMCAP_CAPRI_mappings.xlsx"),
#       "NUTS0"
#     )
#   )[,.(NUTS=CAPRI_NUTS0,NUTS0=IFMCAP_NUTS0)],
#   by=c("NUTS"),all.x=T, allow.cartesian = T
# )


# tmp2[,YEAR.original:=copy(YEAR)]

# tmp2[,YEAR:=as.integer(as.character(YEAR))]

# CAPRI_DATA_TSERIES = copy(tmp2)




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
#' A ChatGPT-compiled set of mineral-fertiliser cost estimates (EUR/ha), one value per
#' NUTS0 x crop, on a 2024 basis (see the file's Methodology sheet). Only one cost
#' category (mineral fertiliser -> master "Fertilizers"); narrower than FADN IFERT_V
#' (excludes lime, organic manure, spreading - closest to Felicity's NPK). NUTS0-level,
#' so placed on a synthetic NUTS2 code "<NUTS0>00" exactly as BENCHMARK_DATA does. YEAR
#' is forced to "2020" to line up with the other methods, though the underlying basis is 2024.

tmp1 = data.table(
  openxlsx::read.xlsx(file.path(CONFIG$chatgpt_fertiliser_xlsx), sheet = "Estimates")
)
setnames(tmp1, 1:5, c("NUTS0", "CROP", "cost.ha", "YEAR.src", "source"))  # fixed 5-col table

tmp2 = merge(
  tmp1[, .(NUTS0, CROP, cost.ha = as.numeric(cost.ha))],
  data.table(
    CROP     = names(CONFIG$map_chatgpt_crop_to_master),
    crop.txt = unlist(CONFIG$map_chatgpt_crop_to_master)
  ), by = "CROP"
)

CHATGPT_DATA = tmp2[, .(
  YEAR      = "2020",
  NUTS2     = paste0(NUTS0, "00"),
  crop.txt,
  input.txt = CONFIG$map_chatgpt_cost_to_master[["Mineral fertiliser"]],
  cost.ha,
  quantile  = "q50"
)]


# Direct comparison -----
#' ------------------------------------------------------------------------------



## [ALL_METHODS_DATA] ----
#' ------------------------------------------------------------------------------
#' We will combine the GLOBIOM, CAPRI and Felicity data into a single data.table for easier comparison.

ALL_METHODS_DATA = rbindlist(use.names=T,list(

  #Felicity data
  FELICITY_DATA[,.(method="felicity", cost.ha=mean( cost.ha)),by=.(NUTS2, YEAR, crop.txt, input.txt,quantile)],

  #HPD estimations
  HPD_RESULTS[YEAR==2020,.(method="hpd",cost.ha = quantile(value,0.5,na.rm=T), quantile = "q50"),by=.(YEAR, NUTS2 , crop.txt , input.txt)],
  
  #STRAWman - output values
  STRAWMAN_COST_outval[,.(method="outval.share", cost.ha=mean( cost.ha)),by=.(NUTS2, YEAR, crop.txt, input.txt,quantile)],

  #Benchmark data
  BENCHMARK_DATA[,.(method="benchmark", quantile="q50",YEAR="2020",cost.ha=mean( value)),by=.(NUTS2=nuts2, crop.txt, input.txt)],

  #ChatGPT mineral-fertiliser estimates (NUTS0-level, 2024 basis, labelled 2020)
  CHATGPT_DATA[,.(method="chatgpt", cost.ha=mean(cost.ha)),by=.(NUTS2, YEAR, crop.txt, input.txt, quantile)]

))

ALL_METHODS_DATA[,NUTS0:=substr(NUTS2,1,2)]


EXCEL.list[["COMPARISON"]] = list(

  
  "EU level (mean of quantiles)" = dcast(ALL_METHODS_DATA,YEAR+quantile+crop.txt+input.txt~method,value.var="cost.ha",fun.aggregate = mean, na.rm=T),

  "Per NUTS0 (mean of quantiles)" = dcast(ALL_METHODS_DATA,YEAR+quantile+NUTS0+crop.txt+input.txt~method,value.var="cost.ha",fun.aggregate = mean, na.rm=T),

  "Per NUTS2" = dcast(ALL_METHODS_DATA,YEAR+quantile+NUTS2+crop.txt+input.txt~method,value.var="cost.ha"),

  "Raw data" = ALL_METHODS_DATA
)


## [COMPARISON_PLOTS] ----
#' ------------------------------------------------------------------------------
#' Visual comparison of the three cost-estimation methods (hpd, felicity, outval.share)
#' for YEAR 2020, q50.

method_colors = c(hpd = "#2166ac", felicity = "#b2182b", outval.share = "#1a9850", chatgpt = "#762a83")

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

for (other_method in c("felicity", "outval.share", "chatgpt")) {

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
  measure.vars  = intersect(c("hpd", "felicity", "outval.share", "chatgpt"), names(CROP_COST_RATIOS)),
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


