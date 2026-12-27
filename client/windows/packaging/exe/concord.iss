[Setup]
AppId={{APP_ID}}
AppVersion={{APP_VERSION}}
AppName={{DISPLAY_NAME}}
AppPublisher={{PUBLISHER_NAME}}
AppPublisherURL={{PUBLISHER_URL}}
DefaultDirName={{INSTALL_DIR_NAME}}
DisableProgramGroupPage=yes
OutputDir=.
OutputBaseFilename={{OUTPUT_BASE_FILENAME}}
Compression=lzma
SolidCompression=yes
SetupIconFile={{SETUP_ICON_FILE}}
WizardStyle=modern
WizardImageFile={{WIZARD_IMAGE_FILES}}
WizardSmallImageFile={{WIZARD_SMALL_IMAGE_FILES}}
PrivilegesRequired=admin
ArchitecturesAllowed={{ARCH}}
ArchitecturesInstallIn64BitMode={{ARCH}}
CloseApplications=yes
CloseApplicationsFilter={{EXECUTABLE_NAME}},concord.exe
RestartApplications=no

[Languages]
Name: "chineseSimplified"; MessagesFile: "{{CHINESE_SIMPLIFIED_MESSAGES}}"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Code]
const
  FileAttributeReparsePoint = $400;
  HelperServiceKey = 'SYSTEM\CurrentControlSet\Services\MyntraConcordHelper';
  StandardServiceKey = 'SYSTEM\CurrentControlSet\Services\MyntraHelperService';
  HelperOwnerFlag = ' --owner-sid ';

var
  HelperOwnerSid: String;
  HelperUnregistered: Boolean;
  HelperRestored: Boolean;

function SetEnvironmentVariable(Name, Value: String): BOOL;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';

function OpenProcess(dwDesiredAccess: DWORD; bInheritHandle: BOOL; dwProcessId: DWORD): THandle;
  external 'OpenProcess@kernel32.dll stdcall';
function WaitForSingleObject(hHandle: THandle; dwMilliseconds: DWORD): DWORD;
  external 'WaitForSingleObject@kernel32.dll stdcall';
function CloseHandle(hObject: THandle): BOOL;
  external 'CloseHandle@kernel32.dll stdcall';

function UpdatingAppPid: Integer;
begin
  Result := StrToIntDef(ExpandConstant('{param:updatefrom|0}'), 0);
end;

function RelaunchAfterUpdate: Boolean;
var
  User: String;
begin
  User := ExpandConstant('{param:updatefor|}');
  Result := (UpdatingAppPid > 0) and (User <> '') and
    (CompareText(User, GetUserNameString) = 0) and
    (ExpandConstant('{param:relaunch|}') = '');
end;

function IsReparsePoint(Path: String): Boolean;
var
  Found: TFindRec;
begin
  Result := False;
  if FindFirst(RemoveBackslashUnlessRoot(Path), Found) then
  begin
    Result := (Found.Attributes and FileAttributeReparsePoint) <> 0;
    FindClose(Found);
  end;
end;

