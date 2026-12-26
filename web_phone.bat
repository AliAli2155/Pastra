@echo off
rem Try Pastra on an iPhone in the same Wi-Fi (this computer is the server).
cd /d "%~dp0"
echo.
echo  The iPhone must be in the SAME Wi-Fi as this computer.
echo  When the build is done (1-2 min), open one of these addresses in Safari:
echo.
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"IPv4"') do for /f "tokens=*" %%b in ("%%a") do echo     http://%%b:8080
echo.
echo  If the Windows firewall asks, choose "Allow".
echo  Press q in this window to stop.
echo.
flutter run -d web-server --release --web-hostname 0.0.0.0 --web-port 8080
pause
