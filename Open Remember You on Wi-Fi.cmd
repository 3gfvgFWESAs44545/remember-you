@echo off
setlocal
cd /d "%~dp0"
python -B tool\serve_preview.py --lan
if errorlevel 1 pause
