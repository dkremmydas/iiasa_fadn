#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to collect the results of the hpd estimation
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

  #Map of fadn to globiom
  map_fadn_to_globiom  = "%external_data_dir%\\FADN_GLOBIOM_mappings.xlsx",

  #Globiom phase3 costs (previous estimations)
  global_agricost_xls = "%external_data_dir%\\global_agricost\\Agricultural costs data - 10 Major crops version.xlsx",

  #mapping of countries of global agricost to NUTS0
  map_global_agricost_to_nuts0 =  list(
  "AT" = c("AUT"),
  "BE" = c("BEL"),
  "BG" = c("BGR"),
  "CY" = c("CYP"),
  "CZ" = c("CZE"),
  "DE" = c("DEU"),
  "DK" = c("DNK"),
  "EE" = c("EST"),
  "EL" = c("GRC"),
  "ES" = c("ESP"),
  "FI" = c("FIN"),
  "FR" = c("FRA"),
  "HR" = c("HRV"),
  "HU" = c("HUN"),
  "IE" = c("IRL"),
  "IT" = c("ITA"),
  "LT" = c("LTU"),
  "LU" = c("LUX"),
  "LV" = c("LVA"),
  "MT" = c("MLT"),
  "NL" = c("NLD"),
  "PL" = c("POL"),
  "PT" = c("PRT"),
  "RO" = c("ROU"),
  "SE" = c("SWE"),
  "SI" = c("SVN"),
  "SK" = c("SVK"),
  "UK" = c("GBR")
),

map_global_agricost_to_globiom_species =  list(
  "barley"    = "Barl",
  "groundnut" = "Gnut",
  "corn"      = "Corn",
  "potato"    = "Pota",
  "rice"      = "Rice",
  "sorghum"   = "Srgh",
  "soyabean"  = "Soya",
  "sunflower" = "Sunf",
  "wheat"     = "Whea"
),

  # The years we are going to make input allocation estimations. They have to be the same as in 05_1_cost_allocation_prepare_data.R
  years = list(
    "2020" = c(2020),
    "2014-2020" = c(2014:2020)
  ),

   tf14_to_keep = c(15, 16),

   #The quantile points that map the FADN distribution of cost/ha to the GLOBIOM CROPTECH
   maps_globiomt_to_fadnq = c(
    "IR" = 0.75,
    "HI" = 0.50,
    "LI" = 0.25
   ),

   #The assumed ratios of cost/ha between GLOBIOM CROPTECHs. HI_IR means cost/h of HI to cost/ha of IR
   croptech_ratios = list(
      HI_IR = 0.75,
      LI_HI = 0.75,
      SS_LI = 0.25
   ),

   max_ratio_across_eu = 5,

  # what is the pattern of the gdx files to read in the load_folder (regular expression)
  gdxfile_patt = "results.??.*.gdx",
  #gdxfile_patt = "results_test*.gdx",

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation"
)

CONFIG = ifmcapRtools::resolve_config(CONFIG,env_vars=list(database_dir="IIASA_FADN_DATABASE_DIR"))

print(CONFIG)


# Functions ----
#' ------------------------------------------------------------------------------



# Load data ----
#' ------------------------------------------------------------------------------



## [TABLE_AB] ----
#' ------------------------------------------------------------------------------

TABLE_AB <- readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "table_AB.RDS"))[order(YEAR, decreasing = T)]


## [MAP_FADN_TO_GLOBIOM_COSTS]
#' ------------------------------------------------------------------------------
 tmp1 =  data.table(
  openxlsx::read.xlsx(file.path(CONFIG$map_fadn_to_globiom), sheet = "input_costs_FADN_to_GLOBIOM")
)

MAP_FADN_TO_GLOBIOM_COSTS = tmp1[!is.na(GLOBIOM_COST) & !is.na(FADN_common_name),.(FADN_COST=FADN_common_name,GLOBIOM_COST)]

# 05_1 emits LABOR_VALUE (paid labour) instead of IWGSS_V; the sheet only maps
# IWGSS_V, so add LABOR_VALUE -> Labor explicitly or all labour cost is dropped
# from the GLOBIOM domain.
MAP_FADN_TO_GLOBIOM_COSTS = unique(rbindlist(use.names = TRUE, list(
  MAP_FADN_TO_GLOBIOM_COSTS,
  data.table(FADN_COST = "LABOR_VALUE", GLOBIOM_COST = "Labor")
)))


# ## [GLOBAL_AGRICOST_PRICES] ----
# #' ------------------------------------------------------------------------------
# #' We get prices from Global Agricost data (Giorogs Vittis)
# #' Disabled: not currently used downstream (see also the commented [GLOBIOM_COSTS_PHYSICAL_QUANTITIES] block).
#
# tmp1 <- data.table(
#   openxlsx::read.xlsx(file.path(CONFIG$global_agricost_xls), sheet = "AgCost data - 10 crops")
# )
#
# PHASE3_GLOBIOM_COST_DATA = tmp1[Year==2020]




## [HPD_FARM_COST_RESULTS] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/
#' We will remove entries with too many crops (4 and more)


#get the farms that were solved ok. With the NUTS0-wide HPD (one solve per
#nuts0 x year x tf14) a failed / non-converged solve marks *all* its farms
#okSolve = 0, so we must keep only okSolve == 1.
tmp1 = read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = file.path(CONFIG$database_dir,  CONFIG$load_folder, "hpd", CONFIG$gdxfile_patt),
  custom_colnames = c("ID", "variable", "YEAR", "cost", "okSolve"),
  filters = list(variable = c("diagnostics"))
)$DATA[value == 1, .(ID, YEAR)]


#Load the corrected unit costs
tmp2 <- read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = file.path(CONFIG$database_dir,  CONFIG$load_folder, "hpd", CONFIG$gdxfile_patt),
  custom_colnames = c("ID", "variable", "YEAR", "cost", "crop"),
  filters = list(variable = c("unit_cost_corr"))
)$DATA

tmp2 = merge(
  tmp2,tmp1,by=c("ID","YEAR")
)



#create an all costs category
tmp3 = rbindlist(use.names = T,list(
  tmp2,
  tmp2[,.(value=sum(value,na.rm=T),cost="all costs"),by=.(ID,YEAR,variable,crop)]
))

