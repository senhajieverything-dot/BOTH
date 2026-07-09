@echo off
setlocal enabledelayedexpansion
title MangaTranslator Portable Setup

:: ============================================================================
::  MangaTranslator Universal Portable Setup (Windows)
:: ============================================================================
::  This script will:
::    1. Verify the directory structure and portable Python
::    2. Detect your GPU (NVIDIA CUDA or CPU fallback)
::    3. Install the appropriate PyTorch version
::    4. Install all required dependencies
::    5. Optionally install Nunchaku for Flux.1 Kontext inpainting (CUDA only)
::    6. Generate the start-webui.bat launcher
:: ============================================================================

:: --- Configuration ---
set REPO_DIR=MangaTranslator
set REPO_URL=https://github.com/meangrinch/MangaTranslator.git
set PYTHON_EXE=.\runtime\python.exe
set GIT_EXE=.\deps\git\bin\git.exe
:: --- End Configuration ---

:: --- State Variables ---
set HAS_NVIDIA=0
set HAS_AMD=0
set HAS_INTEL=0
set IS_LEGACY=0
set IS_ROCM_LEGACY=0
set GPU_NAME=Unknown
set INSTALL_MODE=cpu

cls
echo.
echo  ========================================
echo   MangaTranslator Portable Setup
echo  ========================================
echo.
echo  This setup wizard will configure MangaTranslator for your system.
echo.
echo  What this script will do:
echo    - Verify the portable environment
echo    - Detect your GPU and install the appropriate PyTorch version
echo    - Install all required Python dependencies
echo    - Create a launcher script for easy startup
echo.
echo  Requirements:
echo    - Internet connection (for downloading packages)
echo    - ~6 GB of disk space
echo    - 5-15 minutes depending on your connection speed
echo.
pause
echo.

:: ============================================================================
:: STEP 1: Pre-flight Checks
:: ============================================================================
echo.
echo  [Step 1/6] Verifying directory structure...
echo  --------------------------------------------

:: Check if we're in the right place
if not exist "%REPO_DIR%" (
    echo.
    echo  ERROR: The '%REPO_DIR%' folder was not found.
    echo.
    echo  Please ensure this script is located in the same folder as
    echo  the '%REPO_DIR%' directory, like this:
    echo.
    echo    MangaTranslator_portable\
    echo      ├── setup.bat          ^<-- You are here
    echo      ├── MangaTranslator\   ^<-- This folder must exist
    echo      └── ...
    echo.
    pause
    exit /b 1
)

:: Change into the repository directory
pushd "%REPO_DIR%"

:: Check for portable Python
if not exist "%PYTHON_EXE%" (
    echo.
    echo  ERROR: Portable Python not found at '%REPO_DIR%\runtime\python.exe'
    echo.
    echo  Please ensure the 'runtime' folder containing the portable Python
    echo  installation is present inside the '%REPO_DIR%' directory.
    echo.
    pause
    popd
    exit /b 1
)

:: Check for bundled Git
if not exist "%GIT_EXE%" (
    echo.
    echo  ERROR: Bundled Git not found at '%REPO_DIR%\deps\git\bin\git.exe'
    echo.
    echo  Please ensure the 'deps' folder containing the portable Git
    echo  installation is present inside the '%REPO_DIR%' directory.
    echo.
    pause
    popd
    exit /b 1
)

:: Get Python version for display
for /f "tokens=*" %%i in ('"%PYTHON_EXE%" --version 2^>^&1') do set PYTHON_VERSION=%%i
echo.
echo  [OK] Directory structure verified
echo  [OK] Portable Python found: %PYTHON_VERSION%
echo  [OK] Portable Git found
echo.

