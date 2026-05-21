# Master script to run all steps in the FADN Data Processing Pipeline
# It will load `config.local.R` if it exists, and then execute each script in sequence.

if (file.exists("config.local.R")) {
  message("Loading local configuration from config.local.R")
  source("config.local.R")
}

# 1. Import FADN data
message("--------------------------------------------------")
message("Running 01_import_fadn_data.R")
source("01_import_fadn_data.R")

# 2. Convert to tables
message("--------------------------------------------------")
message("Running 02_convert_to_tables.R")
source("02_convert_to_tables.R")

# 3. Detect and correct outliers
message("--------------------------------------------------")
message("Running 03_outliers.R")
source("03_outliers.R")

# 4. Impute missing values
message("--------------------------------------------------")
message("Running 04_impute.R")
source("04_impute.R")

# 5.1 Cost allocation prepare data
message("--------------------------------------------------")
message("Running 05_1_cost_allocation_prepare_data.R")
source("05_1_cost_allocation_prepare_data.R")

# 5.2 Cost allocation runner (Batch script)
message("--------------------------------------------------")
message("Running 05_2_cost_allocation_runner.bat")
db_dir <- Sys.getenv("DATABASE_DIR", "database")
code_dir <- Sys.getenv("CODE_DIR", ".")
runner_script <- normalizePath(file.path(code_dir, "05_2_cost_allocation_runner.bat"), mustWork = FALSE)

if (file.exists(runner_script)) {
  system2("cmd.exe", args = c("/c", runner_script, db_dir))
} else {
  warning("Runner script not found: ", runner_script)
}

# 5.3 Cost allocation validation
message("--------------------------------------------------")
message("Running 05_3_cost_allocation_validation.R")
source("05_3_cost_allocation_validation.R")

message("--------------------------------------------------")
message("Pipeline completed successfully.")
