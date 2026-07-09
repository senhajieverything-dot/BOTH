@echo off
setlocal enabledelayedexpansion
title MangaTranslator Updater

:: ============================================================================
::  MangaTranslator Update Script (Windows)
:: ============================================================================
::  This script will:
::    1. Fetch the latest version from GitHub
::    2. Apply the update (reset to latest)
::    3. Update Python dependencies
:: ============================================================================

:: --- Configuration ---
set REPO_DIR=MangaTranslator
set REMOTE_NAME=origin
:: --- End Configuration ---

cls
echo.
echo  ========================================
echo   MangaTranslator Updater
echo  ========================================
echo.
echo  This script will update MangaTranslator to the latest version.
echo.
echo  Note: Any local changes to the application files will be overwritten.
echo        Your settings and saved files in 'output/' are preserved.
echo.
pause
echo.

:: --- Change into the repository directory ---
if not exist "%REPO_DIR%" (
    echo.
    echo  ERROR: The '%REPO_DIR%' folder was not found.
    echo.
    echo  Please ensure this script is in the same folder as the '%REPO_DIR%' directory.
    echo.
    pause
    exit /b 1
)

pushd "%REPO_DIR%"

:: --- Verify tools exist ---
set GIT_EXE=.\deps\git\bin\git.exe
set PYTHON_EXE=.\runtime\python.exe

if not exist "%GIT_EXE%" (
    echo.
    echo  ERROR: Bundled Git not found at '%GIT_EXE%'.
    echo.
    echo  Please ensure the 'deps' folder is present inside '%REPO_DIR%'.
    echo.
    pause
    popd
    exit /b 1
)

if not exist "%PYTHON_EXE%" (
    echo.
    echo  ERROR: Portable Python not found at '%PYTHON_EXE%'.
    echo.
    echo  Please ensure the 'runtime' folder is present inside '%REPO_DIR%'.
    echo.
    pause
    popd
    exit /b 1
)

:: Add bundled Git to PATH so pip can invoke git for VCS dependencies (e.g. diffusers @ git+https://...)
set "PATH=%CD%\deps\git\bin;%CD%\deps\git\usr\bin;%PATH%"

:: --- Get current version for display ---
echo  Checking current version...
for /f "tokens=*" %%v in ('"%GIT_EXE%" rev-parse --short HEAD 2^>nul') do set CURRENT_COMMIT=%%v
echo  Current commit: %CURRENT_COMMIT%
echo.

:: ============================================================================
:: Step 1: Fetch latest version
:: ============================================================================
echo  [1/3] Fetching latest version from GitHub...
echo  ---------------------------------------------

"%GIT_EXE%" fetch -q %REMOTE_NAME% --tags

if %errorlevel% neq 0 (
    echo.
    echo  ERROR: Failed to fetch updates from GitHub.
    echo.
    echo  Please check:
    echo    - Your internet connection
    echo    - GitHub accessibility
    echo.
    pause
    popd
    exit /b 1
)

:: Get the latest tag (sorted by version)
for /f "tokens=*" %%t in ('"%GIT_EXE%" tag --sort=-v:refname') do (
    set LATEST_TAG=%%t
    goto :got_tag
)
:got_tag

if "%LATEST_TAG%"=="" (
    echo.
    echo  ERROR: No tags found in the repository.
    echo.
    echo  Unable to determine the latest version.
    echo.
    pause
    popd
    exit /b 1
)

for /f "tokens=*" %%v in ('"%GIT_EXE%" rev-parse --short %LATEST_TAG% 2^>nul') do set REMOTE_COMMIT=%%v

if "%CURRENT_COMMIT%"=="%REMOTE_COMMIT%" (
    echo.
    echo  You already have the latest version ^(%LATEST_TAG% - %CURRENT_COMMIT%^).
    echo.
    echo  No update needed.
    echo.
    pause
    popd
    exit /b 0
)

echo  New version available: %LATEST_TAG% ^(%REMOTE_COMMIT%^)
echo.

:: ============================================================================
:: Step 2: Apply update
:: ============================================================================
echo  [2/3] Applying update...
echo  -------------------------

"%GIT_EXE%" config advice.detachedHead false
"%GIT_EXE%" checkout -q --force %LATEST_TAG%

if %errorlevel% neq 0 (
    echo.
    echo  ERROR: Failed to apply update.
    echo.
    echo  Please try again, or manually update by re-downloading the portable package.
    echo.
    pause
    popd
    exit /b 1
)

echo  Update applied successfully.
echo.

:: ============================================================================
:: Step 3: Update dependencies
:: ============================================================================
echo  [3/3] Updating dependencies...
echo  -------------------------------

"%PYTHON_EXE%" -m pip install --no-warn-script-location -r requirements.txt

if %errorlevel% neq 0 (
    echo.
    echo  WARNING: Some dependencies may not have updated correctly.
    echo.
    echo  The application may still work. If you encounter issues,
    echo  please run setup.bat again.
    echo.
)

:: ============================================================================
:: Update Complete
:: ============================================================================

:: Return to the original directory
popd

echo.
echo  ========================================
echo   Update Complete!
echo  ========================================
echo.
echo  Updated from %CURRENT_COMMIT% to %LATEST_TAG% ^(%REMOTE_COMMIT%^)
echo.
echo  You can now start MangaTranslator using:
echo    %REPO_DIR%\start-webui.bat
echo.
pause
