#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{66C69871-CCD6-43CC-8BF3-212984AC7C1F}
AppName=Tiqotiqo
AppVersion={#AppVersion}
AppVerName=Tiqotiqo {#AppVersion}
AppPublisher=Tiqotiqo
AppPublisherURL=https://tiqotiqo.github.io
AppSupportURL=https://github.com/Tiqotiqo/Tiqo/issues
AppUpdatesURL=https://github.com/Tiqotiqo/Tiqo/releases
DefaultDirName={autopf}\Tiqotiqo
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\installer
OutputBaseFilename=Tiqotiqo-windows-x64-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\tiqo.exe
UninstallDisplayName=Tiqotiqo
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "Tiqo"; Flags: dontcreatekey uninsdeletevalue
Root: HKCU; Subkey: "Software\Tiqo"; ValueType: none; Flags: dontcreatekey uninsdeletekey

[Icons]
Name: "{autoprograms}\Tiqotiqo"; Filename: "{app}\tiqo.exe"
Name: "{autodesktop}\Tiqotiqo"; Filename: "{app}\tiqo.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\tiqo.exe"; Description: "{cm:LaunchProgram,Tiqotiqo}"; Flags: nowait postinstall skipifsilent
