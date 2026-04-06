# GLOBIOM fadn module

FADN layer for IIASA GLOBIOM.

It importing, converts, and cleans FADN data. It detects and correct outliers. It allocate costs to crop activities. finally, it converts FADN nomeclature to GLONIOM nomeclature.

It is using R.

## Contents

- `00_init.R` — initial setup and environment preparation
- `01_import_fadn_data.R` — import FADN source data
- `02_convert_to_tables.R` — prepare and convert data into table formats
- `03_outliers.R` — identify and handle outliers in the data


## Usage

- `run_all.bat` — run the sequence of scripts in order
- You can also run individual steps by running the corresponding R file through Rstudio

## Notes

This README is intentionally generic and focuses on the repository structure rather than implementation details.
