#define MyAppName "BB sync"
#define MyAppVersion "2.1.2"
#define MyAppPublisher "BB sync"
#define MyAppExeName "BB sync.exe"

[Setup]
AppId={{B6B9A4D3-7C5A-4A31-9A71-0F4E7E1C2211}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppComments=Applicazione gratuita per sincronizzazione file e notifiche automatiche
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
OutputDir=C:\Users\benny.bolognino\Desktop\BB sync
OutputBaseFilename=BB sync 2.1.2 Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
SetupIconFile=C:\Users\benny.bolognino\Desktop\BB sync\branding\bb-sync.ico
LicenseFile=C:\Users\benny.bolognino\Desktop\BB sync\branding\license.txt
UninstallDisplayIcon={app}\BB sync.exe

[Languages]
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "Crea un collegamento sul Desktop"; GroupDescription: "Collegamenti:"

[Files]
Source: "C:\Users\benny.bolognino\Desktop\BB sync\BB sync 2.1.2.exe"; DestDir: "{app}"; DestName: "BB sync.exe"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\BB sync.exe"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\BB sync.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\BB sync.exe"; Description: "Avvia {#MyAppName}"; Flags: nowait postinstall skipifsilent

[Code]
procedure InitializeWizard;
begin
  WizardForm.WelcomeLabel1.Caption := 'Benvenuto nel programma di installazione di BB sync';
  WizardForm.WelcomeLabel2.Caption := 'Questa procedura guidata installera BB sync sul computer.' + #13#10 + #13#10 +
    'Applicazione gratuita per sincronizzazione file e notifiche automatiche.';
end;
