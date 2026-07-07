@echo off
REM Convert TECHNICAL_NOTE.md (or another Markdown file) to PDF.
REM ============================================================================
REM Usage (run from anywhere):
REM   tools\technical_note_to_pdf.bat
REM   tools\technical_note_to_pdf.bat path\to\other_file.md
REM
REM How it works:
REM   1. md_to_html.py (Python, in this same tools\ folder) renders the Markdown
REM      into a single styled HTML file, with tables/code blocks handled and
REM      LaTeX-style math left for MathJax to render client-side.
REM   2. A headless copy of Microsoft Edge (or Chrome, as a fallback) prints
REM      that HTML file to PDF.
REM
REM Requirements: Python 3 on PATH, and Microsoft Edge or Chrome installed.
REM The 'markdown' and 'pymdown-extensions' pip packages are installed
REM automatically if missing.
REM
REM The intermediate HTML and the final PDF are both written into the
REM database directory (not next to the source .md file): by default
REM E:\iiasa_fadn\database, or IIASA_FADN_DATABASE_DIR if set.
REM ============================================================================

setlocal enabledelayedexpansion

set "SCRIPT_DIR=%~dp0"
set "REPO_DIR=%SCRIPT_DIR%..\"

set "MD_FILE=%~1"
if "%MD_FILE%"=="" set "MD_FILE=%REPO_DIR%TECHNICAL_NOTE.md"

if not exist "%MD_FILE%" (
  echo ERROR: Markdown file not found: %MD_FILE%
  exit /b 1
)

set "DATABASE_DIR=%IIASA_FADN_DATABASE_DIR%"
if "%DATABASE_DIR%"=="" set "DATABASE_DIR=E:\iiasa_fadn\database"

if not exist "%DATABASE_DIR%" (
  echo ERROR: Database directory not found: %DATABASE_DIR%
  echo Run install.bat first, or set IIASA_FADN_DATABASE_DIR.
  exit /b 1
)

for %%F in ("%MD_FILE%") do set "MD_NAME=%%~nF"
set "HTML_FILE=%DATABASE_DIR%\%MD_NAME%.html"
set "PDF_FILE=%DATABASE_DIR%\%MD_NAME%.pdf"

echo.
echo Converting %MD_FILE%
echo   HTML -^> %HTML_FILE%
echo   PDF  -^> %PDF_FILE%
echo ============================================================================

REM Step 1: Locate Python
REM ----------------------------------------------------------------------------
where python >nul 2>&1
if !errorlevel! neq 0 (
  echo ERROR: python was not found on PATH. Install Python 3 and try again.
  exit /b 1
)

REM Step 2: Make sure the required packages are installed
REM ----------------------------------------------------------------------------
python -m pip show markdown >nul 2>&1
if !errorlevel! neq 0 (
  echo Installing required Python package: markdown
  python -m pip install --quiet markdown
)

python -m pip show pymdown-extensions >nul 2>&1
if !errorlevel! neq 0 (
  echo Installing required Python package: pymdown-extensions
  python -m pip install --quiet pymdown-extensions
)

REM Step 3: Markdown -^> HTML
REM ----------------------------------------------------------------------------
python "%SCRIPT_DIR%md_to_html.py" "%MD_FILE%" "%HTML_FILE%"
if !errorlevel! neq 0 (
  echo ERROR: Markdown-^>HTML conversion failed.
  exit /b 1
)

REM Step 4: Locate a headless browser (Edge preferred, Chrome as fallback)
REM ----------------------------------------------------------------------------
set "BROWSER_EXE="

for %%P in (
  "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
  "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
  "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
  "%ProgramFiles%\Google\Chrome\Application\chrome.exe"
) do (
  if not defined BROWSER_EXE if exist %%P set "BROWSER_EXE=%%~P"
)

if not defined BROWSER_EXE (
  where msedge >nul 2>&1 && set "BROWSER_EXE=msedge"
)
if not defined BROWSER_EXE (
  where chrome >nul 2>&1 && set "BROWSER_EXE=chrome"
)

if not defined BROWSER_EXE (
  echo ERROR: Could not find Microsoft Edge or Google Chrome. Install one of them and try again.
  exit /b 1
)

echo Using browser: %BROWSER_EXE%

REM Step 5: HTML -^> PDF (headless print-to-pdf)
REM   --virtual-time-budget gives MathJax time to render the equations
REM   before the page is captured.
REM ----------------------------------------------------------------------------
"%BROWSER_EXE%" --headless --disable-gpu --no-pdf-header-footer ^
  --print-to-pdf="%PDF_FILE%" ^
  --virtual-time-budget=8000 ^
  --run-all-compositor-stages-before-draw ^
  "file:///%HTML_FILE%"

if not exist "%PDF_FILE%" (
  echo ERROR: PDF was not created.
  exit /b 1
)

echo.
echo Done. PDF written to %PDF_FILE%

endlocal
exit /b 0
