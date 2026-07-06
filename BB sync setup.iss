#define MyAppName "BB sync"
#define MyAppVersion "2.1.1"
#define MyAppPublisher "BB sync"
#define MyAppExeName "BB sync.exe"

[Setup]
AppId={{B6B9A4D3-7C5A-4A31-9A71-0F4E7E1C2211}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
OutputDir=C:\Users\benny.bolognino\Desktop\BB sync
OutputBaseFilename=BB-sync-Setup-2.1.1
Compression=lzma
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest

[Files]
Source: "C:\Users\benny.bolognino\Desktop\BB sync\BB sync.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Avvia {#MyAppName}"; Flags: nowait postinstall skipifsilent