tmp3 <- merge(
  tmp3, TABLE_AB,
  by = c("ID", "YEAR")
)


tmp4 = tmp3[TF14 %in% CONFIG$tf14_to_keep]

#Number of crops per ID and YEAR
tmp5 = unique(tmp4[,.(ID,YEAR,crop)])[,.(N=.N),by=.(YEAR,ID)]


HPD_FARM_COST_RESULTS <- anti_join_dt(
  tmp4,
  tmp5[N>5][,-c("N")]
)[! cost=="VALUE_ADDED"]



EXCEL.list[["HPD_FARM_COST_RESULTS"]] = list(

  "Distribution of cost_ha per crop (YEAR-2020)" =
   merge(
    HPD_FARM_COST_RESULTS[YEAR==2020 & cost=="all costs", c(as.list(quantile(value, na.rm = TRUE)), list(N=.N)), by = .(crop)],
    data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "crops_FADN_to_GLOBIOM"))[, .(crop = FADN_crop, GLOBIOM_Species)],
    by="crop"
   )

)


## [HPD_FARM_COST_RESULTS_globiom_domain] ----
#' ------------------------------------------------------------------------------
#' The HPD results but translated to the GLOBIOM domain using the FADN to GLOBIOM mappings
#' For the FADN costs that map to a single GLOBIOM cost (many to one) we sum the costs
#' For the FADN crops that map to a single GLOBIOM crop (many to one) we average the costs
#'

#Map FADN cost -> GLOBIOM cost, then sum the per-ha costs within each farm x FADN crop x GLOBIOM cost
tmp1 <- merge(
  HPD_FARM_COST_RESULTS[cost != "all costs"],
  unique(MAP_FADN_TO_GLOBIOM_COSTS[, .(cost = FADN_COST, GLOBIOM_COST)]),
  by = "cost"
)

tmp2 <- tmp1[, .(value = sum(value, na.rm = TRUE)),
  by = .(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14, crop, cost = GLOBIOM_COST)]

#Map FADN crop -> GLOBIOM species, then average the per-ha costs across FADN crops of the same species
tmp3 <- merge(
  tmp2,
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "crops_FADN_to_GLOBIOM"))[, .(crop = FADN_crop, GLOBIOM_Species)],
  by = "crop"
)

tmp4 <- tmp3[, .(value = mean(value, na.rm = TRUE), N.fadn_crops = uniqueN(crop)),
  by = .(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14, GLOBIOM_Species, cost)]

#Re-add an "all costs" row as the sum across the GLOBIOM cost categories
HPD_FARM_COST_RESULTS_globiom_domain <- rbindlist(use.names = T, list(
  tmp4,
  tmp4[, .(value = sum(value, na.rm = TRUE), N.fadn_crops = max(N.fadn_crops), cost = "all costs"),
    by = .(ID, YEAR, NUTS0, NUTS1, NUTS2, TF14, GLOBIOM_Species)]
))


EXCEL.list[["HPD_FARM_COST_RESULTS_globiom_domain"]] <- list(

  "Distribution of cost_ha per GLOBIOM species and cost (YEAR-2020)" =
    HPD_FARM_COST_RESULTS_globiom_domain[YEAR == 2020,
      c(as.list(quantile(value, na.rm = TRUE)), list(N = .N)),
      by = .(GLOBIOM_Species, cost)][order(GLOBIOM_Species, cost)]
)



## [FADN_OUTVAL] ----
#' ------------------------------------------------------------------------------

tmp1 <- read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = file.path(CONFIG$database_dir,  CONFIG$load_folder, "hpd", CONFIG$gdxfile_patt),
  custom_colnames = c("ID", "variable", "YEAR", "cost", "crop"),
  filters = list(variable = c("actlvl","outval","outval_ha"))
)$DATA

tmp2 = dcast(
  tmp1,
  ID+YEAR+crop~variable,
  value.var = "value"
)

FADN_OUTVAL = merge(
  tmp2,
  HPD_FARM_COST_RESULTS[cost=="all costs",.(ID,YEAR,crop,cost_ha=value)],
  by=c("ID","YEAR","crop")
)

EXCEL.list[["FADN_OUTVAL"]] = list(

  "Distribution of ration of cost_ha to outval_ha per crop (YEAR-2020)" =
   merge(
    FADN_OUTVAL[YEAR==2020, c(as.list(quantile(cost_ha / outval_ha, na.rm = TRUE)), list(N=.N)), by = .(crop)],
    data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "crops_FADN_to_GLOBIOM"))[, .(crop = FADN_crop, GLOBIOM_Species)],
    by="crop"
   )

)



## [HPD_FARM_COST_QUANTILES_globiom_domain] ----
#' ------------------------------------------------------------------------------
#' Quantile values for NUTS0,NUTS1,NUTS2


HPD_FARM_COST_QUANTILES_globiom_domain <- rbindlist(use.names = T, list(

  #per TF, nuts2
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS0"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS0, TF14)
  ],
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS1"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS1, TF14)
  ],
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS2"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS2, TF14)
  ],

  #over all TFs, per nuts0
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS0", TF14 = "all TFs"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS0)
  ],
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS1", TF14 = "all TFs"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS1)
  ],
  HPD_FARM_COST_RESULTS_globiom_domain[!cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS2", TF14 = "all TFs"),
    by = .(YEAR, cost, GLOBIOM_Species, nuts = NUTS2)
  ],

  #over all costs and all TFs, per nuts2
  HPD_FARM_COST_RESULTS_globiom_domain[cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS2", TF14 = "all TFs", cost="all costs"),
    by = .(YEAR, GLOBIOM_Species, nuts = NUTS2)
  ],

  #over all costs and all TFs, per nuts0
  HPD_FARM_COST_RESULTS_globiom_domain[cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "NUTS0", TF14 = "all TFs", cost="all costs"),
    by = .(YEAR, GLOBIOM_Species, nuts = NUTS0)
  ],

  #over all costs and all TFs,EU
  HPD_FARM_COST_RESULTS_globiom_domain[cost=="all costs", .( LI= quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]]), HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]]), IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]]), N = .N, NUTS.res = "EU", TF14 = "all TFs", cost="all costs", nuts="EU"),
    by = .(YEAR, GLOBIOM_Species)
  ]

))



## [GLOBIOM_OUTVAL] ----
#' ------------------------------------------------------------------------------
#' 