function QuoteDirArg(Dir: String): String;
begin
  Dir := RemoveBackslashUnlessRoot(Dir);
  if (Length(Dir) > 0) and (Dir[Length(Dir)] = '\') then
    Dir := Dir + '\';
  Result := '"' + Dir + '"';
end;

function TempHelperPath: String;
begin
  Result := ExpandConstant('{tmp}\MyntraConcordHelper.exe');
  if not FileExists(Result) then
    ExtractTemporaryFile('MyntraConcordHelper.exe');
end;

function RunTempHelper(Arguments: String): Boolean;
var
  ResultCode: Integer;
begin
  Result := Exec(TempHelperPath, Arguments, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) and (ResultCode = 0);
end;

// Without a handler of ours, Inno Setup 6.7.1 shows the Helper's console.
procedure LogHelperOutput(const S: String; const Error, FirstLine: Boolean);
begin
  Log(S);
end;

function HelperTrustsDir(Dir: String): Boolean;
var
  ResultCode: Integer;
begin
  Result := False;
  try
    Result := ExecAndLogOutput(TempHelperPath, 'check-install-dir ' + QuoteDirArg(Dir), '',
      SW_HIDE, ewWaitUntilTerminated, ResultCode, @LogHelperOutput) and (ResultCode = 0);
    Log(Format('The Helper checked %s: %d', [Dir, ResultCode]));
  except
    Log('The Helper could not check ' + Dir + ': ' + GetExceptionMessage);
  end;
end;

// The Helper refuses to register from such a folder on its own, so this only
// says it in time. An update has to go where the app already is.
function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and not HelperTrustsDir(WizardDirValue) then
    Result := SuppressibleMsgBox(
      'Other accounts on this computer can change this folder, so TUN mode and the kill switch will not work from it.' + #13#10#13#10 +
      'To use them, choose Program Files or a folder only administrators can change. Install here anyway?',
      mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDYES) = IDYES;
end;

function RunHelper(Arguments: String): Boolean;
var
  AppDir, HelperPath: String;
  ResultCode: Integer;
begin
  AppDir := ExpandConstant('{app}');
  HelperPath := ExpandConstant('{app}\MyntraConcordHelper.exe');
  Result := False;
  if not IsReparsePoint(AppDir) and FileExists(HelperPath) and not IsReparsePoint(HelperPath) then
    Result := Exec(HelperPath, Arguments, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function IsSidString(Value: String): Boolean;
var
  i: Integer;
begin
  Result := (Pos('S-1-', Value) = 1) and (Length(Value) <= 184);
  for i := 2 to Length(Value) do
    if not (((Value[i] >= '0') and (Value[i] <= '9')) or (Value[i] = '-')) then
      Result := False;
end;

// As in inno_setup.iss: registering the new Helper for the account the old one
// served spares that user an elevation prompt after the update.
function ReadHelperOwnerSid: String;
var
  ImagePath, AppDir: String;
  Index: Integer;
begin
  Result := '';
  AppDir := Lowercase(AddBackslash(ExpandConstant('{app}')));
  if not RegQueryStringValue(HKLM, HelperServiceKey, 'ImagePath', ImagePath) then
    Exit;
  Index := Pos(HelperOwnerFlag, ImagePath);
  if (Pos(AppDir, Lowercase(ImagePath)) = 0) or (Index = 0) then
    Exit;
  Result := Trim(Copy(ImagePath, Index + Length(HelperOwnerFlag), MaxInt));
  if not IsSidString(Result) then
    Result := '';
end;

procedure RestoreHelperService;
begin
  if (HelperOwnerSid = '') or HelperRestored then
    Exit;
  HelperRestored := True;
  RunHelper('install --owner-sid ' + HelperOwnerSid);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Handle: THandle;
begin
  Result := '';
  if FileExists(ExpandConstant('{app}\Myntra.exe')) or
     FileExists(ExpandConstant('{app}\MyntraCore.exe')) or
     FileExists(ExpandConstant('{app}\MyntraHelperService.exe')) then
  begin
    Result := 'Install Myntra Concord into a different directory from Myntra.';
    Exit;
  end;
  Handle := 0;
  if UpdatingAppPid > 0 then
    Handle := OpenProcess($00100000, False, UpdatingAppPid);
  if Handle <> 0 then
  begin
    if WaitForSingleObject(Handle, 15000) <> 0 then
      Result := 'Close Myntra Concord before installing the update.';
    CloseHandle(Handle);
  end;
  if Result <> '' then
    Exit;
  HelperOwnerSid := ReadHelperOwnerSid;
  HelperUnregistered := RunTempHelper('uninstall');
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    RestoreHelperService;
end;

// A failed or cancelled install still leaves a Helper for the relaunched app.
procedure DeinitializeSetup;
begin
  if HelperUnregistered then
    RestoreHelperService;
end;

procedure RemoveUpdateStore;
var
  Dir: String;
begin
  Dir := ExpandConstant('{commonappdata}\Myntra Concord');
  if IsReparsePoint(Dir) or IsReparsePoint(Dir + '\Update') then
    Exit;
  DelTree(Dir + '\Update', True, True, True);
  RemoveDir(Dir);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    RemoveUpdateStore;
    Exit;
  end;
  if CurUninstallStep <> usUninstall then
    Exit;
  RunHelper('uninstall');
  if not SetEnvironmentVariable('MYNTRA_CONCORD_UNINSTALL_DIR', ExpandConstant('{app}')) then
    RaiseException('Could not locate this Myntra Concord installation.');
  if Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -Command "' +
    '$dir = $env:MYNTRA_CONCORD_UNINSTALL_DIR; ' +
    'foreach ($file in @(''{{EXECUTABLE_NAME}}'', ''concord.exe'')) { ' +
    '$path = [IO.Path]::Combine($dir, $file); ' +
    'Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($file)) -ErrorAction SilentlyContinue | ' +
    'Where-Object { [string]::Equals($_.Path, $path, [StringComparison]::OrdinalIgnoreCase) } | ' +
    'ForEach-Object { try { if (-not $_.HasExited) { $_.Kill() }; ' +
    'if (-not $_.WaitForExit(10000)) { exit 1 } } catch { if (-not $_.HasExited) { exit 1 } } } }; exit 0"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    if ResultCode <> 0 then
      RaiseException('Close Myntra Concord before uninstalling.');
  end;
  // Both editions keep one block and one strict mode, so they stay with the
  // standard one while its service is there.
  if not RegKeyExists(HKLM, StandardServiceKey) then
    RunHelper('--release-kill-switch');
end;

[Files]
Source: "{{SOURCE_DIR}}\MyntraConcordHelper.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{{SOURCE_DIR}}\*"; DestDir: "{app}"; Excludes: "MyntraConcordHelper.exe"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
Root: HKLM; Subkey: "SOFTWARE\Link2theWorld\Myntra Concord"; ValueType: string; ValueName: "ReleaseVersion"; ValueData: "{{RELEASE_VERSION}}"; Flags: uninsdeletevalue uninsdeletekeyifempty

[Icons]
Name: "{autoprograms}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"

[Run]
Filename: "{app}\{{EXECUTABLE_NAME}}"; Description: "{cm:LaunchProgram,{{DISPLAY_NAME}}}"; Flags: runasoriginaluser nowait postinstall skipifsilent
Filename: "{app}\{{EXECUTABLE_NAME}}"; Flags: runasoriginaluser nowait; Check: RelaunchAfterUpdate
