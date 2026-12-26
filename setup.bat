@echo off
setlocal
cd /d "%~dp0"

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter was not found. Install the Flutter SDK first: https://docs.flutter.dev/get-started/install/windows/mobile
  pause
  exit /b 1
)

echo [1/4] Creating the Android and iOS folders (flutter create)...
call flutter create . --project-name pastra --org io.github.aliali2155 --platforms android,ios
if errorlevel 1 goto fail

echo [2/4] Getting the packages (flutter pub get)...
call flutter pub get
if errorlevel 1 goto fail

echo [3/4] Setting the app name and icons...
call dart run tool/post_create.dart
if errorlevel 1 goto fail

echo [4/4] Running the tests (flutter test)...
call flutter test

echo.
echo Ready.
echo   Run on a phone (USB debugging on):  flutter run
echo   Build the APK:                      flutter build apk --release
echo   The APK is in: build\app\outputs\flutter-apk\app-release.apk
pause
exit /b 0

:fail
echo.
echo Something went wrong, see the message above.
pause
exit /b 1