:: Add bundled Git to PATH so pip can invoke git for VCS dependencies (e.g. diffusers @ git+https://...)
set "PATH=%CD%\deps\git\bin;%CD%\deps\git\usr\bin;%PATH%"

:: Download or update repository files
echo.
echo  Checking repository files...
echo.

REM Check if .git folder exists
if exist ".git" (
    echo  Git repository exists. Fetching latest files...
    "%GIT_EXE%" fetch -q origin --tags
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to fetch repository files.
        echo  Please check your internet connection.
        echo.
        pause
        popd
        exit /b 1
    )
    REM Get the latest tag
    for /f "tokens=*" %%t in ('"%GIT_EXE%" tag --sort=-v:refname') do (
        set LATEST_TAG=%%t
        goto :got_setup_tag1
    )
    :got_setup_tag1
    if "!LATEST_TAG!"=="" (
        echo.
        echo  ERROR: No tags found in the repository.
        echo.
        pause
        popd
        exit /b 1
    )
    echo  Checking out latest release: !LATEST_TAG!
    "%GIT_EXE%" config advice.detachedHead false
    "%GIT_EXE%" checkout -q "!LATEST_TAG!" -- .
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to checkout repository files.
        echo.
        pause
        popd
        exit /b 1
    )
) else (
    echo  Initializing Git repository...
    "%GIT_EXE%" init -q -b main
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to initialize Git repository.
        echo.
        pause
        popd
        exit /b 1
    )
    "%GIT_EXE%" remote add origin %REPO_URL%
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to add remote repository.
        echo.
        pause
        popd
        exit /b 1
    )
    echo  Fetching repository files...
    "%GIT_EXE%" fetch -q origin --tags
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to fetch repository files.
        echo  Please check your internet connection.
        echo.
        pause
        popd
        exit /b 1
    )
    REM Get the latest tag
    for /f "tokens=*" %%t in ('"%GIT_EXE%" tag --sort=-v:refname') do (
        set LATEST_TAG=%%t
        goto :got_setup_tag2
    )
    :got_setup_tag2
    if "!LATEST_TAG!"=="" (
        echo.
        echo  ERROR: No tags found in the repository.
        echo.
        pause
        popd
        exit /b 1
    )
    echo  Checking out latest release: !LATEST_TAG!
    "%GIT_EXE%" config advice.detachedHead false
    "%GIT_EXE%" checkout -q "!LATEST_TAG!"
    if !errorlevel! neq 0 (
        echo.
        echo  ERROR: Failed to checkout repository files.
        echo.
        pause
        popd
        exit /b 1
    )
)

echo.
echo  [OK] Repository files checked successfully ^(version: !LATEST_TAG!^)
echo.

:: Verify requirements.txt exists after download attempt
if not exist "requirements.txt" (
    echo.
    echo  ERROR: requirements.txt still not found after download attempt.
    echo.
    echo  Please check your internet connection and try again.
    echo.
    pause
    popd
    exit /b 1
)

:: ============================================================================
:: STEP 2: GPU Detection
:: ============================================================================
echo.
echo  [Step 2/6] Detecting GPU...
echo  ----------------------------
echo.
echo  Scanning for GPU hardware...
echo.

:: Check for NVIDIA GPU first via nvidia-smi (most reliable)
where nvidia-smi >nul 2>&1
if %errorlevel%==0 (
    for /f "tokens=1,2,* delims=:" %%a in ('nvidia-smi -L 2^>nul') do (
        set "GPU_RAW=%%b"
        for /f "tokens=1 delims=(" %%n in ("!GPU_RAW!") do (
            set "GPU_NAME=%%n"
            set "GPU_NAME=!GPU_NAME:~1!"
            set HAS_NVIDIA=1
        )
        goto :check_rtx50
    )
)
:check_rtx50

    :: Check for Legacy NVIDIA GPUs (10-series, 9-series, TITAN)
if %HAS_NVIDIA%==1 (
    echo !GPU_NAME! | findstr /C:"GTX 10" >nul && set IS_LEGACY=1
    echo !GPU_NAME! | findstr /C:"GTX 9" >nul && set IS_LEGACY=1
    echo !GPU_NAME! | findstr /i "TITAN" >nul && set IS_LEGACY=1
)

:: If no NVIDIA, check for Intel Arc or AMD via PowerShell
if %HAS_NVIDIA%==0 (
    :: Use PowerShell to get GPU info (works on Windows 10/11)
    for /f "tokens=*" %%g in ('powershell -NoProfile -Command "Get-CimInstance -ClassName Win32_VideoController | ForEach-Object { $_.Caption }" 2^>nul') do (
        set "GPU_CHECK=%%g"
        
        :: Check for Intel Arc
        echo !GPU_CHECK! | findstr /i "Intel" >nul && (
            echo !GPU_CHECK! | findstr /i "Arc" >nul && (
                if !HAS_INTEL!==0 (
                    set GPU_NAME=!GPU_CHECK!
                    set HAS_INTEL=1
                )
            )
        )
        
        :: Check for AMD
        echo !GPU_CHECK! | findstr /i "AMD Radeon" >nul && (
            if !HAS_INTEL!==0 if !HAS_AMD!==0 (
                set GPU_NAME=!GPU_CHECK!
                set HAS_AMD=1
            )
        )
    )
)

