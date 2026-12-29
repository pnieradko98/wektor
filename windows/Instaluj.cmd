@echo off
cd /d "%~dp0"
echo Instalacja Wektora. Pozostaw to okno otwarte do konca.
py -3.11 -V >nul 2>&1 || winget install --id Python.Python.3.11 -e --scope user --accept-package-agreements --accept-source-agreements
set "PY=%LocalAppData%\Programs\Python\Python311\python.exe"
if exist "%PY%" ("%PY%" -m venv .venv) else (py -3.11 -m venv .venv)
if errorlevel 1 goto blad
.venv\Scripts\python -m pip install -r requirements.txt || goto blad
where ollama >nul 2>&1 || if not exist "%LocalAppData%\Programs\Ollama\ollama.exe" winget install --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
set "PATH=%PATH%;%LocalAppData%\Programs\Ollama"
ollama list >nul 2>&1 || start "Ollama" /min ollama serve
timeout /t 4 /nobreak >nul
ollama pull qwen3:8b || goto blad
.venv\Scripts\python pobierz.py || goto blad
echo Gotowe. Kolejnym razem kliknij Uruchom.cmd.
call Uruchom.cmd
exit /b
:blad
echo Instalacja przerwana. Sprawdz internet i uruchom Instaluj.cmd ponownie.
pause
exit /b 1