#areas, production and yields
tmp1 = merge(
  data.table(read.csv(file.path(CONFIG$external_data_dir, "crop_nuts2_data_GLOBIOM.csv")))[,.(GLOBIOM_NUTS_ID=NUTS_ID, GLOBIOM_Species=SPECIES, CROPTECH,YEAR=AllScenYear, Area=Area*1000,Production=Production*1000, Yield)],
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_GLOBIOM_to_FADN"))[,.(GLOBIOM_NUTS_ID,NUTS2=FADN_NUTS2)],
  by="GLOBIOM_NUTS_ID"
)[,NUTS0:=substr(NUTS2,1,2)]

#prices
tmp2 = merge(
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "GLOBIOM_prices_baseline_USD2000.xlsx"))),
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts0_GLOBIOM_to_FADN"))[,.(REGION=GLOBIOM_REGION,NUTS0=FADN_NUTS0)],
  by="REGION"
)[PRODUCT%in%unique(tmp1$GLOBIOM_Species),.(REGION,NUTS0,GLOBIOM_Species=PRODUCT,YEAR,Price=as.numeric(VALUE))]


GLOBIOM_OUTVAL = merge(
  tmp1,tmp2,
  by=c("NUTS0","GLOBIOM_Species","YEAR")
)[,Output_value:=Production*Price][]

GLOBIOM_OUTVAL[,outval.perha:=Price*Yield]


EXCEL.list[["GLOBIOM_OUTVAL"]] = list(

  "Distribution of outval/ha per crop (YEAR==2020)" = GLOBIOM_OUTVAL[YEAR==2020,as.list(quantile(outval.perha)),by=GLOBIOM_Species],

  "Mean of outval/ha" = dcast(
    GLOBIOM_OUTVAL,GLOBIOM_Species~YEAR,value.var = "outval.perha",fun.aggregate = mean
  ),

  "Comparison of GLOBIOM vs FADN outval/ha by crop (EU-wide, area-weighted mean 2020)" =
    merge(
      merge(
        FADN_OUTVAL[YEAR == "2020", .(outval_EU = sum(outval), area_EU = sum(actlvl)), by = crop],
        data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "crops_FADN_to_GLOBIOM"))[, .(crop = FADN_crop, GLOBIOM_Species)],
        by = "crop"
      )[, .(outval.perha.FADN = sum(outval_EU) / sum(area_EU)), by = GLOBIOM_Species],
      GLOBIOM_OUTVAL[YEAR == 2020, .(outval.perha.GLOBIOM = sum(Output_value) / sum(Area)), by = GLOBIOM_Species],
      by = "GLOBIOM_Species"
    )[, ratio_GLOBIOM_FADN := outval.perha.GLOBIOM / outval.perha.FADN][],

    "Comparison of GLOBIOM vs FADN outval/ha by crop (EU-wide, distribution of outpuval/ha, 2020)" = 
      dcast(
        rbindlist(use.names = T, list(
          melt(
            merge(
              FADN_OUTVAL[YEAR == "2020", as.list(quantile(outval_ha)), by = crop],
              data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "crops_FADN_to_GLOBIOM"))[, .(crop = FADN_crop, GLOBIOM_Species)],
              by = "crop"
            )[, -c("crop")][, lapply(.SD, mean), by = GLOBIOM_Species],
            id.vars = "GLOBIOM_Species", variable.name = "q"
          )[, source := "fadn"],
          melt(
            GLOBIOM_OUTVAL[YEAR == 2020, as.list(quantile(outval.perha)), by = GLOBIOM_Species],
            id.vars = "GLOBIOM_Species", variable.name = "q"
          )[, source := "globiom"]
        )),
        GLOBIOM_Species + source ~ q
      )

)



# Estimate GLOBIOM costs ----
#' ------------------------------------------------------------------------------
#' We will use the 2020 FADN estimation as our basis.
#' We first sum all cost categories
#' Then we will project the summed costs to the GLOBIOM space using the GLOBIOM_OUTVAL data.
#' We assume that the 2020 FADN costs are respresentative of the average of 2020 of the GLOBIOM costs (and thus output value).
#' Then we will compute an index of the output value from GLOBIOM for 2000, 2010 and 2020 and use it to project the costs to 2000, 2010 and 2020.
#' Then we scale the individual estimated cost categories from FADN, so that the sum equals the 




## [GLOBIOM_COSTS_2020] ----
#' ------------------------------------------------------------------------------
#' The globiom costs (as projected from FADN) for 2020
#' We start from the FADN COST_ESTIMATED for year 2020 projected into GLOBIOM year 2020
#' Then, we assume that q05 is SS, q25 is the LI, q50 is the HI and q75 the  IR crop technologies
#' 

#Project the NUTS2 FADN estimates into the GLOBIOM space
#(HPD_FARM_COST_QUANTILES_globiom_domain is already per GLOBIOM_Species, so only the nuts mapping is needed)
tmp1 = merge(
  HPD_FARM_COST_QUANTILES_globiom_domain[YEAR=="2020" & TF14=="all TFs" & NUTS.res=="NUTS2" & cost=="all costs"],
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_FADN_to_GLOBIOM"))[, .(nuts = FADN_NUTS2, GLOBIOM_GEO=GLOBIOM_NUTS_ID)],
  by = "nuts"
)

tmp1 = tmp1[,.(LI=weighted.mean(LI,N),
        HI=weighted.mean(HI,N),
        IR=weighted.mean(IR,N),
        N=mean(N)
        ),
      by=.(nuts,YEAR,cost,TF14,NUTS.res,GLOBIOM_Species,GLOBIOM_GEO)]


#Merge with the GLOBIOM_OUTVAL for year 2020 and CROPTECH=HI that shows the available GLOBIOM cells - NUTS2 level
tmp2 = rbindlist(use.names = T,list(

  merge(
    GLOBIOM_OUTVAL[YEAR==2020 & CROPTECH=="IR"],
    tmp1[,.(GLOBIOM_Species, GLOBIOM_NUTS_ID=GLOBIOM_GEO,cost_ha=IR)],
    by=c("GLOBIOM_Species","GLOBIOM_NUTS_ID"), all.x=T
  ),

  merge(
    GLOBIOM_OUTVAL[YEAR==2020 & CROPTECH=="HI"],
    tmp1[,.(GLOBIOM_Species, GLOBIOM_NUTS_ID=GLOBIOM_GEO,cost_ha=HI)],
    by=c("GLOBIOM_Species","GLOBIOM_NUTS_ID"), all.x=T
  ),

  merge(
    GLOBIOM_OUTVAL[YEAR==2020 & CROPTECH=="LI"],
    tmp1[,.(GLOBIOM_Species, GLOBIOM_NUTS_ID=GLOBIOM_GEO,cost_ha=LI)],
    by=c("GLOBIOM_Species","GLOBIOM_NUTS_ID"), all.x=T
  )

))

