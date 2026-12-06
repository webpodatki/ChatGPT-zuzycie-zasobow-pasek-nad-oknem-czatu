[Setup]
AppId=ChatGPTUsageMonitor
AppName=ChatGPT Monitor
AppVersion=0.8.0
DefaultDirName={localappdata}\Programs\ChatGPTMonitor
PrivilegesRequired=lowest
OutputDir=installer-output
OutputBaseFilename=ChatGPT_Monitor_v08_Setup
Compression=lzma2
SolidCompression=yes
UninstallDisplayIcon={app}\Monitor.exe
[Files]
Source: "publish\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[Icons]
Name: "{userprograms}\ChatGPT Monitor"; Filename: "{app}\Monitor.exe"
[Run]
Filename: "{app}\Monitor.exe"; Description: "Uruchom monitor"; Flags: postinstall nowait skipifsilent