:: Display detection results and set install mode
if %HAS_NVIDIA%==1 (
    echo.
    if %IS_LEGACY%==1 (
        echo  [OK] Legacy NVIDIA GPU detected: !GPU_NAME!
        echo.
        echo  Your system has a legacy NVIDIA GPU.
        echo  PyTorch will be installed with CUDA 12.8 for compatibility.
    ) else (
        echo  [OK] NVIDIA GPU detected: !GPU_NAME!
        echo.
        echo  Your system has a NVIDIA GPU.
        echo  PyTorch will be installed with CUDA 13.0.
    )
    echo.
    set INSTALL_MODE=cuda
) else if %HAS_INTEL%==1 (
    echo.
    echo  [OK] Intel Arc GPU detected: !GPU_NAME!
    echo.
    echo  Your system has an Intel Arc GPU.
    echo  PyTorch will be installed with XPU support.
    echo.
    echo  Note: Intel GPU drivers should already be installed on Windows 10/11.
    echo        Nunchaku ^(Flux.1 Kontext inpainting^) is not available for Intel GPUs.
    echo        Flux.2 Klein ^(SDNQ^) and OpenCV inpainting will be used instead.
    echo.
    set INSTALL_MODE=xpu
) else if %HAS_AMD%==1 (
    :: Check for legacy AMD GPUs (Radeon VII - need ROCm 6.4)
    echo !GPU_NAME! | findstr /i "Radeon VII" >nul && set IS_ROCM_LEGACY=1
    
    echo.
    if !IS_ROCM_LEGACY!==1 (
        echo  [OK] Legacy AMD GPU detected: !GPU_NAME!
        echo.
        echo  Your system has a legacy AMD GPU.
        echo  PyTorch will be installed with ROCm 6.4 for compatibility.
    ) else (
        echo  [OK] AMD GPU detected: !GPU_NAME!
        echo.
        echo  Your system has an AMD GPU.
        echo  PyTorch will be installed with ROCm 7.1.
    )
    echo.
    echo  Note: Nunchaku ^(Flux.1 Kontext inpainting^) is not available for AMD GPUs.
    echo        Flux.2 Klein ^(SDNQ^) and OpenCV inpainting will be used instead.
    echo.
    echo  Options:
    echo    1. Install with ROCm support ^(requires ROCm installed^)
    echo    2. Install CPU version ^(works without ROCm^)
    echo.
    set /p amd_choice="  Install ROCm version? (Y=ROCm, N=CPU): "
    if /i "!amd_choice!"=="Y" (
        set INSTALL_MODE=rocm
    ) else (
        set INSTALL_MODE=cpu
    )
) else (
    echo.
    echo  [!!] No NVIDIA, Intel Arc, or AMD GPU detected.
    echo.
    echo  MangaTranslator will run in CPU mode. This is fully functional but
    echo  may be slower for AI-powered features.
    echo.
    echo  Note: If you have a GPU but it wasn't detected, ensure:
    echo    - NVIDIA: Install drivers and verify nvidia-smi works
    echo    - Intel Arc: Install latest Intel GPU drivers
    echo    - AMD: Install AMD GPU drivers
    echo.
    set /p confirm_cpu="  Continue with CPU-only installation? (Y/N): "
    if /i not "!confirm_cpu!"=="Y" (
        echo.
        echo  Setup cancelled. Please install GPU drivers and try again.
        echo.
        pause
        popd
        exit /b 1
    )
    set INSTALL_MODE=cpu
)

:: ============================================================================
:: STEP 3: Install PyTorch
:: ============================================================================
echo.
echo  [Step 3/6] Installing PyTorch...
echo  ---------------------------------

