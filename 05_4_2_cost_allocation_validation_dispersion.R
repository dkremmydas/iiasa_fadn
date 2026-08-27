#' ------------------------------------------------------------------------------
#'
#' The purpose of this file is to check the internal dispersion of the GLOBIOM cost estimations
#' (as opposed to `05_4_1`, which validates them against an external benchmark): it flags NUTS2
#' regions whose per-hectare cost estimate is far from the EU-wide "typical" value for that
#' cost category or crop.
#'
#' Details:
#' - For each cost category, and separately for each crop (GLOBIOM_Species), we compute the
#'   EU-wide median across all NUTS2 (`facet_median`).
#' - Each NUTS2's value is then classified by its ratio to that median, using the bands in
#'   `CONFIG$map_extreme_ratio_breaks`/`map_extreme_ratio_labels` (by default: "normal" is
#'   0.5x-2x the median; a NUTS2 below 0.2x or above 5x the median is flagged as extreme).
#' - The results are rendered as choropleth maps (one facet per cost category, one per crop),
#'   colour-coded by this ratio-to-median class, so that outlier NUTS2 are visually obvious.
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

  # what is the directory to save the data from this step
  save_folder = "05_cost_allocation",

  # what is the name of the RDS file to save the cost allocation results
  cost_results_rds = "GLOBIOM_COSTS.RDS",


  # Where to save a report file of this step
  report_file = "validation/_report_5_4_2_dispersion_metrics.xlsx",

  #' Ratio-to-facet-median breaks used to classify NUTS2 values on the maps, to spot extreme regions.
  #' A NUTS2 with value/median inside [0.5,2] is "normal"; below 0.2x or above 5x its facet median is "extreme".
  map_extreme_ratio_breaks = c(0, 0.2, 0.5, 2, 5, Inf),
  map_extreme_ratio_labels = c("< 0.2x median", "0.2x-0.5x median", "0.5x-2x median", "2x-5x median", "> 5x median"),

  #' The years we did allocation estimations. It should be the same as in the file 05_1_cost_allocation_prepare_data.R.
  years = list(
    "2020" = c(2020)
  )
)


# Precedence of configuration (1 is higher, 4 is lower):
# 1. Enviromnment variables (e.g. IIASA_FADN_DATABASE_DIR)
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

immutable_config_keys <- c()

# Read environment variables and update CONFIG
env_vars <- list(
  database_dir = "IIASA_FADN_DATABASE_DIR"
)
for (var in names(env_vars)) {
  if (!Sys.getenv(env_vars[[var]]) == "") {
    CONFIG[[var]] <- Sys.getenv(env_vars[[var]])
    immutable_config_keys = c(immutable_config_keys, var)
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
      if(key %in% immutable_config_keys) {
        next
      }
      CONFIG[[key]] <- value
      immutable_config_keys = c(immutable_config_keys, key)
    }
  }
}



# Parse command-line arguments and update CONFIG
## example: Rscript your_script.R database_dir="your_database_dir" capri_prices="your_capri_prices" save_gdx="your_save_gdx"
args <- commandArgs(trailingOnly = TRUE)

if (length(args) > 0) {
  for (arg in args) {
    if (grepl("=", arg)) {
      key_value <- strsplit(arg, "=")[[1]]
      key <- trimws(key_value[1])
      value <- trimws(key_value[2])
      if(key %in% immutable_config_keys) {
        next
      }
      CONFIG[[key]] <- value
      immutable_config_keys = c(immutable_config_keys, key)
    }
  }
}



