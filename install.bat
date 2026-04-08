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

REM Prompt for paths
set /p "CODE_DIR=Enter Code Directory (default: %DEFAULT_CODE_DIR%): "
if "%CODE_DIR%"=="" set "CODE_DIR=%DEFAULT_CODE_DIR%"

set /p "DATABASE_DIR=Enter Database Directory (default: %DEFAULT_DATABASE_DIR%): "
if "%DATABASE_DIR%"=="" set "DATABASE_DIR=%DEFAULT_DATABASE_DIR%"

set /p "EXTERNAL_DATA_DIR=Enter External Data Directory (default: %DEFAULT_EXTERNAL_DATA_DIR%): "
if "%EXTERNAL_DATA_DIR%"=="" set "EXTERNAL_DATA_DIR=%DEFAULT_EXTERNAL_DATA_DIR%"

set /p "FADN_RAW_CSV_DIR=Enter FADN Raw CSV Directory (default: %DEFAULT_FADN_RAW_CSV_DIR%): "
if "%FADN_RAW_CSV_DIR%"=="" set "FADN_RAW_CSV_DIR=%DEFAULT_FADN_RAW_CSV_DIR%"

set /p "RSCRIPT_PATH=Enter Rscript Path (default: %DEFAULT_RSCRIPT_PATH%): "
if "%RSCRIPT_PATH%"=="" set "RSCRIPT_PATH=%DEFAULT_RSCRIPT_PATH%"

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
(
  echo CODE_DIR=%CODE_DIR%
  echo DATABASE_DIR=%DATABASE_DIR%
  echo EXTERNAL_DATA_DIR=%EXTERNAL_DATA_DIR%
  echo FADN_RAW_CSV_DIR=%FADN_RAW_CSV_DIR%
  echo RSCRIPT_PATH=%RSCRIPT_PATH%
  echo CRAN_REPO=https://cloud.r-project.org
) > "%DATABASE_DIR%\config.ini"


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

endlocal
exit /b 0