[Setup]
AppId=ChatGPTUsageMonitor
AppName=ChatGPT Monitor
AppVersion=0.8.0
AppPublisher=Rafał Kotyła
DefaultDirName={localappdata}\Programs\ChatGPTMonitor
DefaultGroupName=ChatGPT Monitor
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=installer-output
OutputBaseFilename=ChatGPT_Monitor_v08_Setup
Compression=lzma2
SolidCompression=yes
UninstallDisplayIcon={app}\Monitor.exe
[Languages]
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"
[Tasks]
Name: "startmenu"; Description: "Utwórz skrót w menu Start – ChatGPT Monitor"
Name: "desktopicon"; Description: "Utwórz skrót na pulpicie"; Flags: unchecked
Name: "startup"; Description: "Uruchamiaj monitor automatycznie po zalogowaniu do Windows"; Flags: unchecked
[Files]
Source: "publish\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[Icons]
Name: "{group}\ChatGPT Monitor"; Filename: "{app}\Monitor.exe"; Tasks: startmenu
Name: "{userdesktop}\ChatGPT Monitor"; Filename: "{app}\Monitor.exe"; Tasks: desktopicon
Name: "{userstartup}\ChatGPT Monitor"; Filename: "{app}\Monitor.exe"; Tasks: startup
[Run]
Filename: "{app}\Monitor.exe"; Description: "Uruchom ChatGPT Monitor"; Flags: postinstall nowait skipifsilent
[Messages]
polish.WelcomeLabel2=Instalator zainstaluje ChatGPT Monitor na tym komputerze; w kolejnym kroku wybierzesz miejsca utworzenia skrótów.%n%nDo odczytu limitów wymagane są Node.js oraz Codex CLI z zalogowanym kontem ChatGPT.
polish.SelectDirDesc=Wybierz folder, w którym zostaną zapisane pliki programu.
