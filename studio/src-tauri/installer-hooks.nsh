; Teshii Studio NSIS hooks.
;
; ShellHost runs from resources\shell and keeps its executable and DLLs open.
; The generated installer only checks teshii-studio.exe through the Restart
; Manager, so an upgrade or uninstall could fail to replace the shell files
; while the host is running. Stop it before either file operation and give the
; AppBar teardown a moment to release the work area.

!macro Teshii_StopShellHost
  DetailPrint "Stopping Teshii ShellHost..."
  nsExec::ExecToLog '"$SYSDIR\taskkill.exe" /IM Teshii.ShellHost.exe /F /T'
  Pop $0
  Sleep 1000
!macroend

!macro NSIS_HOOK_PREINSTALL
  !insertmacro Teshii_StopShellHost
!macroend

!macro NSIS_HOOK_PREUNINSTALL
  !insertmacro Teshii_StopShellHost
!macroend

!macro NSIS_HOOK_POSTUNINSTALL
  ; The generated uninstaller only removes files listed by the installer that is
  ; running. Files from older payloads (for example the PDBs shipped before the
  ; shell publish dropped debug symbols) were left behind and kept the install
  ; directory alive. The whole resources tree is app-owned, so sweep it and the
  ; directory itself after the generated cleanup.
  RMDir /r "$INSTDIR\resources"
  RMDir "$INSTDIR"
!macroend
