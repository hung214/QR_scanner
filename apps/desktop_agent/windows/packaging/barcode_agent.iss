; BarcodeAgent Windows 安裝器（Inno Setup 6）
; 版本號由 CI 以 /DAppVersion 注入（來源：tag desktop-vX.Y.Z）
; 產出檔名：BarcodeAgent-{AppVersion}-windows-setup.exe

#define AppName "BarcodeAgent"
#define AppVersion GetEnv("APP_VERSION")

[Setup]
AppId={{8F1E7C3A-52D4-4B6E-9A21-3C8D5E7F1A02}
AppName={#AppName} 條碼代理程式
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
DefaultDirName={autopf}\BarcodeAgent
DefaultGroupName=BarcodeAgent
OutputDir=.
OutputBaseFilename=BarcodeAgent-{#AppVersion}-windows-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\desktop_agent.exe
ChangesEnvironment=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "建立桌面捷徑"; GroupDescription: "附加："

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\BarcodeAgent 條碼代理程式"; Filename: "{app}\desktop_agent.exe"
Name: "{autodesktop}\BarcodeAgent 條碼代理程式"; Filename: "{app}\desktop_agent.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\desktop_agent.exe"; Description: "啟動 BarcodeAgent"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; 清除設定檔所屬的暫存（使用者資料保留）
Type: files; Name: "{app}\.last_build_id"
