@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -File "%~dp0install.ps1"
if errorlevel 1 (
  echo.
  echo Installer exited with an error. Review the message above.
  pause
)
