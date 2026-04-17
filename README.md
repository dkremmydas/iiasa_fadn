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