if "%INSTALL_MODE%"=="cuda" (
    if %IS_LEGACY%==1 (
        echo.
        echo  Installing PyTorch with CUDA 12.8 support ^(Legacy GPU fallback^)...
        echo  This is a large download ^(~2.9 GB^) and may take several minutes.
        echo.
        "%PYTHON_EXE%" -m pip install --no-warn-script-location torch==2.10.0+cu128 torchvision==0.25.0+cu128 --extra-index-url https://download.pytorch.org/whl/cu128
    ) else (
        echo.
        echo  Installing PyTorch with CUDA 13.0 support...
        echo  This is a large download ^(~1.9 GB^) and may take several minutes.
        echo.
        "%PYTHON_EXE%" -m pip install --no-warn-script-location torch==2.10.0+cu130 torchvision==0.25.0+cu130 --extra-index-url https://download.pytorch.org/whl/cu130
    )
) else if "%INSTALL_MODE%"=="xpu" (
    echo.
    echo  Installing PyTorch with Intel XPU support...
    echo  This may take several minutes.
    echo.
    "%PYTHON_EXE%" -m pip install --no-warn-script-location torch==2.10.0+xpu torchvision==0.25.0+xpu --extra-index-url https://download.pytorch.org/whl/xpu
) else if "%INSTALL_MODE%"=="rocm" (
    if %IS_ROCM_LEGACY%==1 (
        echo.
        echo  Installing PyTorch with ROCm 6.4 support ^(Legacy GPU fallback^)...
        echo  This is a large download and may take several minutes.
        echo.
        "%PYTHON_EXE%" -m pip install --no-warn-script-location torch==2.9.1+rocm6.4 torchvision==0.24.1+rocm6.4 --extra-index-url https://download.pytorch.org/whl/rocm6.4
    ) else (
        echo.
        echo  Installing PyTorch with ROCm 7.1 support...
        echo  This is a large download and may take several minutes.
        echo.
        "%PYTHON_EXE%" -m pip install --no-warn-script-location torch==2.10.0+rocm7.1 torchvision==0.25.0+rocm7.1 --extra-index-url https://download.pytorch.org/whl/rocm7.1
    )
) else (
    echo.
    echo  Installing PyTorch ^(CPU version^)...
    echo  This may take several minutes.
    echo.
    "%PYTHON_EXE%" -m pip install --no-warn-script-location torch torchvision
)

if %errorlevel% neq 0 (
    echo.
    echo  ERROR: Failed to install PyTorch.
    echo.
    echo  Please check:
    echo    - Your internet connection
    echo    - Available disk space
    echo    - The error messages above
    echo.
    pause
    popd
    exit /b 1
)

echo.
echo  [OK] PyTorch installed successfully
echo.

:: ============================================================================
:: STEP 4: Install Dependencies
:: ============================================================================
echo.
echo  [Step 4/6] Installing dependencies...
echo  --------------------------------------
echo.
echo  Installing packages from requirements.txt...
echo.

"%PYTHON_EXE%" -m pip install --no-warn-script-location -r requirements.txt

if %errorlevel% neq 0 (
    echo.
    echo  ERROR: Failed to install dependencies from requirements.txt.
    echo.
    echo  Please check your internet connection and the error messages above.
    echo.
    pause
    popd
    exit /b 1
)

echo.
echo  [OK] All dependencies installed successfully
echo.

:: ============================================================================
:: STEP 5: Optional Nunchaku Installation (CUDA only)
:: ============================================================================
echo.
echo  [Step 5/6] Optional: Nunchaku (Flux.1 Kontext Inpainting)
echo  --------------------------------------------------------

if "%INSTALL_MODE%"=="cuda" goto :install_nunchaku_cuda
if "%INSTALL_MODE%"=="xpu" goto :skip_nunchaku_xpu
if "%INSTALL_MODE%"=="rocm" goto :skip_nunchaku_rocm
goto :skip_nunchaku_cpu

:install_nunchaku_cuda
    echo.
    echo  Nunchaku allows the use of a specialized quant of the Flux.1 Kontext model for enhanced memory savings and speed.
    echo.
    echo  This feature:
    echo    - Requires a Hugging Face token
    echo    - Requires at least ~6 GB VRAM
    echo.
    echo  If you skip this, other inpainting methods are still available.
    echo.
    set /p install_nunchaku="  Install Nunchaku for Flux.1 Kontext inpainting? (Y/N): "
    
    if /i "!install_nunchaku!"=="Y" goto :do_install_nunchaku
    goto :skip_nunchaku_action

