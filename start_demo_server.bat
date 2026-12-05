@echo off
echo Starting AERS FastAPI Backend on port 8000...
start "AERS Backend (Port 8000)" cmd /k "cd /d %~dp0backend && ..\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000"
timeout /t 2 >nul
echo Starting Cloudflare Quick Tunnel (copy the https://...trycloudflare.com URL)...
start "AERS Cloudflare Tunnel" cmd /k ""C:\Program Files (x86)\cloudflared\cloudflared.exe" tunnel --no-autoupdate --protocol http2 --edge-ip-version 4 --url http://127.0.0.1:8000"
echo Both windows launched! If the trycloudflare URL changes, paste https://NEW-URL/api/v1 in Demo ^& Server on your phones.
pause