tmp2[!is.na(cost_ha),source:="NUTS2/2020"]

# In case of still NA cost_ha, use the NUTS2 value for the 2014-2020 period
tmp3 <- rbindlist(use.names = T, list(

  tmp2[!is.na(cost_ha)],

  merge(
    tmp2[is.na(cost_ha)][, -c("cost_ha")],

    rbindlist(use.names = T, list(

      merge(
        HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS2" & cost == "all costs", .(GLOBIOM_Species, nuts, cost_ha = IR, CROPTECH = "IR")],
        data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_FADN_to_GLOBIOM"))[, .(nuts = FADN_NUTS2, GLOBIOM_NUTS_ID)],
        by = "nuts"
      ),
      merge(
        HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS2" & cost == "all costs", .(GLOBIOM_Species, nuts, cost_ha = HI, CROPTECH = "HI")],
        data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_FADN_to_GLOBIOM"))[, .(nuts = FADN_NUTS2, GLOBIOM_NUTS_ID)],
        by = "nuts"
      ),
      merge(
        HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS2" & cost == "all costs", .(GLOBIOM_Species, nuts, cost_ha = LI, CROPTECH = "LI")],
        data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_FADN_to_GLOBIOM"))[, .(nuts = FADN_NUTS2, GLOBIOM_NUTS_ID)],
        by = "nuts"
      )

    ))[, -c("nuts")],


    by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH"), all.x = T
  )
))
tmp3[is.na(source) & !is.na(cost_ha), source := "NUTS2/2014-2020"]


#In case of still NA cost_ha, use the NUTS0 value for the 2014-2020 period
tmp4 = rbindlist(use.names = T,list(

  tmp3[!is.na(cost_ha)],

  merge(
    tmp3[is.na(cost_ha)][,-c("cost_ha")],

    rbindlist(use.names = T, list(
      HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS0" & cost == "all costs", .(GLOBIOM_Species, NUTS0 = nuts, cost_ha = IR, CROPTECH = "IR")],
      HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS0" & cost == "all costs", .(GLOBIOM_Species, NUTS0 = nuts, cost_ha = HI, CROPTECH = "HI")],
      HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS0" & cost == "all costs", .(GLOBIOM_Species, NUTS0 = nuts, cost_ha = LI, CROPTECH = "LI")]
    )),
    by=c("NUTS0","GLOBIOM_Species","CROPTECH"), all.x=T
  )
))
tmp4[is.na(source) & !is.na(cost_ha),source:="NUTS0/2014-2020"]



#In case of still NA cost_ha, use the EU value for the 2014-2020 period but the q50 value
tmp5 = rbindlist(use.names = T,list(

  tmp4[!is.na(cost_ha)],

  merge(
    tmp4[is.na(cost_ha)][,-c("cost_ha")],

    rbindlist(use.names=T,list(
       HPD_FARM_COST_QUANTILES_globiom_domain[YEAR=="2014-2020" & TF14=="all TFs" & NUTS.res=="EU" & cost=="all costs",.(GLOBIOM_Species,CROPTECH="LI",cost_ha=LI)],
       HPD_FARM_COST_QUANTILES_globiom_domain[YEAR=="2014-2020" & TF14=="all TFs" & NUTS.res=="EU" & cost=="all costs",.(GLOBIOM_Species,CROPTECH="HI",cost_ha=HI)],
       HPD_FARM_COST_QUANTILES_globiom_domain[YEAR=="2014-2020" & TF14=="all TFs" & NUTS.res=="EU" & cost=="all costs",.(GLOBIOM_Species,CROPTECH="IR",cost_ha=IR)]
    )),

    by=c("GLOBIOM_Species","CROPTECH"), all.x=T
  )
))
tmp5[is.na(source) & !is.na(cost_ha),source:="EU/2020"]



#Normalize for different CROPTECH. If in a cell (NUTS2+crop+year) there are more than one technology present, use the Output_value ratios to correct.
# Take as truth the most intensive technology, i.e. IR > HI > LI > SS

croptech_priority = c("IR" = 4L, "HI" = 3L, "LI" = 2L, "SS" = 1L)

