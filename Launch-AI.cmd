@echo off
rem cspell:words errorlevel
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Launch-AI.ps1"
if errorlevel 1 pause
