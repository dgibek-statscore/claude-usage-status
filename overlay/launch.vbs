' Starts the usage overlay without a console window.
' Usage: wscript.exe launch.vbs "<path to usage-overlay.ps1>"
Dim ps1
ps1 = WScript.Arguments(0)
CreateObject("WScript.Shell").Run "powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """", 0, False