# One GLOBIOM_NUTS_ID can map to multiple FADN NUTS2 rows, creating identical duplicates;
# all cost/outval lookups are at GLOBIOM_NUTS_ID level so duplicates carry no new information.
tmp5 = unique(tmp5, by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH"))

tmp6 = rbindlist(lapply(
  split(copy(tmp5), by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species")),
  function(cell) {
    cell[, cost_ha.new := cost_ha]
    tech_order = names(sort(croptech_priority[cell$CROPTECH], decreasing = TRUE))
    for (i in seq_along(tech_order)[-length(tech_order)]) {
      upper = cell[CROPTECH == tech_order[i]]
      if (is.na(upper$cost_ha)) next
      cell[
        CROPTECH == tech_order[i + 1L] &
          is.na(cost_ha) &
          !is.na(outval.perha) & upper$outval.perha > 0 & 
          (cost_ha/upper$cost_ha)<(outval.perha/upper$outval.perha),
        cost_ha.new := upper$cost_ha * (outval.perha / upper$outval.perha)
      ]
    }
    cell
  }
))

tmp6[cost_ha.new!=cost_ha,source:=paste0(source,"+adj_outval_ratio")]
tmp6[,cost_ha:=NULL]
setnames(tmp6,"cost_ha.new","cost_ha")


GLOBIOM_COSTS_2020 = copy(tmp6)


EXCEL.list[["GLOBIOM_COSTS_2020"]] = list(

  "Source of cost_ha" = GLOBIOM_COSTS_2020[,.N,by=source],

  "Source of cost_ha (details)" = dcast(GLOBIOM_COSTS_2020,NUTS0+source~GLOBIOM_Species,value.var="source",length),

  "NUTS0 and Crops with still cost_ha==NA" = dcast(GLOBIOM_COSTS_2020[is.na(cost_ha)],NUTS0~GLOBIOM_Species,value.var="source",length),

  "Ratios of cost/ha to outval/ha" =  GLOBIOM_COSTS_2020[,as.list(quantile(cost_ha/outval.perha,na.rm=T)),by=GLOBIOM_Species]

)




## [GLOBIOM_COSTS] ----
#' ------------------------------------------------------------------------------
#' The GLOBIOM costs for all years

#the index of the output value; year2020=100
tmp1 = merge(
  GLOBIOM_OUTVAL[,.(outval.perha=sum(Output_value)/sum(Area)),by=.(GLOBIOM_Species,GLOBIOM_NUTS_ID,YEAR)],
  GLOBIOM_OUTVAL[YEAR==2020,.(outval.perha.2020=sum(Output_value)/sum(Area)),by=.(GLOBIOM_Species ,GLOBIOM_NUTS_ID)],
  by=c("GLOBIOM_NUTS_ID","GLOBIOM_Species")
)

tmp1[,outval.index:=outval.perha/outval.perha.2020]

EXCEL.list[["GLOBIOM_COSTS"]] = list(
 "Output value ratios distibution (yearX/year2020)" = tmp1[,as.list(quantile(outval.index)),by=GLOBIOM_Species]


)

#Now get the costs of 2020 and apply the indices
tmp2 = rbindlist(use.names = T,list(

  #2000
  merge(
    GLOBIOM_COSTS_2020[,.(GLOBIOM_NUTS_ID,GLOBIOM_Species,CROPTECH,cost_ha,source)],
    tmp1[YEAR==2000],
    by=c("GLOBIOM_NUTS_ID","GLOBIOM_Species")
  )[, cost_ha:= cost_ha*outval.index][],

  #2010
  merge(
    GLOBIOM_COSTS_2020[,.(GLOBIOM_NUTS_ID,GLOBIOM_Species,CROPTECH,cost_ha,source)],
    tmp1[YEAR==2010],
    by=c("GLOBIOM_NUTS_ID","GLOBIOM_Species")
  )[, cost_ha:= cost_ha*outval.index][],

  #2020
  merge(
    GLOBIOM_COSTS_2020[,.(GLOBIOM_NUTS_ID,GLOBIOM_Species,CROPTECH,cost_ha,source)],
    tmp1[YEAR==2020],
    by=c("GLOBIOM_NUTS_ID","GLOBIOM_Species")
  )[, cost_ha:= cost_ha*outval.index][]



))


GLOBIOM_COSTS = merge(
  GLOBIOM_OUTVAL,
  tmp2[,.(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH,  cost_ha,     source,  YEAR)],
  by=c("YEAR","GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH"),
  all.x=T
)


## [GLOBIOM_COSTS_SHIFTED_1] ----
#' ------------------------------------------------------------------------------
#' the order for the production value per hectare should be IR>HI>LI>SS
#' If this is not the case then, <TODO: what do we do?>
#' 
#' 
#' the estimated costs per ha for each NUTS2, summed across all cost types for a given crop and production system, should not exceed the value of production per ha.
#' Total cost/ha per crop (summed across cost types) should follow SS < LI < HI < IR.
#' How we correct? 
#'  First we check the order. If the order is not correct

tmp1 = copy(GLOBIOM_COSTS)[,outval.perha:=Output_value/Area][]
tmp1[,CROPTECH:=factor(CROPTECH,c("SS","LI","HI","IR"))]
tmp1[,cost_perha.shifted_1:=copy(cost_ha)]
tmp1[,cost_perha.source:="original"]


#check that cost/ha is < than production value/ha and correct (make cost/ha 5% less than the prodval)
# tmp1[,valid.cost_prodval:=ifelse(cost_perha.shifted_1<outval.perha,T,F)]
# tmp1[valid.cost_prodval==F,cost_perha.shifted_1:=0.95*outval.perha]
# tmp1[valid.cost_prodval==F,cost_perha.source:="cost_prodval_corrected"]

tmp1[,cost_ha_to_outval_ha:=cost_ha/outval.perha]

# Check that output value/ha follows SS < LI < HI < IR per YEAR x GLOBIOM_NUTS_ID x GLOBIOM_Species
tmp2 = dcast(
  tmp1,
  YEAR + GLOBIOM_NUTS_ID + GLOBIOM_Species ~ CROPTECH,
  value.var = c("cost_perha.shifted_1","cost_ha_to_outval_ha","outval.perha","source")
)

setnames(tmp2,c("cost_perha.shifted_1_SS", "cost_perha.shifted_1_LI", "cost_perha.shifted_1_HI", "cost_perha.shifted_1_IR"),
c("SS","LI","HI","IR"))



tmp2[, valid.order.cost_ha := (is.na(SS) | is.na(LI) | SS <= LI) &
               (is.na(LI) | is.na(HI) | LI <= HI) &
               (is.na(HI) | is.na(IR) | HI <= IR)]

tmp2[, valid.order.outval_ha := (is.na(outval.perha_SS) | is.na(outval.perha_LI) | outval.perha_SS <= outval.perha_LI) &
               (is.na(outval.perha_LI) | is.na(outval.perha_HI) | outval.perha_LI <= outval.perha_HI) &
               (is.na(outval.perha_HI) | is.na(outval.perha_IR) | outval.perha_HI <= outval.perha_IR)]

EXCEL.list[["GLOBIOM_COSTS_SHIFTED_1"]] = list(

  "Status of order of output value/ha for the different CROPTECH (TRUE=order is valid/FALSE=order not valid)" = dcast(tmp2,YEAR~valid.order.outval_ha,value.var="valid.order.outval_ha",length),

  "Status of order of cost/ha for the different CROPTECH (TRUE=order is valid/FALSE=order not valid)" = dcast(tmp2,YEAR~valid.order.cost_ha,value.var="valid.order.cost_ha",length),

  "Cases where output value/ha has the wrong order, i.e. not SS<LI<HI<IR" = tmp2[valid.order.outval_ha==F,.(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species,outval.perha_SS,outval.perha_LI,outval.perha_HI,outval.perha_IR)]

)



# Correct the order: cascade from highest intensity downward so each fix feeds into the next
# 
tmp3 = copy(tmp2)

tmp3[,":="( ratio_HI_IR=CONFIG$croptech_ratios[["HI_IR"]],
            ratio_LI_HI=CONFIG$croptech_ratios[["LI_HI"]], 
            ratio_SS_LI=CONFIG$croptech_ratios[["SS_LI"]]
            )]


# Ratio-based correction: We start form IR > HI > LI > SS
tmp3[is.na(IR) & !is.na(HI),":="(source_IR="from HI",IR=HI/ratio_HI_IR)]
tmp3[is.na(HI) & !is.na(IR),":="(source_HI="from IR",HI=IR*ratio_HI_IR)]

tmp3[is.na(LI),":="(source_LI="from HI", LI=HI*ratio_LI_HI)]

tmp3[is.na(SS), ":="(source_SS="from LI", SS=LI*ratio_SS_LI)]




#Convert to the GLOBIOM_OUTVAL format
tmp4 = rbindlist(use.names = T,list(
      tmp3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH="SS", cost_ha.shifted_1=SS, source=source_SS )],
      tmp3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH="LI", cost_ha.shifted_1=LI, source=source_LI )],
      tmp3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH="HI", cost_ha.shifted_1=HI, source=source_HI )],
      tmp3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH="IR", cost_ha.shifted_1=IR, source=source_IR )]
  ))



