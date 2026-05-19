# The purpose of this file is to install the required R packages and also to create directories for the database if they do not exist. 


#..[CONFIG] Any other script configuration not in parameters ----
CONFIG = list(
  database_dir = Sys.getenv("DATABASE_DIR", "database")
)

if (file.exists("config.local.R")) {
  source("config.local.R")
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

# Set CRAN repository
if (!is.null(CONFIG$cran_repo)) {
  options(repos = c(CRAN = CONFIG$cran_repo))
  message("CRAN repository set to: ", CONFIG$cran_repo)
} else {
  options(repos = c(CRAN = "https://cloud.r-project.org"))
  message("CRAN repository set to default: https://cloud.r-project.org")
}



# *************************************************************************************************************
#Step 1, Install required R packages
message("Installing required R packages...")

packages <- c('data.table', 'ggplot2', 'openxlsx', 'bit64', 'rlist', 'knitr','car')

for (pkg in packages) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    message(paste("Installing package:", pkg))
    install.packages(pkg)
  } else {
    message(paste("Package already installed:", pkg))
  }
}


# *************************************************************************************************************
#Step 2, Create directories
message("Creating directories...")


dir.create(file.path(CONFIG$database_dir), recursive = TRUE, showWarnings = FALSE)