@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "build=%~dp0"
if not exist "%build%ConfettiAfterparty.exe" set "build=%~dp0..\dist\ConfettiAfterparty-Rebuild\"
if not exist "%build%ConfettiAfterparty.exe" goto missing
cd /d "%build%" || goto missing

rem The packaged seed predates any numbered New Game in this sandbox.
rem Never write into that profile or select a player's later restart.
set "seed=%CD%\saves\all-rooms-sandbox\collection06-v3"
set /a number=0
:choose
set /a number+=1
set "slot=%CD%\saves\all-rooms-tour-%number%"
set "profile=%slot%\collection06-v3"
if exist "%profile%\campaigns\" goto choose
if exist "%profile%\journey-?.save" goto launch
if exist "%profile%\" goto choose
if not exist "%seed%\journey-0.save" goto missing
if not exist "%seed%\journey-1.save" goto missing
mkdir "%profile%" || goto failed
copy /b "%seed%\journey-0.save" "%profile%\journey-0.save" >nul || goto failed
copy /b "%seed%\journey-1.save" "%profile%\journey-1.save" >nul || goto failed

:launch
start "" "%CD%\ConfettiAfterparty.exe" -- --collection-06 "--save-dir=%slot%"
exit /b %errorlevel%

:missing
echo The all-rooms tour needs the Windows rebuild and its original sandbox saves.
pause
exit /b 1

:failed
echo Could not prepare a separate tour save. Check free space and folder permissions.
pause
exit /b 1