GLOBIOM_COSTS_SHIFTED_1 = merge(
  tmp1[,.(YEAR,GLOBIOM_NUTS_ID,GLOBIOM_Species,CROPTECH,NUTS0,Area,Production,Yield,NUTS2,REGION,Price,Output_value,outval.perha)], 
  tmp4, 
  by = c("YEAR", "GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH"), 
  all.y = TRUE
)




## [GLOBIOM_COSTS_SHIFTED_2] ----
#' ------------------------------------------------------------------------------
#' For each NUTS2, summed across all cost types for a given crop AND summed across all production systems, should not exceed the value of production per ha.

tmp1 = copy(GLOBIOM_COSTS_SHIFTED_1)

# Compute area-weighted total cost and total output value per NUTS2 x YEAR x Species
tmp2 = tmp1[, .(
  total_cost   = sum(cost_ha.shifted_1 * Area, na.rm = TRUE),
  total_outval = sum(Output_value, na.rm = TRUE)
), by = .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species)]

tmp2[, valid.cost_total := total_cost <= total_outval]
tmp2[, scale_factor := ifelse(!valid.cost_total & total_cost > 0,
                               (0.95 * total_outval) / total_cost,
                               1.0)]

tmp3 = merge(
  tmp1,
  tmp2[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, valid.cost_total, scale_factor)],
  by = c("YEAR", "GLOBIOM_NUTS_ID", "GLOBIOM_Species"),
  all.x = TRUE
)

tmp3[, cost_total.perha.shifted_2 := cost_ha.shifted_1 * scale_factor]
tmp3[scale_factor < 1, source := paste0(source,"+aggr_cost_corr")]


GLOBIOM_COSTS_SHIFTED_2 = copy(tmp3)[,-c("valid.cost_total","scale_factor")]

EXCEL.list[["GLOBIOM_COSTS_SHIFTED_2"]] = list(

  "Status of total cost vs total output value per NUTS2 x YEAR x Species (TRUE=total cost <= total output value/FALSE=total cost > total output value)" = dcast(tmp2,YEAR~valid.cost_total,value.var="valid.cost_total",length),

  "Cases where total cost > total output value" = tmp2[valid.cost_total==F,.(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species,total_cost,total_outval,scale_factor)]

)



## [GLOBIOM_COSTS_SHIFTED_3] ----
#' ------------------------------------------------------------------------------
#' Looking at the EU-wide range for a given crop/production system combination (e.g. wheat, low-input rainfed), 
#' the minimum and maximum NUTS2 estimates should not exceed the EU median by more than a factor of CONFIG$max_ratio_across_eu.
#' In order to correct, trim the higher value to have the factor of X
#' In case there is a single correction for NUTS2xCROP, shift the distribution of all CROPTECH

tmp1 = copy(GLOBIOM_COSTS_SHIFTED_2)

# EU-wide average per YEAR x Species x CROPTECH
tmp2 = tmp1[, .(
  eu_avg = median(cost_total.perha.shifted_2, na.rm = TRUE)
), by = .(YEAR, GLOBIOM_Species, CROPTECH)]


tmp3 = merge(tmp1, tmp2, by = c("YEAR", "GLOBIOM_Species", "CROPTECH"), all.x = TRUE)

tmp3[, cost_total.perha.shifted_3 := cost_total.perha.shifted_2]

# Trim: cap values more than CONFIG$max_ratio_across_eu above EU average; 
tmp3[!is.na(eu_avg) & cost_total.perha.shifted_3 > CONFIG$max_ratio_across_eu * eu_avg,
     cost_total.perha.shifted_3 := CONFIG$max_ratio_across_eu * eu_avg]

tmp3[, valid.eu_range := cost_total.perha.shifted_2 == cost_total.perha.shifted_3]
tmp3[valid.eu_range == FALSE, source := paste0(source,"+eu_range_corr")]



GLOBIOM_COSTS_SHIFTED_3 = copy(tmp3)[,-c("eu_avg","valid.eu_range")]


EXCEL.list[["GLOBIOM_COSTS_SHIFTED_3"]] = list(

  "Status of EU range cap per YEAR (TRUE=within ratio/FALSE=capped)" = dcast(tmp3, YEAR ~ valid.eu_range, value.var = "valid.eu_range", length),

  "Cases where cost/ha exceeded EU median x max_ratio_across_eu and was capped" = tmp3[valid.eu_range == FALSE, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, cost_total.perha.shifted_2, eu_avg, cost_total.perha.shifted_3)]

)



## [GLOBIOM_COSTS_FINAL] ----
#' ------------------------------------------------------------------------------
#' Until now, we have estimated the total cost per ha.
#' Now we are going to adjust the individual cost categories (e.g. seeds, fertilizers, etc.) so that their sum equals the total cost per ha.
#' For this, we are going to take the quantiles of the individual cost categories and assing it to the CROPTECH (e.g. q05=SS, q25=LI, q50=HI, q75=IR).
#' For SS, we wil use the CONFIG$croptech_ratios[["SS_LI"]] to infer the SS cost of each individual category.
#' Finally, we will scale the individual cost categories so that their sum equals the total cost per ha.

