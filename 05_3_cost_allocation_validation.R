#'------------------------------------------------------------------------------
#'
#' The purpose of this file is to compare the cost allocation results with the validation data on the external folder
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

PLOT.list=list()



##..[CONFIG] Any other script configuration not in parameters ----


CONFIG = list(
  #Where the database folder is
  database_dir = "E:/iiasa_fadn/database",

  #what is the directory to load the data
  load_folder =  "05_cost_allocation",

  #what is the directory to save the data from this step
  save_folder =  "05_cost_allocation",

  #Validation data path
  validation_path = "E:/iiasa_fadn/external_data/validation_data_v2.xlsx",

  #Where to save a report file of this step
  report_file="_validation_report.xlsx",

  #' The years we did allocation estimations. It should be the same as in the file 05_1_cost_allocation_prepare_data.R. 
  years = list(
    "2020" = c(2020),
    "2014-2020" = c(2014:2020)
  ),

  #' Map of the years of the estimations to the years in the validation data. 
  #' Name of the list is the year in ifmcap estimation data (year column) and the value is the year(s) in the validation data (year column). 
  years_map = list(
    "2014-2020"= c("2015-2019","2016","2014","2015","2016","2017","2018","2019"),
    "2020" = c("2019/20")
  ),

  #' Map of the costs in the estimations to the costs in the validation data.
  #' Name of the list is the cost in ifmcap estimation data (cost column) and the value is the cost(s) in the validation data (cost column).
  costs_map = list(
    "ISED_V" = c("var_costs_seeds_and_planting_stock","aggr_cost_seed"),
    "IPROT_V"= c("var_costs_pesticides","var cost plant protection","aggr_cost_plant_protection"),
    "LABOR_VALUE" = c("var cost labor","aggr_cost_personnel"),
    "IFERT_V" = c("var cost fertilizer","var_costs_fertilisers","aggr_cost_fertilizer"),
    "ICRPOTH_V" = c("var_costs_others","var cost other","aggr_cost_other")
  ),

  #' Map of the nuts codes of the estimations to the nuts codes in the validation data.
  #' NAme of the list is the country in ifmcap estimation data (NUTS0 column) and hte value is the nuts code(s) in the validation data (country column).
  nuts_map = list(
    "AT" = c("AUT"),
    "CZ" = c("CZE"),
    "DE" = c("GER"),
    "ES" = c("ESP")
  ),

  #' Map of the activities in the estimations to the activities in the validation data.
  #' Name of the list is the activity in IFMCAP and and the value is the activity in the validation data (activity column).
  activity_map = list(
    "CBRL"=c("Barley","Winter barley","Spring barley"),
    "CWHTD" = c("Durum wheat"),
    "CWHTC" = c("Wheat","Winter wheat","Spring wheat","Common wheat and spelt"),
    "CRYE" = c("Rye"),
    "CPOT" = c("Potatoes"),
    "COAT" = c("Oats"),
    "CSUGBT" = c("Sugarbeets"),
    "CCOTN" = c("Cotton"),
    "CRAPE" = c("Rapeseed"),
    "CSOYA" = c("Soya")
  ),

  ifmcap_cost_text = list(
    "ISED_V" = "Seed and planting stock",
    "IPROT_V"= "Pesticides",
    "LABOR_VALUE" = "Labor",
    "IFERT_V" = "Fertilizer",
    "ICRPOTH_V" = "Other costs",
    "ICNTR_V" = "Contract work",
    "IHFULS_V" = "Fuel and lubricants",
    "IWATR_V" = "Water",
    "LABOR_VALUE" = "Labor"
  ),

  TF14_to_keep = c("15","16")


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




#Load data ----
#'------------------------------------------------------------------------------

## [TABLE_AB] ----
#'------------------------------------------------------------------------------
tmp1 =  readRDS(file.path(CONFIG$database_dir,"04_impute","TABLE_AB.RDS"))[order(YEAR,decreasing = T)]

TABLE_AB = list()

for(y in names(CONFIG$years)) {
  
  TABLE_AB = rbindlist(use.names = T,list(
    
    TABLE_AB,
    tmp1[YEAR%in%CONFIG$years[[y]]][,.(YEAR=y,NUTS0=head(NUTS0,1),NUTS2=head(NUTS2,1),NUTS1=head(NUTS1,1),
                                       TF14=head(TF14,1),TF8=head(TF8,1),SIZ6=head(SIZ6,1),SIZC=head(SIZC,1),
                                       ORGANIC=head(ORGANIC,1),SYS02=head(SYS02,1)),by=ID]
    
  ))
  
}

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



## [COST_ESTIMATES] ----
#'------------------------------------------------------------------------------
#' Average values for NUTS0,NUTS1,NUTS2
tmp1 = read_from_many_gdxs(
  symbol = "report_farm",
  gdxfile_patt = paste0(CONFIG$database_dir,"/",CONFIG$load_folder,"/results*.gdx"),
  custom_colnames = c("ID","variable","YEAR","cost","crop"),
  filters = list(variable = c("unit_cost_corr"))
)$DATA

tmp1 = merge(
  tmp1,TABLE_AB,
  by=c("ID","YEAR")
)

tmp1 = tmp1[TF14 %in% CONFIG$TF14_to_keep]


COST_ESTIMATES = rbindlist(use.names = T,list(
  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS0"),
  by=.(YEAR,cost,crop,nuts=NUTS0,TF14)],
  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS1"),
  by=.(YEAR,cost,crop,nuts=NUTS1,TF14)],
  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS2"),
  by=.(YEAR,cost,crop,nuts=NUTS2,TF14)],

  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS0",TF14="all TFs"),
  by=.(YEAR,cost,crop,nuts=NUTS0)],
  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS1",TF14="all TFs"),
  by=.(YEAR,cost,crop,nuts=NUTS1)],
  tmp1[,.(mean.val=mean(value),sd.val=sd(value),q25=quantile(value,0.25),q50=quantile(value,0.5),q75=quantile(value,0.75),N=.N,NUTS.res="NUTS2",TF14="all TFs"),
  by=.(YEAR,cost,crop,nuts=NUTS2)]

))

