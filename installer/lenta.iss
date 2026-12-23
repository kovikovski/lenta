; Собирает Lenta-Setup.exe: iscc /DVersion=1.0.0 installer\lenta.iss
#ifndef Version
  #define Version "1.0.0"
#endif
[Setup]
AppId={{6E0D7C1B-2B7B-4C55-9C6E-0B8A3F5D71A4}
AppName=Лента
AppVersion={#Version}
AppVerName=Лента {#Version}
AppPublisher=kovikovski
AppPublisherURL=https://github.com/kovikovski/lenta
DefaultDirName={localappdata}\Programs\Lenta
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
DisableWelcomePage=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
CloseApplications=yes
SetupIconFile=lenta.ico
UninstallDisplayIcon={app}\Lenta.exe
UninstallDisplayName=Лента
OutputDir=..\out
OutputBaseFilename=Lenta-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[InstallDelete]
Type: filesandordirs; Name: "{app}\qml"

[Files]
Source: "..\dist\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Лента"; Filename: "{app}\Lenta.exe"
Name: "{autodesktop}\Лента"; Filename: "{app}\Lenta.exe"

[Run]
Filename: "{app}\Lenta.exe"; Description: "Открыть «Ленту»"; Flags: nowait postinstall skipifsilent