#Individual cost-category quantiles at NUTS2/2020 (mirrors the geo mapping of GLOBIOM_COSTS_2020, but kept per "cost" category)
tmp1 = merge(
  HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2020" & TF14 == "all TFs" & NUTS.res == "NUTS2" & cost != "all costs"],
  data.table(openxlsx::read.xlsx(file.path(CONFIG$external_data_dir, "FADN_GLOBIOM_mappings.xlsx"), sheet = "nuts2_FADN_to_GLOBIOM"))[, .(nuts = FADN_NUTS2, GLOBIOM_NUTS_ID)],
  by = "nuts"
)[, .(LI = weighted.mean(LI, N), HI = weighted.mean(HI, N), IR = weighted.mean(IR, N)),
  by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species, cost)]
tmp1[, source := "NUTS2/2020"]

#Fallback 1: individual cost-category quantiles at NUTS0/2014-2020, for cells with no NUTS2/2020 data
tmp2 = HPD_FARM_COST_QUANTILES_globiom_domain[YEAR == "2014-2020" & TF14 == "all TFs" & NUTS.res == "NUTS0" & cost != "all costs",
  .(NUTS0 = nuts, GLOBIOM_Species, cost, LI, HI, IR)]
tmp2[, source := "NUTS0/2014-2020"]

#Fallback 2: EU-wide 2020 individual cost-category quantiles. HPD_FARM_COST_QUANTILES_globiom_domain only has EU rows for "all costs",
#so we compute them here directly from HPD_FARM_COST_RESULTS_globiom_domain, the same way HPD_FARM_COST_QUANTILES_globiom_domain does for "all costs" at EU level.
tmp3 = HPD_FARM_COST_RESULTS_globiom_domain[cost != "all costs" & YEAR == "2020", .(
    LI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["LI"]], na.rm = TRUE),
    HI = quantile(value, CONFIG$maps_globiomt_to_fadnq[["HI"]], na.rm = TRUE),
    IR = quantile(value, CONFIG$maps_globiomt_to_fadnq[["IR"]], na.rm = TRUE)
  ), by = .(GLOBIOM_Species, cost)]
tmp3[, source := "EU/2020"]

#Grid of all GLOBIOM_NUTS_ID x GLOBIOM_Species cells (from the final total costs) crossed with every individual (GLOBIOM) cost category
cost_categories = unique(HPD_FARM_COST_RESULTS_globiom_domain[cost != "all costs"]$cost)

tmp4 = unique(GLOBIOM_COSTS_SHIFTED_3[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species)]
)[, .(cost = cost_categories), by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species)]
tmp4[,NUTS0:=substr(GLOBIOM_NUTS_ID,1,2)]

#Cascade: NUTS2/2020 -> NUTS0/2014-2020 -> EU/2020
tmp5 = merge(tmp4, tmp1, by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species", "cost"), all.x = TRUE)

tmp6 = merge(
  tmp5[is.na(LI), -c("LI", "HI", "IR", "source")],
  tmp2,
  by = c("NUTS0", "GLOBIOM_Species", "cost"), all.x = TRUE
)

tmp7 = rbindlist(use.names = T, list(tmp5[!is.na(LI)], tmp6))

tmp8 = merge(
  tmp7[is.na(LI), -c("LI", "HI", "IR", "source")],
  tmp3,
  by = c("GLOBIOM_Species", "cost"), all.x = TRUE
)

tmp9 = rbindlist(use.names = T, list(tmp7[!is.na(LI)], tmp8))

#Derive SS from LI using the SS_LI ratio (SS is never directly observed as a quantile)
tmp9[, ":="(SS = LI * CONFIG$croptech_ratios[["SS_LI"]], source_SS = paste0(source, "+from_LI(SS_LI ratio)"))]

#Reshape to one row per CROPTECH
tmp10 = rbindlist(use.names = T, list(
  tmp9[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species, cost, CROPTECH = "SS", cost_ha.raw = SS, source = source_SS)],
  tmp9[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species, cost, CROPTECH = "LI", cost_ha.raw = LI, source)],
  tmp9[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species, cost, CROPTECH = "HI", cost_ha.raw = HI, source)],
  tmp9[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species, cost, CROPTECH = "IR", cost_ha.raw = IR, source)]
))

#Share of each cost category within its GLOBIOM_NUTS_ID x GLOBIOM_Species x CROPTECH cell
tmp10[, share := cost_ha.raw / sum(cost_ha.raw, na.rm = TRUE), by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH)]

#Scale the shares onto the final total cost/ha (all years), so that the categories sum to the total by construction
tmp11 = merge(
  GLOBIOM_COSTS_SHIFTED_3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, NUTS0, Area, Production, Yield, NUTS2, REGION, Price, Output_value, outval.perha, source, cost_total.perha = cost_total.perha.shifted_3)],
  tmp10[, .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, cost, share, source_share = source)],
  by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH"),
  allow.cartesian = TRUE
)
tmp11[, cost_ha := cost_total.perha * share]

GLOBIOM_COSTS_FINAL = rbindlist(use.names = T, list(

  tmp11[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, cost, cost_ha)],

  GLOBIOM_COSTS_SHIFTED_3[, .(YEAR, GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH,  cost = "all costs", cost_ha = cost_total.perha.shifted_3)]

))

GLOBIOM_COSTS_FINAL[,NUTS0:=substr(GLOBIOM_NUTS_ID,1,2)]


