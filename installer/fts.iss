; Installateur Windows de FTS — File Transfer Suite
; Compiler avec Inno Setup 6 :  ISCC.exe installer\fts.iss
; (ou lancer build_all.ps1 à la racine du projet, qui fait tout)
;
; Contenu attendu (produit par build_all.ps1) :
;   release\FTS\fts_desktop.exe + DLL + data\   (application de bureau Flutter)
;   release\FTS\server\Fts.exe                  (serveur Python, sans console)

#define AppName "FTS"
#define AppFullName "FTS — File Transfer Suite"
#define AppVersion "1.0.0"
#define AppExe "fts_desktop.exe"

[Setup]
AppId={{8C3F6B9E-2E4A-4E58-9B2D-6F1A0C7D5E11}
AppName={#AppFullName}
AppVersion={#AppVersion}
AppPublisher=FTS
DefaultDirName={autopf}\FTS
DefaultGroupName=FTS
DisableProgramGroupPage=yes
OutputDir=..\release
OutputBaseFilename=FTS-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#AppExe}
SetupIconFile=..\desktop\windows\runner\resources\app_icon.ico

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "Créer un raccourci sur le Bureau"; GroupDescription: "Raccourcis :"

[Files]
Source: "..\release\FTS\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Dirs]
; Le serveur écrit ses fichiers temporaires (storage, logs) à côté de Fts.exe.
Name: "{app}\server"; Permissions: users-modify

[Icons]
Name: "{group}\FTS"; Filename: "{app}\{#AppExe}"
Name: "{group}\Désinstaller FTS"; Filename: "{uninstallexe}"
Name: "{autodesktop}\FTS"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Autorise le serveur sur le réseau local : évite la fenêtre du pare-feu au premier lancement.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""FTS Serveur"" dir=in action=allow program=""{app}\server\Fts.exe"" enable=yes profile=private,domain"; Flags: runhidden
Filename: "{app}\{#AppExe}"; Description: "Lancer FTS"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""FTS Serveur"""; Flags: runhidden; RunOnceId: "DelFwRule"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\server\storage"
Type: filesandordirs; Name: "{app}\server\logs"
