@echo off
rem Dust Trail launcher: compatibility renderer for older graphics cards.
cd /d "%~dp0"
set "EXE="
if exist "Godot_v4.3-stable_win64_console.exe" set "EXE=Godot_v4.3-stable_win64_console.exe"
if not defined EXE for %%F in (Godot*_console.exe) do if not defined EXE set "EXE=%%F"
if not defined EXE for %%F in (Godot*.exe) do if not defined EXE set "EXE=%%F"
if not defined EXE for %%F in (godot.exe) do if not defined EXE set "EXE=%%~$PATH:F"
if not defined EXE (
  echo Godot 4.3 not found. Download it from https://godotengine.org/download/archive/4.3-stable/ and put the .exe in this folder or on your PATH.
  pause
  exit /b 1
)
"%EXE%" --path . --rendering-method gl_compatibility
echo.
echo ---- Game closed (exit code %errorlevel%). If it did not start, your GPU may not support Vulkan: use Play.bat instead. ----
pause