COST_ESTIMATES = merge(
  COST_ESTIMATES,
  ifmcapRtools::list_flat_to_DT(CONFIG$ifmcap_cost_text, c("cost.text","cost")),
  by = "cost"
)



## [VALIDATION_DATA] ----
#'------------------------------------------------------------------------------
tmp1 = data.table(
  openxlsx::read.xlsx(file.path(CONFIG$validation_path), 
  sheet = "validation_data_v2")
)

tmp2 = merge(
  tmp1,
  ifmcapRtools::list_flat_to_DT(CONFIG$activity_map, c( "activity", "activity_ifmcap")),
  by = "activity"
)

tmp3 = merge(
  tmp2,
  ifmcapRtools::list_flat_to_DT(CONFIG$years_map, c( "year", "year_ifmcap")),
  by = "year"
)

tmp4 = merge(
  tmp3,
  ifmcapRtools::list_flat_to_DT(CONFIG$nuts_map, c( "country", "NUTS0")),
  by = "country"
)

VALIDATION_DATA = merge(
  tmp4,
  ifmcapRtools::list_flat_to_DT(CONFIG$costs_map, c( "item", "cost_ifmcap")),
  by = "item"
)


EXCEL.list[["VALIDATION_DATA"]] = list(
  "Number of data points per NUTS0 and activity" = dcast(VALIDATION_DATA[,.(N=.N),by=.(NUTS0, activity_ifmcap)], NUTS0 ~ activity_ifmcap, value.var = "N",fill = 0),
  "Number of data points per NUTS0 and cost" = dcast(VALIDATION_DATA[,.(N=.N),by=.(NUTS0,cost_ifmcap)], NUTS0 ~ cost_ifmcap, value.var = "N",fill = 0),
  "Number of data points per NUTS0 and year" = dcast(VALIDATION_DATA[,.(N=.N),by=.(NUTS0,year_ifmcap)], NUTS0 ~ year_ifmcap, value.var = "N",fill = 0),
  "Number of data points per NUTS0-nuts_code combination" = VALIDATION_DATA[,.(N=.N),by=.(NUTS0,nuts_code)]
)



# Analysis -----
#'------------------------------------------------------------------------------


## Cost per hectare against benchmark -----
#'------------------------------------------------------------------------------

