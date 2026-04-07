# GLOBIOM fadn module

FADN layer for IIASA GLOBIOM.

It imports, converts, and cleans FADN data. It detects and corrects outliers. It allocates costs to crop activities. Finally, it converts FADN nomenclature to GLOBIOM nomenclature.

It is using R.

## Contents

- `00_init.R` — initial setup and environment preparation
- `01_import_fadn_data.R` — import FADN source data
- `02_convert_to_tables.R` — prepare and convert data into table formats
- `03_outliers.R` — identify and handle outliers in the data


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