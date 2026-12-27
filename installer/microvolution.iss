; Installer Windows. Uso:  ISCC.exe installer\microvolution.iss
#define Version "0.6.1"
[Setup]
AppId={{7C0B6A57-3B0F-4E0B-9E0C-51B2D4F0A9C2}
AppName=MICROVOLUTION
AppVersion={#Version}
AppPublisher=Crono Games Studio
DefaultDirName={autopf}\MICROVOLUTION
DefaultGroupName=MICROVOLUTION
DisableProgramGroupPage=yes
; Installazione per l'utente corrente: non serve la password di amministratore.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\builds\installer
OutputBaseFilename=MICROVOLUTION-{#Version}-Setup
SetupIconFile=..\assets\icons\export\windows.ico
UninstallDisplayIcon={app}\MICROVOLUTION.exe
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
[Languages]
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"
[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
[Files]
Source: "..\builds\windows\MICROVOLUTION.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\builds\windows\MICROVOLUTION.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "LICENZA_GODOT.txt"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autoprograms}\MICROVOLUTION"; Filename: "{app}\MICROVOLUTION.exe"
Name: "{autodesktop}\MICROVOLUTION"; Filename: "{app}\MICROVOLUTION.exe"; Tasks: desktopicon
[Run]
Filename: "{app}\MICROVOLUTION.exe"; Description: "{cm:LaunchProgram,MICROVOLUTION}"; Flags: nowait postinstall skipifsilent
; La disinstallazione non tocca i salvataggi del giocatore, che stanno nella cartella dati utente.
