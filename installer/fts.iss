; Installateur Windows de SenIci
; Compiler avec Inno Setup 6 :  ISCC.exe installer\fts.iss
; (ou lancer build_all.ps1 à la racine du projet, qui fait tout)
;
; Contenu attendu (produit par build_all.ps1 / GitHub Actions) :
;   release\SenIci\SenIci.exe + DLL + data\          (application de bureau Flutter)
;   release\SenIci\server\SenIciServer.exe            (serveur Python, sans console)
;   release\SenIci\server\mobile\SenIci.apk           (application Android distribuée par la page web)

#define AppName "SenIci"
#define AppVersion "1.0.0"
#define AppExe "SenIci.exe"

[Setup]
; AppId inchangé : l'installation met à jour une ancienne version « FTS ».
AppId={{8C3F6B9E-2E4A-4E58-9B2D-6F1A0C7D5E11}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=SenIci
DefaultDirName={autopf}\SenIci
DefaultGroupName=SenIci
DisableProgramGroupPage=yes
OutputDir=..\release
OutputBaseFilename=SenIci-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName=SenIci
SetupIconFile=..\desktop\windows\runner\resources\app_icon.ico

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "Créer un raccourci sur le Bureau"; GroupDescription: "Raccourcis :"

[InstallDelete]
; Restes de l'ancienne version « FTS »
Type: files; Name: "{app}\fts_desktop.exe"
Type: files; Name: "{app}\server\Fts.exe"
Type: files; Name: "{autodesktop}\FTS.lnk"
Type: filesandordirs; Name: "{autoprograms}\FTS"

[Files]
Source: "..\release\SenIci\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Dirs]
; Le serveur écrit ses fichiers temporaires (storage, logs) à côté de SenIciServer.exe.
Name: "{app}\server"; Permissions: users-modify

[Icons]
Name: "{group}\SenIci"; Filename: "{app}\{#AppExe}"
Name: "{group}\Désinstaller SenIci"; Filename: "{uninstallexe}"
Name: "{autodesktop}\SenIci"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Autorise le serveur sur le réseau local : évite la fenêtre du pare-feu au premier lancement.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""FTS Serveur"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""SenIci Serveur"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""SenIci Serveur"" dir=in action=allow program=""{app}\server\SenIciServer.exe"" enable=yes profile=private,domain"; Flags: runhidden
Filename: "{app}\{#AppExe}"; Description: "Lancer SenIci"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""SenIci Serveur"""; Flags: runhidden; RunOnceId: "DelFwRule"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\server\storage"
Type: filesandordirs; Name: "{app}\server\logs"