EXCEL.list[["GLOBIOM_COSTS_FINAL"]] = list(

  "Mean Cost per crop and croptech (year 2020)" = dcast(
    GLOBIOM_COSTS_FINAL[YEAR==2020 & cost=="all costs",
  .(cost_ha.mean=mean(cost_ha,na.rm=T)),by=.(GLOBIOM_Species,CROPTECH)],
  GLOBIOM_Species~CROPTECH,value.var="cost_ha.mean"
  ),

  "Source of category quantiles (before scaling to the total)" = tmp10[, .N, by = .(source, CROPTECH)],

  "Check: sum of category cost_ha vs total cost_ha (YEAR-2020)" =
    merge(
      GLOBIOM_COSTS_FINAL[YEAR == 2020 & cost != "all costs", .(sum_categories = sum(cost_ha, na.rm = TRUE)), by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH)],
      GLOBIOM_COSTS_FINAL[YEAR == 2020 & cost == "all costs", .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, total = cost_ha)],
      by = c("GLOBIOM_NUTS_ID", "GLOBIOM_Species", "CROPTECH")
    )[, diff := sum_categories - total][],

  "Distribution of category shares (by cost and CROPTECH)" = tmp10[, as.list(quantile(share, na.rm = TRUE)), by = .(cost, CROPTECH)],

  "Cases with no quantile at all for a cost category (share==NA)" = dcast(tmp10[is.na(share)], GLOBIOM_Species + CROPTECH ~ cost, value.var = "share", length)

)



# ## [GLOBIOM_COSTS_PHYSICAL_QUANTITIES] ----
# #' ------------------------------------------------------------------------------
# #' Convert the costs to physical quantities (kg/ha)
# #' Disabled: depends on the phase3 / global-agricost prices, which are not wired up yet.
#
# #Get the prices from the phase3 data
# tmp1 = PHASE3_DATA[!is.na(Price) & Price > 0, .(GLOBIOM_Species, Price)]
#
# # TODO after getting the sources of the prices



## NUTS2 maps - mean total cost per crop ----
#' ------------------------------------------------------------------------------
#' For each crop, map the mean total cost per ha (all costs) by NUTS2, faceted by CROPTECH (2020).
#' Shows the actual magnitude (EUR/ha) of GLOBIOM_COSTS_FINAL.

NUTS_SHP = sf::st_read(file.path(CONFIG$external_data_dir, "gis", "NUTS_RG_20M_2016_3035.shp", "NUTS_RG_20M_2016_3035.shp"), quiet = TRUE)
NUTS_SHP0 = NUTS_SHP[NUTS_SHP$LEVL_CODE == 0, ]

map_xlim = c(2200000, 7150000)
map_ylim = c(1380000, 5500000)

tmp1 = GLOBIOM_COSTS_FINAL[YEAR == 2020 & cost == "all costs", .(cost_ha.mean = mean(cost_ha, na.rm = TRUE)), by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH)]
tmp1[, CROPTECH := factor(CROPTECH, levels = c("SS", "LI", "HI", "IR"))]

for (crop_i in sort(unique(tmp1$GLOBIOM_Species))) {

  tmp2 = tmp1[GLOBIOM_Species == crop_i, .(NUTS_ID = GLOBIOM_NUTS_ID, CROPTECH, value = cost_ha.mean)]

  tmp3 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp2$NUTS_ID), "NUTS_ID"], tmp2, by = "NUTS_ID")

  p = ggplot(tmp3) +
    geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
    geom_sf(aes(fill = value), color = "white", linewidth = 0.1) +
    coord_sf(xlim = map_xlim, ylim = map_ylim) +
    scale_fill_gradient(name = "EUR/ha", low = "#cde2fb", high = "#0d366b", na.value = "grey80") +
    facet_wrap(~CROPTECH, drop = FALSE) +
    ggtitle(paste0(crop_i, " - mean total cost per ha (all costs, 2020)")) +
    theme_void() +
    theme(plot.background = element_rect(fill = "white", color = NA))

  PLOT.list[[paste0("results_all_costs_", crop_i)]] = p

}


## NUTS2 maps - mean cost per crop and cost type ----
#' ------------------------------------------------------------------------------
#' For each crop and individual cost category, map the mean cost per ha by NUTS2, faceted by CROPTECH (2020).

tmp1 = GLOBIOM_COSTS_FINAL[YEAR == 2020 & cost != "all costs", .(cost_ha.mean = mean(cost_ha, na.rm = TRUE)), by = .(GLOBIOM_NUTS_ID, GLOBIOM_Species, CROPTECH, cost)]
tmp1[, CROPTECH := factor(CROPTECH, levels = c("SS", "LI", "HI", "IR"))]

combos = unique(tmp1[, .(GLOBIOM_Species, cost)])

for (i in seq_len(nrow(combos))) {

  crop_i = combos$GLOBIOM_Species[i]
  cost_i = combos$cost[i]

  tmp2 = tmp1[GLOBIOM_Species == crop_i & cost == cost_i, .(NUTS_ID = GLOBIOM_NUTS_ID, CROPTECH, value = cost_ha.mean)]

  tmp3 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp2$NUTS_ID), "NUTS_ID"], tmp2, by = "NUTS_ID")

  p = ggplot(tmp3) +
    geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
    geom_sf(aes(fill = value), color = "white", linewidth = 0.1) +
    coord_sf(xlim = map_xlim, ylim = map_ylim) +
    scale_fill_gradient(name = "EUR/ha", low = "#cde2fb", high = "#0d366b", na.value = "grey80") +
    facet_wrap(~CROPTECH, drop = FALSE) +
    ggtitle(paste0(crop_i, " - mean ", cost_i, " cost per ha (2020)")) +
    theme_void() +
    theme(plot.background = element_rect(fill = "white", color = NA))

  PLOT.list[[paste0("results_", cost_i, "_", crop_i)]] = p

}



# Save data ----
#' ------------------------------------------------------------------------------



## Saving estimates and results ----
#' ------------------------------------------------------------------------------


saveRDS(HPD_FARM_COST_RESULTS, file.path(CONFIG$database_dir, CONFIG$save_folder, "HPD_FARM_COST_RESULTS.RDS"))  #The farm level vost results
saveRDS(HPD_FARM_COST_QUANTILES_globiom_domain, file.path(CONFIG$database_dir, CONFIG$save_folder, "HPD_FARM_COST_QUANTILES_globiom_domain.RDS"))

saveRDS(GLOBIOM_COSTS_FINAL, file.path(CONFIG$database_dir, CONFIG$save_folder, "GLOBIOM_COSTS_FINAL.RDS"))

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, "_collected_results.xlsx"))


## Saving maps ----
#' ------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "maps"), showWarnings = FALSE)

for (plot_name in names(PLOT.list)) {
  ggsave(
    filename = file.path(CONFIG$database_dir, CONFIG$save_folder, "maps", paste0(plot_name, ".png")),
    plot = PLOT.list[[plot_name]],
    width = 14, height = 10, dpi = 150, bg = "white"
  )
}
