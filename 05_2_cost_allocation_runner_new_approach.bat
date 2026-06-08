@echo off
REM Set DATABASE_DIR from the first command-line argument
set "DATABASE_DIR=%~1"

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
REM AT BE BG CY CZ DE DK EE EL ES FI FR HR HU IE IT LT LU LV MT NL PL PT RO SE SI SK UK
set NUTS0_LIST=DE

REM 2020 2019 2018 2017 2016 2015 2014
set YEARS_LIST=2020 2019 2018

REM Set output file path
set OUTPUT_FILE=%DATABASE_DIR%\05_cost_allocation\run_commands.txt
echo. > "%OUTPUT_FILE%"
REM Create/overwrite the output file

REM Loop over each NUTS0 code
for %%i in (%NUTS0_LIST%) do (

    REM Loop over each year
    for %%j in (%YEARS_LIST%) do (
        REM Append the command line to the file
        echo :::%gams_executable% %code_dir%/05_2_cost_allocation_new_approach_hpd.gms --RUN_NUTS0="%%i" --DIST_TYPE="L1" --RUN_YEAR="%%j" --CONTROLLED=1 --HPD_DATA_GDX="%DATABASE_DIR%\05_cost_allocation\hpd_input_data_new_approach.gdx" --OUTPUT_GDX="%DATABASE_DIR%\05_cost_allocation\results.%%i.%%j.new_approach.gdx" curdir="%CODE_DIR%" procDirPath="%DATABASE_DIR%" o=Nul lo=2 lf="%DATABASE_DIR%\05_cost_allocation\results.%%i.%%j.new_approach.log" >> "%OUTPUT_FILE%"
    )

)


set /a num_proc=%NUMBER_OF_PROCESSORS% - 1
echo Number of processes to run in parallel: %num_proc%
call "%CODE_DIR%/tools/run_in_parallel.bat" "%OUTPUT_FILE%" %num_proc%