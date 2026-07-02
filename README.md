# GLOBIOM fadn module

FADN layer for IIASA GLOBIOM.

It imports, converts, and cleans FADN data. It detects and corrects outliers. It allocates costs to crop activities. Finally, it converts FADN nomenclature to GLOBIOM nomenclature.

It is using R.

## Contents

### 00_init.R` — initial setup and environment preparation

This step includes loading necessary libraries, setting up the working environment, and defining any global variables or functions that will be used throughout the subsequent steps. It ensures that the environment is ready for data processing and analysis in the following scripts.


### 01_import_fadn_data — import FADN source data

This step involves importing the raw FADN data that is provided as one csv per country and year. The script will read the data into R and convert it to the RDS r-friendly format.


### 02_convert_to_tables — prepare and convert data into table formats

This step takes the imported FADN data that has already been converted to RDS files and reorganizing them into the FADN tables that are found in the RICC/1680 documents.


### 03_outliers — identify and handle outliers in the data

This step focuses on detecting and flagging outliers in the FADN data. We use two methods to identify outliers: 

### 04_impute - impute missing values in the data

### 05_cost_allocation_* — allocate costs to crop activities

This step estimates the cost per hectare for each crop and production system (low-input, high-input, irrigated, subsistence) in the GLOBIOM model, using FADN farm-level accounts as the primary data source.

Because FADN farms grow multiple crops and also raise livestock, costs reported at the farm level cannot be directly attributed to individual activities. The process therefore involves three stages: preparing the data, running an optimisation, and translating the results into GLOBIOM inputs.

First, overhead costs (energy, water, contract work, labour) are split between the crop and livestock sectors based on observed ratios of sector revenues across similar farms in the same region. Crop-specific costs (seeds, fertilisers, pesticides) and livestock-specific costs (feed, veterinary) are assigned directly. Labour can be treated as paid labour only, as the full opportunity cost of family and paid labour combined, or excluded entirely — this is a key assumption controlled by a configuration option.

Second, a Bayesian optimisation model (implemented in GAMS) estimates how each cost category is distributed across the crops grown on a farm. The model balances two objectives: staying close to the average cost shares observed for similar farms in the same region and farm type, and fitting the actual costs recorded for each individual farm. The result is a crop-level unit cost (cost per hectare) for each farm that is consistent with the farm's total observed expenditure.

Third, the farm-level unit costs are aggregated to regional summaries and mapped from the FADN classification to GLOBIOM crops and regions. The distribution of unit costs across farms is used to represent the three GLOBIOM production systems: low-input (25th percentile), high-input (50th percentile), and irrigated (75th percentile). These quantile thresholds are configurable. Subsistence costs are imputed from low-input costs using a fixed ratio. Where FADN data are sparse or missing for a region, estimates fall back to broader geographies (NUTS1 → country → EU). Finally, 2020 cost estimates are projected back to 2000 and 2010 using GLOBIOM output value trends as a scaling index.



## Usage

- `run_all.bat` — run the sequence of scripts in order
- You can also run individual steps by running the corresponding R file through Rstudio

## Installation

The best practice to install in Windows is the following:

A. Create an E: drive using the following instructions

1. Create a  `.reg` Ffile

    Open Notepad and write:

    ```css
    Windows Registry Editor Version 5.00

    [HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\DOS Devices]
    "E:"="\\??\\C:\\Path\\To\\Your\\Folder"
    ```

2. Apply The Registry File Properly

   - Right-click the `.reg` file and select **Merge**.  
   - If prompted by **User Account Control (UAC)**, click **Yes**.  
   - Click **OK** after merging successfully.  
   - **Restart your computer** to apply changes.

B. Create the folder E:\iiasa_fadn and inside there the folders 'code', 'database', 'external_data'

C. Clone the github https://github.com/dkremmydas/iiasa_fadn into code

D. Copy the external_data (it must be provided by IIASA) into E:\iiasa_fadn\external_data

E. Run the E:\iiasa_fadn\code\install.bat file to setup the required paths and setup the R environment. This will ensure that all necessary libraries and dependencies are installed and configured correctly.