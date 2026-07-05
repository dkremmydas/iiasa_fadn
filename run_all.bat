@echo off

REM FADN Data Processing Pipeline - Windows Batch File
REM ============================================================================

setlocal enabledelayedexpansion

REM Configuration Variables
REM ============================================================================

REM What steps to run (1, 2, 3, 4, 5)
REM For example, to run only steps 1 and 3, set RUN_STEPS=1 3
set "RUN_STEPS=1 2 3 4 5"

REM Default database directory for bootstrapping. Try to read from environment variable IIASA_FADN_DATABASE_DIR, otherwise use "database" as default.
set "DATABASE_DIR=%IIASA_FADN_DATABASE_DIR%"
if "%DATABASE_DIR%"=="" (
  set "DATABASE_DIR=E:\iiasa_fadn\database"
)

if exist "config.local.bat" (
  call "config.local.bat"
)

REM Load configuration from config.ini
set "CONFIG_FILE=%DATABASE_DIR%\config.ini"
if not exist "%CONFIG_FILE%" (
  echo config.ini not found at %CONFIG_FILE%. Please run install.bat first.
  exit /b 1
)

for /f "usebackq tokens=1,* delims==" %%a in ("%CONFIG_FILE%") do set "%%a=%%b"

REM Verify required variables are set
if "%CODE_DIR%"=="" (
  echo ERROR: CODE_DIR not found in config.ini
  exit /b 1
)
if "%RSCRIPT_PATH%"=="" (
  echo ERROR: RSCRIPT_PATH not found in config.ini
  exit /b 1
)


echo.
echo !RUN_STEPS! | findstr /i "1" >nul 2>&1
if !errorlevel! equ 0 (
  echo Step 1: Import raw FADN files and convert to R-friendly format
  echo ============================================================================
  
  "%RSCRIPT_PATH%" 01_import_fadn_data.R ^
    database_dir="%DATABASE_DIR%" ^
    save_folder="01_fadn_rds" ^
    fadn_raw_csv_dir="%FADN_RAW_CSV_DIR%" ^
    fadn_import_regex="%FADN_IMPORT_REGEX%"
  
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



echo Step 4: Impute missing values
echo ============================================================================
echo !RUN_STEPS! | findstr /i "4" >nul 2>&1
if !errorlevel! equ 0 (
  "%RSCRIPT_PATH%" 04_impute.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="03_outliers" ^
    save_folder="04_impute"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 4 -- 04_impute.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )
  
  echo Step 4 completed successfully.
) else (
  echo Step 4: SKIPPED
)


echo Step 5: Cost Allocation
echo ============================================================================
echo !RUN_STEPS! | findstr /i "5" >nul 2>&1
if !errorlevel! equ 0 (


  "%RSCRIPT_PATH%" 05_1_cost_allocation_prepare_data.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="04_impute" ^
    save_folder="05_cost_allocation"
  
  if !errorlevel! neq 0 (
    echo ERROR: Step 5.1 -- 05_1_cost_allocation_prepare_data.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )

  call "%CODE_DIR%\05_2_cost_allocation_runner.bat" %DATABASE_DIR%

  if !errorlevel! neq 0 (
    echo ERROR: Step 5.2 -- 05_2_cost_allocation_runner.bat failed with exit code !errorlevel!
    exit /b !errorlevel!
  )

  "%RSCRIPT_PATH%" 05_3_collect_results_and_compute_globiom_costs.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="05_cost_allocation" ^
    save_folder="05_cost_allocation"

  if !errorlevel! neq 0 (
    echo ERROR: Step 5.3 -- 05_3_collect_results_and_compute_globiom_costs.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )

  "%RSCRIPT_PATH%" 05_4_cost_allocation_validation.R ^
    database_dir="%DATABASE_DIR%" ^
    load_folder="05_cost_allocation" ^
    save_folder="05_cost_allocation"

  if !errorlevel! neq 0 (
    echo ERROR: Step 5.4 -- 05_4_cost_allocation_validation.R failed with exit code !errorlevel!
    exit /b !errorlevel!
  )

  echo Step 5 completed successfully.
) else (
  echo Step 5: SKIPPED
)


endlocal
exit /b 0
