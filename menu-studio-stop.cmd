@echo off
setlocal
cd /d "%~dp0"
pwsh -NoProfile -ExecutionPolicy Bypass -File "tools\stop_menu_studio.ps1" %*
endlocal
