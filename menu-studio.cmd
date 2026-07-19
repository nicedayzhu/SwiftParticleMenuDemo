@echo off
setlocal
cd /d "%~dp0"
node "tools\menu_designer\launch.mjs" %*
endlocal
