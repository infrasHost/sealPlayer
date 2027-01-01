; Seal Player installer. tool\package.ps1 stages the release payload and calls:
;   ISCC /DSourceDir=<Release payload> /DOutputDir=<output folder> installer.iss
; The payload holds SealPlayer.exe, the VC++ runtimes, the Vulkan loader, libmpv-2.dll,
; LICENSE and the licenses folder.

#ifndef SourceDir
  #error Pass /DSourceDir pointing at the release payload.
#endif
#ifndef OutputDir
  #error Pass /DOutputDir pointing at the output folder.
#endif

#define AppName "Seal Player"
#define AppExe "SealPlayer.exe"
#define Publisher "infrasHost"
#define ProjectUrl "https://github.com/infrasHost/sealPlayer"

#if !FileExists(AddBackslash(SourceDir) + AppExe)
  #error SourceDir has no SealPlayer.exe. Build the release payload first.
#endif

#if !FileExists(AddBackslash(SourceDir) + "SealPlayerUpdater.exe") || !FileExists(AddBackslash(SourceDir) + "release-files.txt")
  #error Missing Windows update components.
#endif

#if !FileExists(AddBackslash(SourceDir) + "mihomo\GeoIP.dat") || !FileExists(AddBackslash(SourceDir) + "mihomo\GeoSite.dat")
  #error Missing built-in rule data. Run tool/fetch_deps.ps1 and rebuild.
#endif

#define AppVersion RemoveFileExt(GetVersionNumbersString(AddBackslash(SourceDir) + AppExe))

