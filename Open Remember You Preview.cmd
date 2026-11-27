@echo off
setlocal
cd /d "%~dp0"
if not exist "build\web\flutter_bootstrap.js" (
  echo The Flutter preview build is missing. See README.md for build steps.
  pause
  exit /b 1
)
python -c "import sys" >nul 2>&1
if errorlevel 1 (
  echo Python is required to serve the preview from this computer.
  pause
  exit /b 1
)
echo Keep this window open while testing Remember You.
python tool\serve_preview.py --open
pause
