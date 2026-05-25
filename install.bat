@echo off
REM FADN Installation Script
REM ============================================================================

setlocal enabledelayedexpansion

echo.
echo FADN Data Processing Pipeline - Installation
echo ============================================================================
echo This script will configure the paths for the FADN processing pipeline.
echo.

REM Default values
set "DEFAULT_CODE_DIR=E:\iiasa_fadn\code"
set "DEFAULT_DATABASE_DIR=E:\iiasa_fadn\database"
set "DEFAULT_EXTERNAL_DATA_DIR=E:\iiasa_fadn\external_data"
set "DEFAULT_FADN_RAW_CSV_DIR=U:\SCIENTIFIC\FARM @ U\fadn"
set "DEFAULT_RSCRIPT_PATH=C:\Program Files\R\R-4.5.2\bin\Rscript.exe"
set "DEFAULT_GAMS_EXECUTABLE=E:\gams39\gams.exe"

REM Prompt for paths
set "CODE_DIR="
set /p "CODE_DIR=Enter Code Directory (default: %DEFAULT_CODE_DIR%): "
if "%CODE_DIR%"=="" set "CODE_DIR=%DEFAULT_CODE_DIR%"

set "DATABASE_DIR="
set /p "DATABASE_DIR=Enter Database Directory (default: %DEFAULT_DATABASE_DIR%): "
if "%DATABASE_DIR%"=="" set "DATABASE_DIR=%DEFAULT_DATABASE_DIR%"

set "EXTERNAL_DATA_DIR="
set /p "EXTERNAL_DATA_DIR=Enter External Data Directory (default: %DEFAULT_EXTERNAL_DATA_DIR%): "
if "%EXTERNAL_DATA_DIR%"=="" set "EXTERNAL_DATA_DIR=%DEFAULT_EXTERNAL_DATA_DIR%"

set "FADN_RAW_CSV_DIR="
set /p "FADN_RAW_CSV_DIR=Enter FADN Raw CSV Directory (default: %DEFAULT_FADN_RAW_CSV_DIR%): "
if "%FADN_RAW_CSV_DIR%"=="" set "FADN_RAW_CSV_DIR=%DEFAULT_FADN_RAW_CSV_DIR%"

set "FADN_IMPORT_REGEX="
set /p "FADN_IMPORT_REGEX=Enter FADN Import Regex (default: ^[A-Z]{3}(201[4-9]|2020).*csv$): "
if "%FADN_IMPORT_REGEX%"=="" set "FADN_IMPORT_REGEX=^[A-Z]{3}(201[4-9]|2020).*csv$"

set "RSCRIPT_PATH="
set /p "RSCRIPT_PATH=Enter Rscript Path (default: %DEFAULT_RSCRIPT_PATH%): "
if "%RSCRIPT_PATH%"=="" set "RSCRIPT_PATH=%DEFAULT_RSCRIPT_PATH%"
if not exist "%RSCRIPT_PATH%" (
  echo ERROR: Rscript not found at %RSCRIPT_PATH%. Please check the path and try again.
  exit /b 1
)

set "GAMS_EXECUTABLE="
set /p "GAMS_EXECUTABLE=Enter GAMS Executable Path (default: %DEFAULT_GAMS_EXECUTABLE%): "
if "%GAMS_EXECUTABLE%"=="" set "GAMS_EXECUTABLE=%DEFAULT_GAMS_EXECUTABLE%"
if not exist "%GAMS_EXECUTABLE%" (
  echo ERROR: GAMS executable not found at %GAMS_EXECUTABLE%. Please check the path and try again.
  exit /b 1
)

REM Create database directory if it doesn't exist
if not exist "%DATABASE_DIR%" (
  mkdir "%DATABASE_DIR%"
  if !errorlevel! neq 0 (
    echo ERROR: Failed to create database directory %DATABASE_DIR%
    exit /b 1
  )
)



REM Write config.ini
echo Writing configuration to %DATABASE_DIR%\config.ini

powershell -NoProfile -Command "Write-Output $env:FADN_IMPORT_REGEX"

powershell -NoProfile -Command ^
  "$lines = @(" ^
  "  'code_dir=%CODE_DIR%'," ^
  "  'external_data_dir=%EXTERNAL_DATA_DIR%'," ^
  "  'fadn_raw_csv_dir=%FADN_RAW_CSV_DIR%'," ^
  "  ('fadn_import_regex=' + $env:FADN_IMPORT_REGEX)," ^
  "  'rscript_path=%RSCRIPT_PATH%'," ^
  "  'gams_executable=%GAMS_EXECUTABLE%'," ^
  "  'cran_repo=https://cloud.r-project.org'" ^
  ");" ^
  "Set-Content -LiteralPath '%DATABASE_DIR%\config.ini' -Value $lines"


if not exist "%DATABASE_DIR%\config.ini" (
  echo ERROR: Failed to write config.ini
  exit /b 1
)

REM Run initialization
echo.
echo Running initialization - Creating directory structure
echo ============================================================================
cd /d "%CODE_DIR%"

"%RSCRIPT_PATH%" 00_init.R ^
  database_dir="%DATABASE_DIR%" ^
  cran_repo="https://cloud.r-project.org"

if !errorlevel! neq 0 (
  echo ERROR: Initialization failed with exit code !errorlevel!
  exit /b !errorlevel!
)

echo Initialization completed successfully.

echo.
echo Configuration completed successfully!
echo Config file created at: %DATABASE_DIR%\config.ini
echo.


REM Ask the user to manually add the DATABASE_DIR as an environmental variable named IIASA_FADN_DATABASE_DIR
echo You can set environment variable IIASA_FADN_DATABASE_DIR to %DATABASE_DIR% 
echo     to avoid having to specify the database_dir in command-line arguments when running the R scripts.


endlocal
exit /b 0