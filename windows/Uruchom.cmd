@echo off
cd /d "%~dp0"
set GRADIO_ANALYTICS_ENABLED=False
set HF_HUB_OFFLINE=1
set "PATH=%PATH%;%LocalAppData%\Programs\Ollama"
ollama list >nul 2>&1 || start "Ollama" /min ollama serve
.venv\Scripts\python wektor.py
if errorlevel 1 pause
