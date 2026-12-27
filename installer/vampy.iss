; Inno Setup 6 script for Vampy (https://github.com/gcole14/Vampy)
; Build via `.\build installer` or:
;   ISCC.exe /DAppVersion=0.0.1 installer\vampy.iss

#ifndef AppVersion
  #define AppVersion "0.0.1"
#endif

#define AppName "Vampy"
#define AppExeName "vampy.exe"
#define AppPublisher "Vampy"
#define AppURL "https://github.com/gcole14/Vampy"
#define DistDir "..\dist"

[Setup]
AppId={{7A9B4C2E-6F31-4D8A-B5E2-9C1F0A8D3E4B}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes
DisableWelcomePage=no
LicenseFile=..\LICENSE
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
OutputDir={#DistDir}
OutputBaseFilename=Vampy-Setup-{#AppVersion}
SetupIconFile=..\vampy\assets\vampy.ico
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
WizardStyle=modern dynamic
WizardImageFile=wizard-side.png
WizardImageFileDynamicDark=wizard-side.png
WizardSmallImageFile=wizard-small.png
WizardSmallImageFileDynamicDark=wizard-small.png
Compression=lzma2/max
SolidCompression=yes
ChangesEnvironment=yes
CloseApplications=yes
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} Setup

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addtopath"; Description: "Add Vampy to PATH (run 'vampy' from any terminal)"; GroupDescription: "System integration:"
Name: "contextmenu"; Description: "Add ""Open in Vampy"" to the File Explorer folder menu"; GroupDescription: "System integration:"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#DistDir}\{#AppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#DistDir}\ghostty-vt.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#DistDir}\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#DistDir}\fonts\*"; DestDir: "{app}\fonts"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#DistDir}\licenses\*"; DestDir: "{app}\licenses"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; Start Menu entry (makes Vampy appear in Windows Search and Start -> All Apps)
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{%USERPROFILE}"; Comment: "Vampy terminal"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{%USERPROFILE}"; Comment: "Vampy terminal"; Tasks: desktopicon

[Registry]
; App Paths lets Windows Search and Win+R launch `vampy` directly
Root: HKA; Subkey: "Software\Microsoft\Windows\CurrentVersion\App Paths\{#AppExeName}"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExeName}"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Microsoft\Windows\CurrentVersion\App Paths\{#AppExeName}"; ValueType: string; ValueName: "Path"; ValueData: "{app}"

; File Explorer folder context menu ("Open in Vampy")
; Uses "%V\." so drive roots like C:\ do not end with an escaped trailing quote.
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\Vampy"; ValueType: string; ValueName: ""; ValueData: "Open in Vampy"; Tasks: contextmenu; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\Vampy"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#AppExeName},0"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\Vampy\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExeName}"" --dir ""%V\."""; Tasks: contextmenu

Root: HKA; Subkey: "Software\Classes\Directory\shell\Vampy"; ValueType: string; ValueName: ""; ValueData: "Open in Vampy"; Tasks: contextmenu; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\Directory\shell\Vampy"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#AppExeName},0"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\shell\Vampy\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExeName}"" --dir ""%V\."""; Tasks: contextmenu

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  PF_AVX2_INSTRUCTIONS_AVAILABLE = 40;

function IsProcessorFeaturePresent(ProcessorFeature: DWORD): BOOL;
  external 'IsProcessorFeaturePresent@kernel32.dll stdcall';

function InitializeSetup(): Boolean;
begin
  if not IsProcessorFeaturePresent(PF_AVX2_INSTRUCTIONS_AVAILABLE) then
  begin
    SuppressibleMsgBox(
      'Vampy requires a processor with AVX2 support, which this computer does not report.',
      mbCriticalError, MB_OK, IDOK);
    Result := False;
    Exit;
  end;
  Result := True;
end;

procedure EnvKey(var RootKey: Integer; var SubKeyName: string);
begin
  if IsAdminInstallMode then
  begin
    RootKey := HKEY_LOCAL_MACHINE;
    SubKeyName := 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment';
  end
  else
  begin
    RootKey := HKEY_CURRENT_USER;
    SubKeyName := 'Environment';
  end;
end;

function NormalizeDir(const Dir: string): string;
begin
  Result := Lowercase(RemoveBackslashUnlessRoot(Trim(Dir)));
end;

function PathContains(const Paths, Target: string): Boolean;
var
  Remaining, Entry, NormTarget: string;
  Sep: Integer;
begin
  Result := False;
  NormTarget := NormalizeDir(Target);
  Remaining := Paths;
  while Remaining <> '' do
  begin
    Sep := Pos(';', Remaining);
    if Sep > 0 then
    begin
      Entry := Copy(Remaining, 1, Sep - 1);
      Delete(Remaining, 1, Sep);
    end
    else
    begin
      Entry := Remaining;
      Remaining := '';
    end;
    if (Trim(Entry) <> '') and (NormalizeDir(Entry) = NormTarget) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure EnvAddPath(const Dir: string);
var
  RootKey: Integer;
  SubKeyName, Paths: string;
begin
  EnvKey(RootKey, SubKeyName);
  if not RegQueryStringValue(RootKey, SubKeyName, 'Path', Paths) then
    Paths := '';
  if PathContains(Paths, Dir) then
    Exit;
  if (Paths <> '') and (Paths[Length(Paths)] <> ';') then
    Paths := Paths + ';';
  Paths := Paths + Dir;
  RegWriteExpandStringValue(RootKey, SubKeyName, 'Path', Paths);
end;

procedure EnvRemovePath(const Dir: string);
var
  RootKey: Integer;
  SubKeyName, Paths, Remaining, Entry, Updated, NormTarget: string;
  Sep: Integer;
  Changed: Boolean;
begin
  EnvKey(RootKey, SubKeyName);
  if not RegQueryStringValue(RootKey, SubKeyName, 'Path', Paths) then
    Exit;
  NormTarget := NormalizeDir(Dir);
  Remaining := Paths;
  Updated := '';
  Changed := False;
  while Remaining <> '' do
  begin
    Sep := Pos(';', Remaining);
    if Sep > 0 then
    begin
      Entry := Copy(Remaining, 1, Sep - 1);
      Delete(Remaining, 1, Sep);
    end
    else
    begin
      Entry := Remaining;
      Remaining := '';
    end;
    if (Trim(Entry) <> '') and (NormalizeDir(Entry) = NormTarget) then
    begin
      Changed := True;
      Continue;
    end;
    if Trim(Entry) <> '' then
    begin
      if Updated <> '' then
        Updated := Updated + ';';
      Updated := Updated + Entry;
    end;
  end;
  if Changed then
    RegWriteExpandStringValue(RootKey, SubKeyName, 'Path', Updated);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('addtopath') then
    EnvAddPath(ExpandConstant('{app}'));
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ConfDir: string;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    EnvRemovePath(ExpandConstant('{app}'));
    ConfDir := ExpandConstant('{userappdata}\vampy');
    if (not UninstallSilent) and DirExists(ConfDir) then
    begin
      if MsgBox(
        'Do you also want to remove your Vampy configuration in:' + #13#10 + ConfDir,
        mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(ConfDir, True, True, True);
    end;
  end;
end;