:do_install_nunchaku
    echo.
    echo  Installing Nunchaku for Python 3.13...
    echo.
    if %IS_LEGACY%==1 (
        "%PYTHON_EXE%" -m pip install --no-warn-script-location https://github.com/nunchaku-ai/nunchaku/releases/download/v1.2.1/nunchaku-1.2.1+cu12.8torch2.10-cp313-cp313-win_amd64.whl
    ) else (
        "%PYTHON_EXE%" -m pip install --no-warn-script-location https://github.com/nunchaku-ai/nunchaku/releases/download/v1.2.1/nunchaku-1.2.1+cu13.0torch2.10-cp313-cp313-win_amd64.whl
    )
    
    if !errorlevel! neq 0 goto :nunchaku_failed
    
    echo.
    echo  [OK] Nunchaku installed successfully
    echo.
    goto :end_nunchaku_step

:nunchaku_failed
    echo.
    echo  WARNING: Failed to install Nunchaku.
    echo.
    echo  The application will still work, but Flux.1 Kontext (Nunchaku)
    echo  will not be available. Other inpainting methods are still available.
    echo.
    goto :end_nunchaku_step

:skip_nunchaku_action
    echo.
    echo  Skipping Nunchaku.
    echo.
    goto :end_nunchaku_step

:skip_nunchaku_xpu
    echo.
    echo  Nunchaku ^(Flux.1 Kontext inpainting^) is only available for NVIDIA GPUs.
    echo  Other inpainting methods are available.
    echo.
    goto :end_nunchaku_step

:skip_nunchaku_rocm
    echo.
    echo  Nunchaku ^(Flux.1 Kontext inpainting^) is only available for NVIDIA GPUs.
    echo  Other inpainting methods are available.
    echo.
    goto :end_nunchaku_step

:skip_nunchaku_cpu
    echo.
    echo  Nunchaku ^(Flux.1 Kontext inpainting^) is only available for NVIDIA GPUs.
    echo  Other inpainting methods are available.
    echo.
    goto :end_nunchaku_step

:end_nunchaku_step

:: ============================================================================
:: STEP 6: Generate Launcher Script
:: ============================================================================
echo.
echo  [Step 6/6] Creating launcher script...
echo  ---------------------------------------

:: Create start-webui.bat
(
echo @echo off
echo :: MangaTranslator Launcher - Generated by setup.bat
echo :: Change to script directory to ensure Python finds all local modules
echo cd /d "%%~dp0"
echo.
echo echo Launching MangaTranslator...
echo runtime\python.exe app.py %%* --open-browser
echo pause
) > start-webui.bat

if exist "start-webui.bat" (
    echo.
    echo  [OK] Launcher script created: %REPO_DIR%\start-webui.bat
    echo.
) else (
    echo.
    echo  WARNING: Failed to create launcher script.
    echo  You can still run the application manually with:
    echo    cd %REPO_DIR%
    echo    runtime\python.exe app.py --open-browser
    echo.
)

:: ============================================================================
:: Setup Complete
:: ============================================================================

:: Return to the original directory
popd

echo.
echo  ========================================
echo   Setup Complete!
echo  ========================================
echo.
echo  Configuration Summary:
if "%INSTALL_MODE%"=="cuda" (
    if %IS_LEGACY%==1 (
echo    - PyTorch: CUDA 12.8 ^(Legacy Fallback^)
    ) else (
echo    - PyTorch: CUDA 13.0
    )
echo    - GPU: !GPU_NAME!
) else if "%INSTALL_MODE%"=="xpu" (
echo    - PyTorch: Intel XPU
echo    - GPU: !GPU_NAME!
) else if "%INSTALL_MODE%"=="rocm" (
    if %IS_ROCM_LEGACY%==1 (
echo    - PyTorch: ROCm 6.4 ^(Legacy Fallback^)
    ) else (
echo    - PyTorch: ROCm 7.1
    )
echo    - GPU: !GPU_NAME!
) else (
echo    - PyTorch: CPU
)
echo.
echo  To start MangaTranslator:
echo    1. Open the '%REPO_DIR%' folder
echo    2. Double-click 'start-webui.bat'
echo.
echo  The web interface will open in your default browser.
echo.
echo  For updates, run 'update.bat' from this folder.
echo.
pause