#Replace the references to other CONFIG elements in the CONFIG list
for (key in names(CONFIG)) {
  value <- CONFIG[[key]]
  if (is.character(value) && length(value) == 1 && grepl("%.+%", value)) {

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




# Load data ----
#' ------------------------------------------------------------------------------


## [GLOBIOM_COSTS] ----
#' ------------------------------------------------------------------------------
#' The cost allocation results are in the results*.gdx files in the load_folder.
#' We will read the variable "report_farm" and keep only the rows with variable "unit_cost_corr"/

GLOBIOM_COSTS = readRDS(file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$cost_results_rds))




# Analysis -----
#' ------------------------------------------------------------------------------



## NUTS2 maps ----
#' ------------------------------------------------------------------------------
#'  Use the GLOBIOM costs to create maps of NUTS2 for each cost category and each crop for the year 2020.
#' One map per crop, with facets the crop categories
#' Do also one map with all crops together, using the all costs

NUTS_SHP = sf::st_read(file.path(CONFIG$external_data_dir, "gis", "NUTS_RG_20M_2016_3035.shp", "NUTS_RG_20M_2016_3035.shp"), quiet = TRUE)
NUTS_SHP0 = NUTS_SHP[NUTS_SHP$LEVL_CODE == 0, ]

map_xlim = c(2200000, 7150000)
map_ylim = c(1380000, 5500000)

extreme_colors = setNames(
  c("#2166ac", "#86b6ef", "#f0efec", "#efa9a0", "#b2182b"),
  CONFIG$map_extreme_ratio_labels
)

# the "normal" band (0.5x-2x median) is the middle label; anything else is an outlier worth flagging
normal_label = CONFIG$map_extreme_ratio_labels[3]

#One map per crop: facet panel per individual cost category (HI, 2020)
tmp1 = GLOBIOM_COSTS[YEAR == 2020 & CROPTECH == "HI" & cost != "all costs"]

OUTLIERS_BY_COST.list = list()

for (crop_i in sort(unique(tmp1$GLOBIOM_Species))) {

  tmp2 = tmp1[GLOBIOM_Species == crop_i, .(NUTS_ID = GLOBIOM_NUTS_ID, cost, value = cost_ha)]

  #Classify each value against the median of its own facet (cost category), to flag NUTS2 that are extreme relative to their peers
  tmp2[, facet_median := median(value, na.rm = TRUE), by = cost]
  tmp2[, class := cut(value / facet_median,
    breaks = CONFIG$map_extreme_ratio_breaks,
    labels = CONFIG$map_extreme_ratio_labels,
    include.lowest = TRUE
  )]

  #Show the facet's median (EUR/ha) in its strip title, since the color classes are relative to it
  facet_labels_dt = unique(tmp2[, .(cost, facet_median)])
  facet_labels = setNames(sprintf("%s (median=%.0f EUR/ha)", facet_labels_dt$cost, facet_labels_dt$facet_median), facet_labels_dt$cost)

  tmp3 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp2$NUTS_ID), "NUTS_ID"], tmp2, by = "NUTS_ID")

  p = ggplot(tmp3) +
    geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
    geom_sf(aes(fill = class), color = "white", linewidth = 0.1) +
    coord_sf(xlim = map_xlim, ylim = map_ylim) +
    scale_fill_manual(name = "vs cost category median", values = extreme_colors, drop = FALSE, na.value = "grey80") +
    facet_wrap(~cost, labeller = as_labeller(facet_labels)) +
    ggtitle(paste0(crop_i, " - cost per ha by category (HI, 2020)")) +
    theme_void() +
    theme(plot.background = element_rect(fill = "white", color = NA))

  PLOT.list[[paste0("NUTS2 map - ", crop_i)]] = p

  # keep the NUTS2 that are outside the "normal" band, to flag them in the report
  OUTLIERS_BY_COST.list[[crop_i]] = tmp2[class != normal_label, .(
    GLOBIOM_Species = crop_i, cost, NUTS_ID, value, facet_median, ratio_to_median = value / facet_median, class
  )]

}

OUTLIERS_BY_COST = rbindlist(OUTLIERS_BY_COST.list, use.names = TRUE)[order(GLOBIOM_Species, cost, -abs(log(ratio_to_median)))]


#One map with all crops together: facet panel per crop, using the "all costs" total (HI, 2020)
tmp4 = GLOBIOM_COSTS[YEAR == 2020 & CROPTECH == "HI" & cost == "all costs", .(NUTS_ID = GLOBIOM_NUTS_ID, GLOBIOM_Species, value = cost_ha)]

tmp4[, facet_median := median(value, na.rm = TRUE), by = GLOBIOM_Species]
tmp4[, class := cut(value / facet_median,
  breaks = CONFIG$map_extreme_ratio_breaks,
  labels = CONFIG$map_extreme_ratio_labels,
  include.lowest = TRUE
)]

facet_labels_dt = unique(tmp4[, .(GLOBIOM_Species, facet_median)])
facet_labels = setNames(sprintf("%s (median=%.0f EUR/ha)", facet_labels_dt$GLOBIOM_Species, facet_labels_dt$facet_median), facet_labels_dt$GLOBIOM_Species)

tmp5 = merge(NUTS_SHP[NUTS_SHP$NUTS_ID %in% unique(tmp4$NUTS_ID), "NUTS_ID"], tmp4, by = "NUTS_ID")

PLOT.list[["NUTS2 map - all crops (all costs)"]] = ggplot(tmp5) +
  geom_sf(data = NUTS_SHP0, fill = "grey85", color = NA) +
  geom_sf(aes(fill = class), color = "white", linewidth = 0.1) +
  coord_sf(xlim = map_xlim, ylim = map_ylim) +
  scale_fill_manual(name = "vs crop median", values = extreme_colors, drop = FALSE, na.value = "grey80") +
  facet_wrap(~GLOBIOM_Species, labeller = as_labeller(facet_labels)) +
  ggtitle("Total cost per ha (all costs) by crop (HI, 2020)") +
  theme_void() +
  theme(plot.background = element_rect(fill = "white", color = NA))

OUTLIERS_ALL_COSTS = tmp4[class != normal_label, .(
  GLOBIOM_Species, cost = "all costs", NUTS_ID, value, facet_median, ratio_to_median = value / facet_median, class
)][order(GLOBIOM_Species, -abs(log(ratio_to_median)))]


EXCEL.list[["NUTS2 outliers"]] <- list(
  "By cost category (per crop, HI 2020)" = copy(OUTLIERS_BY_COST),
  "All costs total (per crop, HI 2020)" = copy(OUTLIERS_ALL_COSTS)
)


# Save data ----
#' ------------------------------------------------------------------------------

save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder, "validation","maps"), showWarnings = FALSE)

for (plot_name in names(PLOT.list)) {
  ggsave(
    filename = file.path(CONFIG$database_dir, CONFIG$save_folder, "validation","maps", paste0(plot_name, ".png")),
    plot = PLOT.list[[plot_name]],
    width = 14, height = 10, dpi = 150, bg = "white"
  )
}
