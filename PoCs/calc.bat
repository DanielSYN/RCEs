@echo off
rem SCP: ReEnter Workshop mod LaunchURL payload (proven: calc opened on the host).
rem Keep this file loose next to JetFighters.pak in WorkshopContent and in the server mod folder;
rem the in-pak security validator rejects scripts.
echo %DATE% %TIME% calc.bat launched from "%~dp0" >> "%TEMP%\scp_calc_launch.log"
start "" calc.exe
