@echo off
REM Set DATABASE_DIR from the first command-line argument, falling back to
REM IIASA_FADN_DATABASE_DIR (same precedence as the R scripts) if no argument is given
set "DATABASE_DIR=%~1"
if "%DATABASE_DIR%"=="" set "DATABASE_DIR=%IIASA_FADN_DATABASE_DIR%"

if "%DATABASE_DIR%"=="" (
  echo ERROR: No database directory given, and IIASA_FADN_DATABASE_DIR is not set.
  echo Usage: %~nx0 ^<database_dir^>
  echo    or: set IIASA_FADN_DATABASE_DIR=^<database_dir^> first.
  exit /b 1
)

REM Convert DATABASE_DIR to an absolute path
for %%I in ("%DATABASE_DIR%") do set "DATABASE_DIR=%%~fI"

REM Example usage: echo the value
echo.
echo DATABASE_DIR is set to: %DATABASE_DIR%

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
if "%gams_executable%"=="" (
  echo ERROR: gams_executable not found in config.ini
  exit /b 1
)

REM List of NUTS0 codes (EU member states)
set NUTS0_LIST=AT BE BG CY CZ DE DK EE EL ES FI FR HR HU IE IT LT LU LV MT NL PL PT RO SE SI SK UK

set YEARS_LIST=2014-2020 2020

REM Set output file path
set OUTPUT_FILE=%DATABASE_DIR%\05_cost_allocation\hpd\run_commands.txt
echo. > "%OUTPUT_FILE%"
REM Create/overwrite the output file

REM Loop over each NUTS0 code
for %%i in (%NUTS0_LIST%) do (

    REM Loop over each year
    for %%j in (%YEARS_LIST%) do (
        REM Append the command line to the file
        echo :::%gams_executable% %code_dir%/05_2_cost_allocation_hpd.gms --RUN_NUTS0="%%i" --RUN_YEAR="%%j" --CONTROLLED=1 --HPD_DATA_GDX="%DATABASE_DIR%\05_cost_allocation\hpd\hpd_input_data.gdx" --OUTPUT_GDX="%DATABASE_DIR%\05_cost_allocation\hpd\results.%%i.%%j.gdx" curdir="%CODE_DIR%" procDirPath="%DATABASE_DIR%" o=Nul lo=2 lf="%DATABASE_DIR%\05_cost_allocation\hpd\results.%%i.%%j.log" >> "%OUTPUT_FILE%"
    )

)


set /a num_proc=%NUMBER_OF_PROCESSORS% - 1
echo Number of processes to run in parallel: %num_proc%
call "%CODE_DIR%/tools/run_in_parallel.bat" "%OUTPUT_FILE%" %num_proc%