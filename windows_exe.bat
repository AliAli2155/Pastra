@echo off
rem Builds Pastra for Windows and makes a zip to send to a friend.
rem Needs Visual Studio 2022 with "Desktop development with C++".
cd /d "%~dp0"

if not exist windows\runner (
  echo [1/4] Creating the Windows folder...
  call flutter create --platforms windows --project-name pastra --org io.github.aliali2155 .
  if errorlevel 1 goto fail
)

echo [2/4] Setting the window name and icon...
call dart run tool/post_create.dart
if errorlevel 1 goto fail

echo [3/4] Building - the first time takes a few minutes...
call flutter build windows --release
if errorlevel 1 goto fail

set OUT=build\windows\x64\runner\Release
echo [4/4] Packing...
rem Visual C++ runtime files, for computers that do not have them
for %%f in (msvcp140.dll vcruntime140.dll vcruntime140_1.dll) do (
  if exist "%SystemRoot%\System32\%%f" copy /y "%SystemRoot%\System32\%%f" "%OUT%\" >nul
)
if exist Pastra-Windows.zip del Pastra-Windows.zip
powershell -NoProfile -Command "Compress-Archive -Path '%OUT%\*' -DestinationPath 'Pastra-Windows.zip' -Force"
if errorlevel 1 goto fail

echo.
echo Ready: %CD%\Pastra-Windows.zip
echo Your friend unzips it into a folder and runs pastra.exe.
pause
exit /b 0

:fail
echo.
echo ERROR: see the message above.
pause
exit /b 1
