@echo off
rem Full LoRA run on the laptop (task 12). Started detached so it outlives the ssh session:
rem   powershell -c "Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine='cmd /c C:\tb-train\scripts\run1.bat'}"
cd /d C:\tb-train
C:\tb-train\venv\Scripts\python.exe scripts\train_lora.py --model models\LFM2.5-1.2B-Instruct --data data --out out\run1 --bits 16 --epochs 2 --accum 16 --eval-every 50 --dev-size 120 > out_run1.log 2> out_run1.err
