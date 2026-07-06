#define MyAppName "BB sync"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "BB"
#define MyAppExeName "BB sync.exe"

[Setup]
AppId={{A4CB6C51-5B9E-4F09-B0B5-100000000001}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\BB sync
DefaultGroupName=BB sync
DisableProgramGroupPage=yes
LicenseFile=..\build\LICENSE-Freeware.txt
InfoBeforeFile=..\build\WELCOME.txt
OutputDir=..\dist
OutputBaseFilename=BB-sync-Setup-1.0.1
Compression=lzma
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\branding\bb-sync-setup.ico
UninstallDisplayIcon={app}\BB sync.exe
WizardImageFile=..\branding\installer-wizard.bmp
WizardSmallImageFile=..\branding\installer-small.bmp

[Languages]
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "Crea icona sul desktop"; GroupDescription: "Icone aggiuntive:"

[Files]
Source: "..\dist\BB sync.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\branding\bb-sync.ico"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\branding\bb-sync-icon-256.png"; DestDir: "{app}\branding"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\branding\bb-sync-header-1600x420.png"; DestDir: "{app}\branding"; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{group}\BB sync"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\BB sync"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Avvia BB sync"; Flags: nowait postinstall skipifsilent

[Messages]
italian.WelcomeLabel1=Benvenuto nel setup di BB sync
italian.WelcomeLabel2=Questa procedura installera BB sync sul tuo computer.%n%nBB sync monitora FTP, file locali e cartelle, aggiornando i file solo quando cambiano davvero.
italian.LicenseLabel=Accordo di licenza gratuito
italian.InfoBeforeLabel=Messaggio di benvenuto