[Setup]
; Keep the AppId: it is what makes an upgrade replace the old install instead of adding one.
AppId={{8D3B2E5A-7C41-4F0B-9A6E-3C1D5B7E2F90}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#Publisher}
AppPublisherURL={#ProjectUrl}
AppSupportURL={#ProjectUrl}
AppUpdatesURL={#ProjectUrl}
VersionInfoCompany={#Publisher}
VersionInfoDescription={#AppName} Setup
VersionInfoProductName={#AppName}
VersionInfoVersion={#AppVersion}.0
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
AllowNoIcons=yes
; The user picks "just me" or "all users" in the wizard. "just me" needs no admin rights.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
WizardStyle=modern dynamic
ShowLanguageDialog=auto
LicenseFile={#SourceDir}\LICENSE
OutputDir={#OutputDir}
OutputBaseFilename=SealPlayer-{#AppVersion}-windows-x64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
; main.cpp holds one named mutex, so setup can ask the running app to close.
AppMutex=SealPlayer.SingleInstance
CloseApplications=yes
; No autostart entry: the app is started by the user.

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "zh"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
Type: files; Name: "{app}\metacubexd\ui.tgz"
Type: files; Name: "{app}\licenses\metacubexd-MIT.txt"
Type: files; Name: "{app}\licenses\metacubexd-notices.txt"
Type: files; Name: "{app}\licenses\Ubuntu-UFL.txt"
Type: files; Name: "{app}\data\flutter_assets\licenses\metacubexd-MIT.txt"
Type: files; Name: "{app}\data\flutter_assets\licenses\metacubexd-notices.txt"
Type: files; Name: "{app}\data\flutter_assets\licenses\Ubuntu-UFL.txt"

[Files]
; The whole release payload, minus symbols. The licenses folder travels with it.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "*.pdb,install-mode.txt"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "install-mode.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[CustomMessages]
en.AskDeleteData=Also delete this data?%n%n%1%n%nThat removes this Windows user's saved servers and settings. Answer No to keep them for a later reinstall.
zh.AskDeleteData=同时删除这些数据吗？%n%n%1%n%n这会删除当前 Windows 用户保存的服务器和设置。选择“否”则保留，日后再安装时还能用。
en.DeleteFailed=Some of the data could not be deleted:%n%n%1
zh.DeleteFailed=部分数据无法删除：%n%n%1
en.UpgradeBackupFailed=Setup could not back up the previous version. Check free space and folder permissions, close the player and try again.
zh.UpgradeBackupFailed=无法备份旧版本。请检查磁盘空间和目录权限，关闭播放器后重试。
en.UpgradeRestoreFailed=Some files could not be restored. Close the player and run Setup again. The previous files are in %1.
zh.UpgradeRestoreFailed=部分文件未能恢复。请关闭播放器后重新运行安装程序。旧文件保留在 %1。

[Code]
var
  DeleteData: Boolean;
  ShownPaths: TStringList;
  Originals: TStringList;
  BackupDir: String;
  RestoreOnExit: Boolean;

function DataDir: String;
begin
  // path_provider's application support directory: %APPDATA%\infrasHost\Seal Player.
  Result := ExpandConstant('{userappdata}\infrasHost\Seal Player');
end;

function CacheDir: String;
begin
  Result := ExpandConstant('{%TEMP}\SealPlayerImages');
end;

// True when Path itself is a junction or symlink. Its children then belong elsewhere.
function IsReparse(Path: String): Boolean;
var
  FindRec: TFindRec;
  Parent, Leaf: String;
  Done: Boolean;
begin
  Result := False;
  Parent := ExtractFileDir(Path);
  Leaf := ExtractFileName(Path);
  if (Leaf = '') or (Parent = Path) then
    Exit;
  if not FindFirst(Parent + '\*', FindRec) then
    Exit;
  try
    Done := False;
    repeat
      if CompareText(FindRec.Name, Leaf) = 0 then
      begin
        Result := (FindRec.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0;
        Done := True;
      end;
    until Done or not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
end;

// Inno rolls back new files but does not restore files overwritten during an
// upgrade. Take a snapshot of the paths compiled from the reviewed payload.
function MoveOriginal(Source, Dest: String; Flags: Cardinal): Boolean;
  external 'MoveFileExW@kernel32.dll stdcall setuponly';

function SavedFile(Index: Integer): String;
begin
  Result := AddBackslash(BackupDir) + IntToStr(Index) + '-' + ExtractFileName(Originals[Index]);
end;

procedure SaveOriginal(Relative: String);
var
  Target, Folder, Root: String;
  Index: Integer;
begin
  StringChangeEx(Relative, '/', '\', True);
  Root := ExpandConstant('{app}');
  Target := AddBackslash(Root) + Relative;
  Folder := Target;
  while Length(Folder) > Length(Root) do
  begin
    if IsReparse(Folder) then RaiseException('Reparse point in upgrade path');
    Folder := ExtractFileDir(Folder);
  end;
  if not FileExists(Target) then Exit;
  Index := Originals.Add(Target);
  if not CopyFile(Target, SavedFile(Index), True) then RaiseException('Backup failed');
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then RestoreOnExit := False;
  if (CurStep <> ssInstall) or not FileExists(ExpandConstant('{app}\{#AppExe}')) then Exit;
  try
    if IsReparse(ExpandConstant('{app}')) then RaiseException('Invalid upgrade directory');
    BackupDir := GenerateUniqueName(ExpandConstant('{app}'), '.rollback');
    if not CreateDir(BackupDir) then RaiseException('Backup directory unavailable');
    Originals := TStringList.Create;
#define Manifest FileOpen(AddBackslash(SourceDir) + "release-files.txt")
#if !Manifest
  #error Cannot read the release manifest.
#endif
#sub BackupEntry
  #define Entry FileRead(Manifest)
  #if Entry != ""
    SaveOriginal('{#Entry}');
  #endif
#endsub
#for {""; !FileEof(Manifest); ""} BackupEntry
#call FileClose(Manifest)
    RestoreOnExit := True;
    Log('Previous Seal Player files saved: ' + IntToStr(Originals.Count));
  except
    Log(GetExceptionMessage);
    SuppressibleMsgBox(CustomMessage('UpgradeBackupFailed'), mbError, MB_OK, IDOK);
    Abort;
  end;
end;

procedure DeinitializeSetup;
var
  I: Integer;
  Saved, Target: String;
  Failed: Boolean;
begin
  if Originals = nil then Exit;
  Failed := False;
  for I := Originals.Count - 1 downto 0 do
  begin
    Saved := SavedFile(I);
    Target := Originals[I];
    if not RestoreOnExit then DeleteFile(Saved)
    else try
      // Restore the executable last. Keep locked originals already in place.
      if FileExists(Target) and (GetSHA256OfFile(Saved) = GetSHA256OfFile(Target)) then
        DeleteFile(Saved)
      // MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH on the same volume.
      else if not MoveOriginal(Saved, Target, 9) then Failed := True;
    except
      Failed := True;
    end;
  end;
  Originals.Free;
  if Failed then
    SuppressibleMsgBox(FmtMessage(CustomMessage('UpgradeRestoreFailed'), [BackupDir]), mbError, MB_OK, IDOK)
  else begin
    RemoveDir(BackupDir);
    if RestoreOnExit then Log('Restored previous Seal Player files');
  end;
end;

// Deletes Path's contents without following links: a junction or symlink child is removed
// as the link itself, its target keeps its files. Failing paths are added to Failed.
procedure DeleteTree(Path: String; Failed: TStringList);
var
  FindRec: TFindRec;
  Child: String;
begin
  if FindFirst(Path + '\*', FindRec) then
  try
    repeat
      if (FindRec.Name <> '.') and (FindRec.Name <> '..') then
      begin
        Child := Path + '\' + FindRec.Name;
        if (FindRec.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0 then
        begin
          if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
          begin
            if not RemoveDir(Child) then
              Failed.Add(Child);
          end
          else if not DeleteFile(Child) then
            Failed.Add(Child);
        end
        else if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
          DeleteTree(Child, Failed)
        else if not DeleteFile(Child) then
          Failed.Add(Child);
      end;
    until not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
  if not RemoveDir(Path) then
    Failed.Add(Path);
end;

// A link root is removed as a link only, its target is not walked.
procedure RemoveConfirmed(Path: String; Failed: TStringList);
begin
  if not DirExists(Path) then
    Exit;
  if IsReparse(Path) then
  begin
    if not RemoveDir(Path) then
      Failed.Add(Path);
  end
  else
    DeleteTree(Path, Failed);
end;

function InitializeUninstall(): Boolean;
var
  Data, Cache: String;
begin
  DeleteData := False;
  Result := True;
  // Neither a dialog nor a deletion: the user asked for no interaction.
  if UninstallSilent then
    Exit;
  // Elevated (all users) uninstall: {userappdata} and {%TEMP} are the administrator's,
  // not the profile that actually used the app, so leave them alone.
  if IsAdminInstallMode then
    Exit;

  ShownPaths := TStringList.Create;
  Data := DataDir;
  Cache := CacheDir;
  // Do not offer a folder whose parent is a link: its location is decided elsewhere.
  if DirExists(Data) and (CompareText(Data, ExpandConstant('{app}')) <> 0)
      and not IsReparse(ExtractFileDir(Data)) then
    ShownPaths.Add(Data);
  // The cache can be left behind by an earlier uninstall that kept the data: offer it too.
  if DirExists(Cache) and not IsReparse(ExtractFileDir(Cache)) then
    ShownPaths.Add(Cache);
  if ShownPaths.Count = 0 then
    Exit;

  // "No" stays the default button so an Enter at the dialog keeps the data.
  DeleteData := MsgBox(ExpandConstant('{cm:AskDeleteData,' + ShownPaths.Text + '}'),
    mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = idYes;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Failed: TStringList;
  I: Integer;
begin
  if (CurUninstallStep <> usPostUninstall) or not DeleteData or (ShownPaths = nil) then
    Exit;
  Failed := TStringList.Create;
  try
    // Only the folders the question actually listed.
    for I := 0 to ShownPaths.Count - 1 do
      RemoveConfirmed(ShownPaths[I], Failed);
    if Failed.Count > 0 then
      MsgBox(ExpandConstant('{cm:DeleteFailed,' + Failed.Text + '}'),
        mbError, MB_OK);
  finally
    Failed.Free;
  end;
end;
