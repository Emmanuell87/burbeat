; Copyright (C) 2025-2026 Emmanuell87
; SPDX-License-Identifier: GPL-3.0-only

; The Windows installer (Inno Setup 7). tool/build_shared.py runs it with
; the app's folder, its version and where to leave the result.
;
; For the current user only: no administrator. Updating never touches the
; library; uninstalling asks whether to keep it (the default) or delete it.
;
; Trying the uninstaller deletes for real: compile it with other folders
; (/DId, /DName, /DLibraryDir, /DCacheDir, /DLogFile).

; Never change it: it's how a new version finds the one installed.
#ifndef Id
  #define Id "{{7E0B9C54-3D1A-4C8E-9B57-6A2F4D81C3E9}"
#endif
#ifndef Name
  #define Name "Burbeat"
#endif
; Where the app keeps things (database_location, logging).
#ifndef LibraryDir
  #define LibraryDir "{userappdata}\Burbeat\Burbeat"
#endif
#ifndef CacheDir
  #define CacheDir "{localappdata}\Burbeat\Burbeat"
#endif
#ifndef LogFile
  #define LogFile "{userdocs}\burbeat.log"
#endif

[Setup]
AppId={#Id}
AppName={#Name}
AppVersion={#Version}
AppVerName={#Name}
AppPublisher=Burbeat
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#Name}
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
; Windows' own language; asked only when it's neither of these.
ShowLanguageDialog=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile={#Source}\..\source\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\burbeat.exe
UninstallDisplayName={#Name}
WizardStyle=modern
Compression=lzma2/ultra64
SolidCompression=yes
; Updating with the app open: it's closed (its server goes with it).
CloseApplications=force
RestartApplications=no
OutputDir={#Output}
OutputBaseFilename=Burbeat-{#Version}-setup

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Messages]
es.ConfirmUninstall=Se va a desinstalar %1 con la opción que elegiste. ¿Continuar?
en.ConfirmUninstall=%1 will be uninstalled with the option you chose. Continue?

[CustomMessages]
es.UninstTitle=Desinstalar %1
en.UninstTitle=Uninstall %1
es.UninstAsk=¿Qué hacemos con tu música?
en.UninstAsk=What about your music?
es.UninstKeep=Conservarla
en.UninstKeep=Keep it
es.UninstKeepNote=Si vuelves a instalar %1, encontrarás tus canciones, playlists y ajustes como los dejaste.
en.UninstKeepNote=If you install %1 again, your songs, playlists and settings will be as you left them.
es.UninstAll=Borrar todo
en.UninstAll=Delete everything
es.UninstAllNote=Canciones descargadas (%1, %2 MB), playlists, letras, historial, ajustes y sesión. No se puede deshacer.
en.UninstAllNote=Downloaded songs (%1, %2 MB), playlists, lyrics, history, settings and session. This can't be undone.
es.UninstFolder=Incluye todo lo que haya en esta carpeta:
en.UninstFolder=Including anything inside this folder:
es.UninstGo=Desinstalar
en.UninstGo=Uninstall
es.UninstOpen=%1 está abierta. Ciérrala y pulsa Reintentar.
en.UninstOpen=%1 is open. Close it and press Retry.
es.UninstLeft=No se pudo borrar esto. Puedes borrarlo a mano:%n%n%1
en.UninstLeft=This couldn't be deleted. You can delete it yourself:%n%n%1

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"

[InstallDelete]
; What a version before had and this one doesn't.
Type: filesandordirs; Name: "{app}\server"
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\burbeat.exe"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\burbeat.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\burbeat.exe"; Description: "{cm:LaunchProgram,Burbeat}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\server"

[Code]
var
  DeleteAll: Boolean;
  Songs: String;

{ The folder the app says it keeps the songs in (SongsFolder writes it), or
  '' if it never got to. Only one the app made: it's deleted whole. }
function SongsDir: String;
var
  Raw: AnsiString;
  Name: String;
begin
  Result := '';
  if not LoadStringFromFile(ExpandConstant('{#LibraryDir}\songs_folder.txt'), Raw) then
    Exit;
  Result := RemoveBackslashUnlessRoot(Trim(UTF8Decode(Raw)));
  Name := Lowercase(ExtractFileName(Result));
  if (ExtractFileDrive(Result) = '') or ((Name <> 'burbeat') and (Name <> 'emusic')) then
    Result := '';
end;

{ Adds up the songs of a folder and the size of everything in it. }
procedure Measure(const Dir: String; var Songs: Integer; var Bytes: Int64);
var
  Rec: TFindRec;
  Ext: String;
begin
  if not FindFirst(AddBackslash(Dir) + '*', Rec) then
    Exit;
  try
    repeat
      if (Rec.Name = '.') or (Rec.Name = '..') then
        Continue;
      if Rec.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
        Measure(AddBackslash(Dir) + Rec.Name, Songs, Bytes)
      else begin
        Bytes := Bytes + Int64(Rec.SizeHigh) * 4294967296 + Rec.SizeLow;
        Ext := Lowercase(ExtractFileExt(Rec.Name));
        if Pos(Ext + '.', '.m4a.opus.mp3.webm.ogg.flac.wav.aac.') > 0 then
          Songs := Songs + 1;
      end;
    until not FindNext(Rec);
  finally
    FindClose(Rec);
  end;
end;

{ Windows doesn't let a program that's running be opened for writing. }
function InUse(const Path: String): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  if not FileExists(Path) then
    Exit;
  try
    F := TFileStream.Create(Path, fmOpenReadWrite or fmShareDenyNone);
    F.Free;
  except
    Result := True;
  end;
end;

function Closed: Boolean;
var
  I: Integer;
begin
  { Its server takes a moment to go after the window does. }
  for I := 1 to 15 do begin
    Result := not InUse(ExpandConstant('{app}\burbeat.exe')) and
      not InUse(ExpandConstant('{app}\server\python\python.exe'));
    if Result then
      Exit;
    Sleep(200);
  end;
end;

function AddNote(Form: TSetupForm; const Text: String; Top: Integer): Integer;
var
  Note: TNewStaticText;
begin
  Note := TNewStaticText.Create(Form);
  Note.Parent := Form;
  Note.Left := ScaleX(38);
  Note.Top := Top;
  Note.Width := Form.ClientWidth - ScaleX(38 + 20);
  Note.AutoSize := False;
  Note.WordWrap := True;
  Note.Caption := Text;
  Note.AdjustHeight;
  Result := Top + Note.Height;
end;

function AddChoice(Form: TSetupForm; const Text: String; Top: Integer): TNewRadioButton;
begin
  Result := TNewRadioButton.Create(Form);
  Result.Parent := Form;
  Result.Left := ScaleX(20);
  Result.Top := Top;
  Result.Width := Form.ClientWidth - ScaleX(40);
  Result.Height := ScaleY(20);
  Result.Font.Style := [fsBold];
  Result.Caption := Text;
end;

{ False if they cancelled. }
function AskWhatToDelete: Boolean;
var
  Form: TSetupForm;
  Title: TNewStaticText;
  Keep, All: TNewRadioButton;
  Go, Cancel: TNewButton;
  Count, Y: Integer;
  Bytes: Int64;
begin
  if Songs <> '' then
    Measure(Songs, Count, Bytes);
  Form := CreateCustomForm(ScaleX(440), ScaleY(300), False, True);
  try
    Form.Caption := FmtMessage(CustomMessage('UninstTitle'), ['{#Name}']);

    Title := TNewStaticText.Create(Form);
    Title.Parent := Form;
    Title.Left := ScaleX(20);
    Title.Top := ScaleY(18);
    Title.Font.Size := 12;
    Title.Caption := CustomMessage('UninstAsk');

    Y := Title.Top + Title.Height + ScaleY(14);
    Keep := AddChoice(Form, CustomMessage('UninstKeep'), Y);
    Y := AddNote(Form, FmtMessage(CustomMessage('UninstKeepNote'), ['{#Name}']),
      Y + ScaleY(22));

    Y := Y + ScaleY(14);
    All := AddChoice(Form, CustomMessage('UninstAll'), Y);
    { A line can't start with a bracket: it'd be read as a section. }
    Y := AddNote(Form, FmtMessage(CustomMessage('UninstAllNote'), [IntToStr(Count),
      IntToStr((Bytes + 1048575) div 1048576)]), Y + ScaleY(22));
    if DirExists(Songs) then
      Y := AddNote(Form, CustomMessage('UninstFolder') + #13#10 +
        MinimizePathName(Songs, Form.Font, Form.ClientWidth - ScaleX(60)), Y + ScaleY(6));

    Cancel := TNewButton.Create(Form);
    Cancel.Parent := Form;
    Cancel.Width := ScaleX(96);
    Cancel.Height := ScaleY(26);
    Cancel.Left := Form.ClientWidth - ScaleX(20) - Cancel.Width;
    Cancel.Top := Y + ScaleY(20);
    Cancel.Caption := SetupMessage(msgButtonCancel);
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;

    Go := TNewButton.Create(Form);
    Go.Parent := Form;
    Go.Width := Cancel.Width;
    Go.Height := Cancel.Height;
    Go.Left := Cancel.Left - ScaleX(8) - Go.Width;
    Go.Top := Cancel.Top;
    Go.Caption := CustomMessage('UninstGo');
    Go.ModalResult := mrOk;
    Go.Default := True;

    Form.ClientHeight := Go.Top + Go.Height + ScaleY(18);
    Keep.Checked := True;
    Form.ActiveControl := Keep;
    Result := Form.ShowModal = mrOk;
    DeleteAll := Result and All.Checked;
  finally
    Form.Free;
  end;
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  Songs := SongsDir; { before the library, which says it, goes }
  while not Closed do
    if SuppressibleMsgBox(FmtMessage(CustomMessage('UninstOpen'), ['{#Name}']),
      mbError, MB_RETRYCANCEL, IDCANCEL) = IDCANCEL then begin
      Result := False;
      Exit;
    end;
  { Without questions the library stays, unless it's asked for by name. }
  if UninstallSilent then
    DeleteAll := ExpandConstant('{param:deletemusic|no}') = 'yes'
  else
    Result := AskWhatToDelete;
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
var
  Dirs: array of String;
  I: Integer;
  Left, Log: String;
begin
  if (Step <> usPostUninstall) or not DeleteAll then
    Exit;
  Dirs := [ExpandConstant('{#LibraryDir}'), ExpandConstant('{#CacheDir}'), Songs];
  for I := 0 to GetArrayLength(Dirs) - 1 do begin
    if (Dirs[I] <> '') and DirExists(Dirs[I]) and not DelTree(Dirs[I], True, True, True) then
      Left := Left + Dirs[I] + #13#10;
    { The folder around it, only if there's nothing else in it. }
    if I < 2 then
      RemoveDir(ExtractFileDir(Dirs[I]));
  end;
  Log := ExpandConstant('{#LogFile}');
  if FileExists(Log) and not DeleteFile(Log) then
    Left := Left + Log + #13#10;
  if Left <> '' then
    SuppressibleMsgBox(FmtMessage(CustomMessage('UninstLeft'), [Left]), mbError, MB_OK, IDOK);
end;
