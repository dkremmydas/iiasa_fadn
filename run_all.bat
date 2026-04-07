@echo off

REM FADN Data Processing Pipeline - Windows Batch File
REM ============================================================================

setlocal enabledelayedexpansion

REM Configuration Variables
REM ============================================================================

REM What steps to run (0, 1, 2, 3)
REM For example, to run only steps 0 and 2, set RUN_STEPS=0 2
set "RUN_STEPS=0 1 2 3"

REM Directory paths
set "CODE_DIR=E:/iiasa_fadn/code"
set "DATABASE_DIR=E:/iiasa_fadn/database"
set "EXTERNAL_DATA_DIR=E:/iiasa_fadn/external_data"
SET "FADN_RAW_CSV_DIR=U:/SCIENTIFIC/FARM @ U/fadn"

REM Other configuration
SET "FADN_IMPORT_REGEX=^[A-Z]{3}(201[4-9]|2020)\\.csv$"

REM Path to Rscript executable
set "RSCRIPT_PATH=C:\Program Files\R\R-4.5.2\bin\Rscript.exe"

REM CRAN Mirror
set "CRAN_REPO=https://cloud.r-project.org"

echo.
echo Step 0: Initialization - Creating directory structure
echo ============================================================================
echo !RUN_STEPS! | findstr /i "0" >nul 2>&1
if !errorlevel! equ 0 (
  cd /d "%CODE_DIR%"
  
  "%RSCRIPT_PATH%" 00_init.R ^
    database_dir="%DATABASE_DIR%" ^
    cran_repo="%CRAN_REPO%"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 0 -- 00_init.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )
  echo Step 0 completed successfully.
) else (
  echo Step 0: SKIPPED
)


echo.
echo !RUN_STEPS! | findstr /i "1" >nul 2>&1
if !errorlevel! equ 0 (
  echo Step 1: Import raw FADN files and convert to R-friendly format
  echo ============================================================================
  
  "%RSCRIPT_PATH%" 01_import_fadn_data.R ^
    database_dir="%DATABASE_DIR%" ^
    save_folder="01_fadn_rds" ^
    raw_csv_dir="%FADN_RAW_CSV_DIR%" ^
    import_regex="%FADN_IMPORT_REGEX%"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 1 -- 01_import_fadn_data.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )
  
  echo Step 1 completed successfully.
) else (
  echo Step 1: SKIPPED
)



echo Step 2: Convert data to table format
echo ============================================================================
echo !RUN_STEPS! | findstr /i "2" >nul 2>&1
if !errorlevel! equ 0 (
  "%RSCRIPT_PATH%" 02_convert_to_tables.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="01_fadn_rds" ^
    save_folder="02_convert_to_tables"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 2 -- 02_convert_to_tables.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )
  
  echo Step 2 completed successfully.
) else (
  echo Step 2: SKIPPED
)




echo Step 3: Detect and correct yield/price outliers
echo ============================================================================
echo !RUN_STEPS! | findstr /i "3" >nul 2>&1
if !errorlevel! equ 0 (
  "%RSCRIPT_PATH%" 03_outliers.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="02_convert_to_tables" ^
    save_folder="03_outliers"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 3 -- 03_outliers.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )
  
  echo Step 3 completed successfully.
) else (
  echo Step 3: SKIPPED
)




endlocal
exit /b 0
