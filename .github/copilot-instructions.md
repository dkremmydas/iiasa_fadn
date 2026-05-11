# Project general coding guidelines

## Code Style
Use the R Flow Scripting Method (see below) for all R scripts in this repository. This method emphasizes clear, task-based blocks of code that produce well-defined outputs. Each block should end with a capitalized variable representing the main deliverable of that block. Temporary variables can be used within blocks but should be overwritten in subsequent blocks to keep memory usage clean.

The **R Flow Method** is a structured way of writing R scripts that combines the flexibility of R with the clarity of workflow tools like **KNIME**.  
Instead of dragging and dropping nodes, each script is written as a **sequence of text-based blocks**. Each block represents a logical task that produces either a milestone R variable (to be used by other tasks) or one clear deliverable (output file, graph, table). Blocks can be grouped into sections.

---

### ✨ Core Principles  

1. **Task-Based Blocks**  
   - Organize your code into blocks, each performing one well-defined task.  
   - Use RStudio section markers for clarity (see header hierarchy below).

2. **Capitalized Output Variables**  
   - Each block produces one main deliverable stored in an ALL CAPS variable.  
   - The standard FADN tables are `TABLE_AB`, `TABLE_C`, `TABLE_D`, `TABLE_H`, `TABLE_I`, `TABLE_M`, `TABLE_SE`.

3. **Temporary Variables**  
   - Use `tmp1`, `tmp2`, … inside blocks; they are overwritten in later blocks, keeping memory clean.  

4. **Deliverables Beyond Objects**  
   - A block can end with a capitalized R object, a `ggplot2` plot added to `PLOT.list`, or an external file (Excel via `EXCEL.list`, GDX via `GDX.list`).

5. **Configuration and Metadata**  
   - Store all parameters in a `CONFIG` list (see Setup section below).  
   - Use `print(CONFIG)` after parsing to confirm active settings.

---

### 📂 Script Structure  

Every script follows this exact order:

1. **File Header** — purpose, assumptions, author, creation date.
2. **Setup** — libraries → initialize `EXCEL.list` / `GDX.list` → `CONFIG` list → `config.ini` parsing → CLI arg parsing → `print(CONFIG)`.
3. **Create Directories** — `dir.create(...)` for all output paths.
4. **Load Data** — one block per input table/file, each producing a capitalized variable.
5. **Processing Blocks** — each produces a capitalized output variable.
6. **Deliverables** — populate `EXCEL.list` / `GDX.list`, then write once with `save_to_excel()` / `save_to_gdx()`.
7. **Metadata** — record runtime information.

---

### 📝 Section Header Hierarchy

```r
#Setup ----
#'------------------------------------------------------------------------------

##..[CONFIG] Any other script configuration not in parameters ----

## [SECTION_NAME] ----
#'------------------------------------------------------------------------------
#' Optional description of the section.

### [SUBSECTION_NAME] ----
#'------------------------------------------------------------------------------

#### 'dimension_name' ----
#'------------------------------------------------------------------------------
```

- Top-level sections (Setup, Load data, Create directories): `#Label ----`
- Named sections producing a capitalized variable: `## [NAME] ----`
- The CONFIG block always uses the `##..[CONFIG]` prefix
- Separator line `#'---...---` follows every section header

---

### ⚙️ Standard Setup Block

Every script opens with this exact Setup pattern:

```r
#Setup ----
#'------------------------------------------------------------------------------

library(data.table)
library(ifmcapRtools)
library(ggplot2)

EXCEL.list = list()
GDX.list   = list()

##..[CONFIG] Any other script configuration not in parameters ----

CONFIG = list(
  database_dir      = "E:/iiasa_fadn/database",
  load_folder       = "03_outliers",
  save_folder       = "04_impute",
  external_data_dir = "E:/iiasa_fadn/external_data",
  report_file       = "_report.xlsx"
  # ... additional parameters ...
)

#Precedence of configuration:
# 1. Command-line arguments (e.g. database_dir="your_database_dir")
# 2. config.ini (if exists)
# 3. Defaults in CONFIG list (as defined above)

config_ini_path <- file.path(CONFIG$database_dir, "config.ini")
if (file.exists(config_ini_path)) {
  message("Loading configuration from ", config_ini_path)
  config_lines <- readLines(config_ini_path)
  for (line in config_lines) {
    if (grepl("=", line)) {
      key_value <- strsplit(line, "=")[[1]]
      key   <- trimws(key_value[1])
      value <- trimws(key_value[2])
      CONFIG[[key]] <- value
    }
  }
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 0) {
  for (arg in args) {
    key_value <- strsplit(arg, "=")[[1]]
    key   <- key_value[1]
    value <- key_value[2]
    CONFIG[[key]] = value
  }
}

print(CONFIG)
```

CONFIG values may be nested lists for grouped parameters (e.g. `crop.groups`, `iqr_coeff`, `costs_groups`, `years`).

---

### 📥 Input / Output Patterns

