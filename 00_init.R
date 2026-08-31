# The purpose of this file is to install the required R packages and also to create directories for the database if they do not exist. 


#..[CONFIG] Any other script configuration not in parameters ----

CONFIG = list(
  database_dir = "E:/iiasa_fadn/database"
)

CONFIG = ifmcapRtools::resolve_config(CONFIG,env_vars=list(database_dir="IIASA_FADN_DATABASE_DIR"))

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