#ifndef AppVersion
  #define AppVersion "0.8.1"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\windows-dist"
#endif
#ifndef OutputBaseFilename
  #define OutputBaseFilename "mining-assistant-" + AppVersion + "-windows-x64-setup"
#endif

[Setup]
AppId={{8F6C3D52-9C1E-4A7B-B4E2-71A5D30F28C1}
AppName=选矿计算助手
AppVersion={#AppVersion}
AppVerName=选矿计算助手 {#AppVersion}
AppPublisher=MineralTools
DefaultDirName={autopf}\MineralTools\MiningAssistant
DefaultGroupName=选矿计算助手
AllowNoIcons=yes
OutputDir={#OutputDir}
OutputBaseFilename={#OutputBaseFilename}
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\mining_assistant.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ChangesAssociations=yes
DisableProgramGroupPage=auto

[Languages]
#if FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务："; Flags: unchecked
Name: "assocformula"; Description: "关联 .miningformula 自定义公式文件（双击打开导入）"; GroupDescription: "文件关联："

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\选矿计算助手"; Filename: "{app}\mining_assistant.exe"
Name: "{group}\卸载选矿计算助手"; Filename: "{uninstallexe}"
Name: "{autodesktop}\选矿计算助手"; Filename: "{app}\mining_assistant.exe"; Tasks: desktopicon

[Registry]
; 用户级文件关联（无需管理员权限即可生效）
Root: HKA; Subkey: "Software\Classes\.miningformula"; ValueType: string; ValueName: ""; ValueData: "MiningAssistant.FormulaFile"; Flags: uninsdeletevalue; Tasks: assocformula
Root: HKA; Subkey: "Software\Classes\MiningAssistant.FormulaFile"; ValueType: string; ValueName: ""; ValueData: "选矿自定义公式文件"; Flags: uninsdeletekey; Tasks: assocformula
Root: HKA; Subkey: "Software\Classes\MiningAssistant.FormulaFile\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\mining_assistant.exe,0"; Tasks: assocformula
Root: HKA; Subkey: "Software\Classes\MiningAssistant.FormulaFile\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\mining_assistant.exe"" ""%1"""; Tasks: assocformula

[Run]
Filename: "{app}\mining_assistant.exe"; Description: "立即启动选矿计算助手"; Flags: nowait postinstall skipifsilent