**Reading data:**
```r
TABLE_AB = readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_AB.RDS"))
TABLE_I  = merge(
  readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_I.RDS")),
  TABLE_AB[, .(ID, YEAR, NUTS0, NUTS1, NUTS2)],
  by = c("ID", "YEAR")
)
# Excel:
tmp1 = data.table(openxlsx::read.xlsx(file.path(...), sheet = "Sheet1"))
# GDX (requires gdxrrw + igdx(CONFIG$gams_executable)):
tmp1 = read_from_many_gdxs(symbol = "DATA", gdxfile_patt = "*.gdx", custom_colnames = c(...))[["DATA"]]
```

**Writing data:**
```r
saveRDS(TABLE_I, file = file.path(CONFIG$database_dir, CONFIG$save_folder, "TABLE_I.RDS"))
file.copy(from = file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_AB.RDS"),
          to   = file.path(CONFIG$database_dir, CONFIG$save_folder, "TABLE_AB.RDS"),
          overwrite = TRUE)
save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))
save_to_gdx(GDX.list,    file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$hpd_input_data_gdx))
```

**EXCEL.list — single sheet:**
```r
EXCEL.list[["Summary table"]] = copy(SUMMARY)
```

**EXCEL.list — grouped sheets (two-level nesting):**
```r
EXCEL.list[["Outlier statistics"]] = list(
  "By crop"    = copy(OUTLIER_BY_CROP),
  "By country" = copy(OUTLIER_BY_NUTS0)
)
```

**GDX.list — set or parameter entry:**
```r
GDX.list[["year"]] = list(
  domains = c("year"),
  ts      = "years",
  data    = unique(DATA[, .(YEAR)])
)
```

---

### 🔁 Progress Bars for Loops

Use `txtProgressBar` when iterating over many files or records:

```r
pb = txtProgressBar(min = 0, max = length(FILES), style = 3)
for (i in seq_along(FILES)) {
  # ... process FILES[i] ...
  setTxtProgressBar(pb, i)
}
close(pb)
```

---

### 🪵 Logging

```r
message("Loading ", nrow(FILES_TO_LOAD), " files from ", CONFIG$load_folder)
warning("Failed to convert ", filename, ": ", conditionMessage(e))
cat("\nNumber of farms without allocation: ", nrow(tmp3[is.na(value)]), "\n")
print(paste0("NA yields remaining: ", TABLE_I[is.na(YIELD), .N]))
kable_print(caption = "Farms with missing theta_sd", tmp1[is.na(theta_sd)])
```

---

### 🚀 Full Script Template

```r
#'------------------------------------------------------------------------------
#'
#' [One-sentence purpose of this script.]
#'
#' [Key assumptions or methodology notes.]
#'
#' Author: Dimitrios Kremmydas
#' Created: DD/Month/YYYY
#'
#'------------------------------------------------------------------------------


#Setup ----
#'------------------------------------------------------------------------------

library(data.table)
library(ifmcapRtools)
library(ggplot2)

EXCEL.list = list()
GDX.list   = list()

##..[CONFIG] Any other script configuration not in parameters ----

CONFIG = list(
  database_dir      = "E:/iiasa_fadn/database",
  load_folder       = "NN_previous_step",
  save_folder       = "NN_this_step",
  external_data_dir = "E:/iiasa_fadn/external_data",
  report_file       = "_report.xlsx"
)

config_ini_path <- file.path(CONFIG$database_dir, "config.ini")
if (file.exists(config_ini_path)) {
  message("Loading configuration from ", config_ini_path)
  config_lines <- readLines(config_ini_path)
  for (line in config_lines) {
    if (grepl("=", line)) {
      key_value <- strsplit(line, "=")[[1]]
      CONFIG[[trimws(key_value[1])]] <- trimws(key_value[2])
    }
  }
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 0) {
  for (arg in args) {
    key_value <- strsplit(arg, "=")[[1]]
    CONFIG[[key_value[1]]] = key_value[2]
  }
}

print(CONFIG)


## Create directories ----
#'------------------------------------------------------------------------------

dir.create(file.path(CONFIG$database_dir, CONFIG$save_folder), recursive = TRUE)


#Load data ----
#'------------------------------------------------------------------------------

## [TABLE_AB] ----
#'------------------------------------------------------------------------------

TABLE_AB = readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_AB.RDS"))


## [TABLE_I] ----
#'------------------------------------------------------------------------------

TABLE_I = merge(
  readRDS(file.path(CONFIG$database_dir, CONFIG$load_folder, "TABLE_I.RDS")),
  TABLE_AB[, .(ID, YEAR, NUTS0, NUTS1, NUTS2)],
  by = c("ID", "YEAR")
)


## [SECTION_NAME] ----
#'------------------------------------------------------------------------------
#' Description of what this block computes.

tmp1 = TABLE_I[condition == TRUE]
RESULT = tmp1[, .(value = mean(VALUE)), by = .(NUTS0, YEAR)]

EXCEL.list[["Result summary"]] = copy(RESULT)


# Deliverables ----
#'------------------------------------------------------------------------------

saveRDS(RESULT, file = file.path(CONFIG$database_dir, CONFIG$save_folder, "RESULT.RDS"))
save_to_excel(EXCEL.list, file.path(CONFIG$database_dir, CONFIG$save_folder, CONFIG$report_file))


# Metadata ----
#'------------------------------------------------------------------------------

METADATA = list(
  DATE   = Sys.time(),
  SCRIPT = "NN_script_name.R",
  CONFIG = CONFIG
)
```
