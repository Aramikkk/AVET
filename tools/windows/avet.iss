; AVET for Windows: the installer. Built by tools/build-pc.sh, which passes Version, Release (the folder of the built
; program) and Crt (the folder of the Visual C++ libraries the program needs and a fresh Windows may not have).

#define App "AVET"

[Setup]
AppId={{7C1B6E7A-5B0E-4C1B-9E57-3F6B0A9D2A41}
AppName={#App}
AppVersion={#Version}
AppPublisher=AVET
AppPublisherURL=https://github.com/Aramikkk/AVET
DefaultDirName={autopf}\AVET
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=admin
; (Windows 10 and 11, 64-bit: the core and the interface run on nothing older)
MinVersion=10.0.17763
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#Out}
OutputBaseFilename=AVET-Setup-{#Version}
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\avet.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
ru.Autostart=Запускать вместе с Windows
en.Autostart=Start with Windows

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Crt}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Crt}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Crt}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\AVET"; Filename: "{app}\avet.exe"
Name: "{autodesktop}\AVET"; Filename: "{app}\avet.exe"; Tasks: desktopicon

[Run]
; (the same task the program's own switch makes; not ticked unless the user does, and left alone by an update)
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -NonInteractive -Command ""$u = [Security.Principal.WindowsIdentity]::GetCurrent().Name; Register-ScheduledTask -TaskName AVET -Force -Action (New-ScheduledTaskAction -Execute '{app}\avet.exe' -Argument '--autostart') -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $u) -Principal (New-ScheduledTaskPrincipal -UserId $u -LogonType Interactive -RunLevel Highest) -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0)"""; Description: "{cm:Autostart}"; Flags: postinstall unchecked skipifsilent runascurrentuser runhidden waituntilterminated
; (shellexec: the program asks for the administrator's rights itself)
Filename: "{app}\avet.exe"; Description: "{cm:LaunchProgram,AVET}"; Flags: nowait postinstall skipifsilent shellexec
; (an update made by the program itself: it closed to let the installer in, and comes back)
Filename: "{app}\avet.exe"; Flags: nowait shellexec; Check: WizardSilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM avet.exe"; Flags: runhidden; RunOnceId: "StopAVET"
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN AVET /F"; Flags: runhidden; RunOnceId: "NoAutostart"
