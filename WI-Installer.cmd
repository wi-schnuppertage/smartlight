@echo off
setlocal
title WI-Schnuppertag

:: =====================================================================
:: Startet die Schulung mit einem frischen Template.
:: 1. Laedt den aktuellen Stand des Repos als ZIP (kein Git noetig)
:: 2. Ohne Internet: verwendet den zuletzt geladenen Stand
:: 3. Fuehrt Install\install.ps1 aus dem Repo aus
:: Diese Datei aendert sich nie. Alle Logik liegt im Repo.
:: =====================================================================

set "REPO=wi-schnuppertage/smartlight"
:: Branch: heads/main   Tag: tags/stable
set "REF=heads/main"

set "CACHE=%LOCALAPPDATA%\WI-Schnuppertag"
set "ZIP=%TEMP%\wi-template.zip"
set "TMPX=%TEMP%\wi-template"
set "PS1=%CACHE%\repo\Install\install.ps1"

echo Lade aktuelles WI-Schnupperprojekt...

if exist "%TMPX%" rmdir /s /q "%TMPX%"
mkdir "%TMPX%"

:: Direkt von codeload laden (spart die Weiterleitung von github.com/.../archive/...)
set "URL=https://codeload.github.com/%REPO%/zip/refs/%REF%"
set "TRY=1"

:download
:: Versuch 1: curl mit Retries und ohne harte Zertifikats-Sperrlistenpruefung
::             (Cisco-Portal/SSL-Inspection blockiert oft den CRL-Server -> curl-Fehler 35)
:: Versuch 2: .NET WebClient mit System-Proxy und Windows-Anmeldung
powershell -NoProfile -Command "$j = Start-Job { Remove-Item $env:ZIP -ErrorAction SilentlyContinue; $u = $env:URL + '?nocache=' + (Get-Random); $e = & curl.exe -fsSL --retry 3 --retry-delay 2 --retry-all-errors --connect-timeout 20 --max-time 180 --ssl-revoke-best-effort -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' -o $env:ZIP $u 2>&1; $c = $LASTEXITCODE; if ($c -eq 0) { 'OK'; return }; ('curl-Fehler ' + $c + ': ' + ($e | ForEach-Object { $_.ToString() } | Select-Object -Last 1)); try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; $wc = New-Object Net.WebClient; $wc.Proxy = [Net.WebRequest]::GetSystemWebProxy(); $wc.Proxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials; $wc.Headers.Add('Cache-Control', 'no-cache'); $wc.Headers.Add('Pragma', 'no-cache'); $wc.DownloadFile(($env:URL + '?nocache=' + (Get-Random)), $env:ZIP); 'Fallback-Download erfolgreich.'; 'OK' } catch { ('Fallback-Fehler: ' + $_.Exception.Message); 'FAIL' } }; while ($j.State -eq 'Running') { Write-Host -NoNewline '.'; Start-Sleep -Milliseconds 400 }; Write-Host ''; $r = @(Receive-Job $j 2>$null); if ($r.Count -eq 0) { exit 1 }; $r | Select-Object -SkipLast 1 | ForEach-Object { Write-Host $_ }; if ($r[-1] -eq 'OK') { exit 0 } else { exit 1 }"
if not errorlevel 1 goto :unzip
if not "%TRY%"=="1" goto :offline
:: Cisco-Portal gibt GitHub teils erst nach einem Browser-Aufruf frei.
:: Daher: GitHub unsichtbar mit Edge (headless) laden, danach erneut versuchen.
:: Ohne Edge: GitHub im Standardbrowser oeffnen.
set "TRY=2"
echo Download blockiert. Rufe GitHub im Browser auf und versuche es erneut...
powershell -NoProfile -Command "$edge = @(${env:ProgramFiles(x86)}, $env:ProgramFiles) | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'Microsoft\Edge\Application\msedge.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1; $url = 'https://github.com/' + $env:REPO + '?nocache=' + (Get-Random); if (-not $edge) { Start-Process $url; Start-Sleep -Seconds 8; exit }; $p = Start-Process $edge -ArgumentList '--headless=new','--disable-gpu','--no-first-run',('--user-data-dir=' + $env:TEMP + '\wi-edge'),'--dump-dom',$url -WindowStyle Hidden -RedirectStandardOutput ($env:TEMP + '\wi-edge.html') -RedirectStandardError ($env:TEMP + '\wi-edge.log') -PassThru; if (-not $p.WaitForExit(20000)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }"
goto :download

:unzip
echo Entpacke...
tar -xf "%ZIP%" -C "%TMPX%" || goto :offline

set "NEW="
for /d %%D in ("%TMPX%\*") do set "NEW=%%D"
if not defined NEW goto :offline
if not exist "%NEW%\Install\install.ps1" goto :offline

:: Neuen Stand einsetzen, alten erst nach Erfolg loeschen
if not exist "%CACHE%" mkdir "%CACHE%"
if exist "%CACHE%\repo.old" rmdir /s /q "%CACHE%\repo.old"
if exist "%CACHE%\repo" move "%CACHE%\repo" "%CACHE%\repo.old" >nul
if exist "%CACHE%\repo" goto :offline
move "%NEW%" "%CACHE%\repo" >nul
if errorlevel 1 (
    if exist "%CACHE%\repo.old" move "%CACHE%\repo.old" "%CACHE%\repo" >nul
    goto :offline
)
if exist "%CACHE%\repo.old" rmdir /s /q "%CACHE%\repo.old"
goto :run

:offline
if exist "%PS1%" (
    echo [WARNUNG] Download nicht moeglich. Verwende zuletzt geladenen Stand.
    goto :run
)
echo [FEHLER] Download fehlgeschlagen und kein lokaler Stand vorhanden.
echo Bitte Internetverbindung pruefen.
pause
exit /b 1

:run
del "%ZIP%" >nul 2>&1
rmdir /s /q "%TMPX%" >nul 2>&1

powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Launcher "%~f0"
if errorlevel 1 (
    echo.
    echo [FEHLER] Installation fehlgeschlagen. Log: %TEMP%\wi-install.log
    pause
    exit /b 1
)
exit /b 0