EXCEL.list[["Cost per hectare against benchmark"]]  = rbindlist(use.names = T,list(
  merge(
    COST_ESTIMATES[NUTS.res=="NUTS0"],
    VALIDATION_DATA[region_type=="NUTS0",.(benchmark=mean(value),benchmark.N=.N),by=.(year_ifmcap,cost_ifmcap,activity_ifmcap,nuts_code)],
    by.x=c("YEAR","cost","crop","nuts"),
    by.y=c("year_ifmcap","cost_ifmcap","activity_ifmcap","nuts_code")
  )[,NUTS.res:="NUTS0"],
  merge(
    COST_ESTIMATES[NUTS.res=="NUTS1"],
    VALIDATION_DATA[region_type=="NUTS1",.(benchmark=mean(value),benchmark.N=.N),by=.(year_ifmcap,cost_ifmcap,activity_ifmcap,nuts_code)],
    by.x=c("YEAR","cost","crop","nuts"),
    by.y=c("year_ifmcap","cost_ifmcap","activity_ifmcap","nuts_code")
  )[,NUTS.res:="NUTS1"],
  merge(
    COST_ESTIMATES[NUTS.res=="NUTS2"],
    VALIDATION_DATA[region_type=="NUTS2",
    .(benchmark=mean(value),benchmark.N=.N),
    by=.(year_ifmcap,cost_ifmcap,activity_ifmcap,nuts_code)],
    by.x=c("YEAR","cost","crop","nuts"),
    by.y=c("year_ifmcap","cost_ifmcap","activity_ifmcap","nuts_code")
  )[,NUTS.res:="NUTS2"]
))


## Plot: Cost per hectare vs benchmark (NUTS0) ----
#'------------------------------------------------------------------------------
tmp1 = EXCEL.list[["Cost per hectare against benchmark"]][NUTS.res == "NUTS0" & TF14 == "all TFs"]

PLOT.list[["hpd_vs_benchmark_NUTS0"]] = ggplot(tmp1, aes(x = benchmark, y = q50)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "grey40") +
  geom_point(aes(color = nuts, shape = YEAR), size = 2.5, alpha = 0.85) +
  geom_errorbar(aes(ymin = q25, ymax = q75, color = nuts), alpha = 0.35, width = 0) +
  facet_wrap(~ cost, scales = "free", ncol = 3) +
  labs(
    title = "Cost per Hectare: Estimates vs Benchmark (NUTS0, all farm types)",
    subtitle = "Dashed line = perfect agreement; bars show IQR of farm-level estimates",
    x = "Benchmark [EUR/ha]",
    y = "Estimate Median [EUR/ha]",
    color = "Country (NUTS0)",
    shape = "Period"
  ) +
  theme_bw(base_size = 10) +
  theme(legend.position = "bottom")


## Plot: Cost per hectare vs benchmark (NUTS2, one plot per cost × crop) ----
#'------------------------------------------------------------------------------
tmp1 = EXCEL.list[["Cost per hectare against benchmark"]][NUTS.res == "NUTS2" & TF14 == "all TFs"]
tmp1[, country := substr(nuts, 1, 2)]

for(cost_val in unique(tmp1$cost)) {
  for(crop_val in unique(tmp1[cost == cost_val]$crop)) {
    tmp2 = tmp1[cost == cost_val & crop == crop_val]
    if(nrow(tmp2) == 0) next

    PLOT.list[[paste0("cph_vs_benchmark_NUTS2_", cost_val, "_", crop_val)]] =
      ggplot(tmp2, aes(x = benchmark, y = mean.val)) +
      geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "grey40") +
      geom_errorbar(aes(ymin = q25, ymax = q75, color = country), alpha = 0.35, width = 0) +
      geom_point(aes(color = country, shape = YEAR), size = 2.5, alpha = 0.85) +
      labs(
        title    = paste0("Cost per Hectare vs Benchmark (NUTS2) — ", cost_val, " / ", crop_val),
        subtitle = "Dashed line = perfect agreement; bars show IQR of farm-level estimates",
        x        = "Benchmark [EUR/ha]",
        y        = "Estimate [EUR/ha]",
        color    = "Country",
        shape    = "Period"
      ) +
      theme_bw(base_size = 10) +
      theme(legend.position = "bottom")
  }
}


# Save data ----
#'------------------------------------------------------------------------------

save_to_excel(EXCEL.list,file.path(CONFIG$database_dir,CONFIG$save_folder,CONFIG$report_file))

ggsave(
  filename = file.path(CONFIG$database_dir, CONFIG$save_folder, "_plot_cph_vs_benchmark_NUTS0.png"),
  plot     = PLOT.list[["cph_vs_benchmark_NUTS0"]],
  width    = 14, height = 9, dpi = 150
)

nuts2_plots = names(PLOT.list)[startsWith(names(PLOT.list), "cph_vs_benchmark_NUTS2_")]
pdf(file.path(CONFIG$database_dir, CONFIG$save_folder, "_plot_cph_vs_benchmark_NUTS2.pdf"),
    width = 10, height = 7)
for(nm in nuts2_plots) print(PLOT.list[[nm]])
dev.off()

