unit Lsp4Lazarus.Controller.Main;

{ Liga a IDE ao servidor: envia o texto quando a digitação para e desenha os erros
  que voltam. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, ExtCtrls, LazFileUtils,
  SynEdit, SynEditMarks,
  LazIDEIntf, SrcEditorIntf, MenuIntf, PackageIntf, IDEWindowIntf, IDEMsgIntf,
  IDEExternToolIntf, IDEOptionsIntf, IDEOptEditorIntf,
  Lsp4Lazarus.Model.Diagnostic, Lsp4Lazarus.Model.Document,
  Lsp4Lazarus.Model.Protocol, Lsp4Lazarus.Model.ServerProcess,
  Lsp4Lazarus.Model.Settings, Lsp4Lazarus.View.EditorPainter,
  Lsp4Lazarus.View.ErrorList, Lsp4Lazarus.View.Hint,
  Lsp4Lazarus.View.OptionsFrame, Lsp4Lazarus.Controller.Project;

type
  { TLspMainController }

  TLspMainController = class
  private
    FSettings: TLspSettings;
    FDocuments: TLspDocuments;
    FServer: TLspServerProcess;
    FReady: Boolean;          // o servidor respondeu ao "initialize"
    FFailed: Boolean;         // não tenta mais, até reiniciar ou mudar as opções
    FCrashes: Integer;
    FCompiler: string;        // opções que o servidor já tem
    FOptions: TStringList;
    FStatus: string;
    FPause: TTimer;
    FHint: TLspHint;
    procedure Start(Data: PtrInt);
    procedure IDEClosing(Sender: TObject);
    procedure ToolStatusChanged(Sender: TObject; OldStatus, NewStatus: TLazToolStatus);
    procedure EditorActivated(Sender: TObject);
    procedure EditorTextChanged(Sender: TObject);
    procedure WatchActiveEditor;
    procedure EditorDestroyed(Sender: TObject);
    procedure PauseEnded(Sender: TObject);
    procedure SettingsChanged(Sender: TObject);
    procedure ScheduleCheck(ADelay: Integer);
    procedure CheckActiveEditor;
    function StartServer(const ACompiler: string; AOptions: TStrings): Boolean;
    procedure StopServer;
    procedure ServerMessage(const AMessage: string);
    procedure ServerExited(Sender: TObject);
    procedure RestartAfterExit(Data: PtrInt);
    procedure SendDocument(ASource: TSourceEditorInterface);
    procedure SendModifiedDocuments(AExcept: TSourceEditorInterface);
    procedure ForgetClosedFiles;
    procedure ShowDiagnostics(const APublished: TLspPublishedDiagnostics);
    procedure ClearAll;
    procedure RemoveBuildMarks(AEditor: TCustomSynEdit);
    procedure SetStatus(const AStatus: string);
    procedure Warn(const AText: string);
    procedure RefreshList;
    procedure JumpTo(const AFileName: string; ALine, AColumn: Integer);
    procedure CreateListWindow(Sender: TObject; aFormName: string;
      var AForm: TCustomForm; DoDisableAutoSizing: Boolean);
    procedure ShowListClick(Sender: TObject);
    procedure RestartClick(Sender: TObject);
    function SettingsFileName: string;
    function ServerFileName: string;
  public
    constructor Create;
    destructor Destroy; override;
    { Chamado no Register do pacote }
    procedure RegisterInIDE;
    property Settings: TLspSettings read FSettings;
    property Documents: TLspDocuments read FDocuments;
    property Status: string read FStatus;
  end;

var
  LspMainController: TLspMainController = nil;

implementation

const
  MaxCrashes = 3;
  ActivateDelay = 100; // ms

var
  OptionsFrameIndex: Integer = 900;

resourcestring
  rsMenuList = 'Erros do código (Lsp4Lazarus)';
  rsMenuRestart = 'Lsp4Lazarus: reiniciar servidor';
  rsStarting = 'Iniciando o servidor...';
  rsReady = 'Servidor ativo';
  rsDisabled = 'Desligado nas opções';
  rsNotFound = 'Servidor pasls não encontrado: "%s". Compile o pasls ou informe o '
    + 'caminho em Ferramentas > Opções > Ambiente > Lsp4Lazarus.';
  rsCannotStart = 'Não foi possível iniciar o servidor: %s';
  rsCrashed = 'O servidor parou %d vezes seguidas e foi desligado. Use '
    + 'Ferramentas > Lsp4Lazarus: reiniciar servidor.';

function EditorOf(ASource: TSourceEditorInterface): TCustomSynEdit;
begin
  if (ASource <> nil) and (ASource.EditorControl is TCustomSynEdit) then
    Result := TCustomSynEdit(ASource.EditorControl)
  else
    Result := nil;
end;

function StampOf(ASource: TSourceEditorInterface): Int64;
begin
  Result := TSynEdit(EditorOf(ASource)).ChangeStamp;
end;

{ TLspMainController }

constructor TLspMainController.Create;
begin
  inherited Create;
  FSettings := TLspSettings.Create;
  FDocuments := TLspDocuments.Create;
  FOptions := TStringList.Create;
  FPause := TTimer.Create(nil);
  FPause.Enabled := False;
  FPause.OnTimer := @PauseEnded;
end;

destructor TLspMainController.Destroy;
begin
  if Application <> nil then
    Application.RemoveAsyncCalls(Self);
  LspOptionsSettings := nil;
  LspOptionsChanged := nil;
  FServer.Free;
  FHint.Free;
  FPause.Free;
  FOptions.Free;
  FDocuments.Free;
  FSettings.Free;
  inherited Destroy;
end;

procedure TLspMainController.RegisterInIDE;
begin
  FSettings.LoadFromFile(SettingsFileName);
  LspOptionsSettings := FSettings;
  LspOptionsChanged := @SettingsChanged;
  OptionsFrameIndex := RegisterIDEOptionsEditor(GroupEnvironment,
    TLspOptionsFrame, OptionsFrameIndex)^.Index;
  RegisterIDEMenuCommand(itmViewMainWindows, 'Lsp4LazarusList', rsMenuList,
    @ShowListClick);
  RegisterIDEMenuCommand(itmSecondaryTools, 'Lsp4LazarusRestart', rsMenuRestart,
    @RestartClick);
  IDEWindowCreators.Add(LspErrorListName, nil, @CreateListWindow,
    '300', '400', '+720', '+220');
  // o gerenciador de editores ainda não existe durante o Register
  Application.QueueAsyncCall(@Start, 0);
end;

procedure TLspMainController.Start(Data: PtrInt);
begin
  if (SourceEditorManagerIntf = nil) or (LazarusIDE = nil) then
    Exit;
  LazarusIDE.AddHandlerOnIDEClose(@IDEClosing);
  LazarusIDE.AddHandlerOnChangeToolStatus(@ToolStatusChanged);
  SourceEditorManagerIntf.RegisterChangeEvent(semEditorActivate, @EditorActivated);
  SourceEditorManagerIntf.RegisterChangeEvent(semEditorDestroy, @EditorDestroyed);
  FHint := TLspHint.Create;
  WatchActiveEditor;
  ScheduleCheck(ActivateDelay);
end;

procedure TLspMainController.IDEClosing(Sender: TObject);
begin
  FPause.Enabled := False;
  FFailed := True;
  StopServer;
end;

procedure TLspMainController.ToolStatusChanged(Sender: TObject;
  OldStatus, NewStatus: TLazToolStatus);
begin
  // a compilação pode ter mudado as units que o arquivo usa
  if (OldStatus = itBuilder) and (NewStatus <> itExiting) then
    ScheduleCheck(ActivateDelay);
end;

procedure TLspMainController.WatchActiveEditor;
var
  Editor: TCustomSynEdit;
begin
  Editor := EditorOf(SourceEditorManagerIntf.ActiveEditor);
  if Editor <> nil then
    TLspEditorPainter.ForEditor(Editor).OnTextChanged := @EditorTextChanged;
end;

procedure TLspMainController.EditorActivated(Sender: TObject);
begin
  WatchActiveEditor;
  ScheduleCheck(ActivateDelay);
end;

{ O cursor não serve de sinal: a tecla Delete, por exemplo, não o move }
procedure TLspMainController.EditorTextChanged(Sender: TObject);
begin
  ScheduleCheck(FSettings.Delay);
end;

procedure TLspMainController.EditorDestroyed(Sender: TObject);
begin
  // o editor pode ainda estar na lista; confere depois
  ScheduleCheck(ActivateDelay);
end;

procedure TLspMainController.ScheduleCheck(ADelay: Integer);
begin
  if FFailed or not FSettings.Enabled then
    Exit;
  FPause.Enabled := False;
  FPause.Interval := ADelay;
  FPause.Enabled := True;
end;

procedure TLspMainController.PauseEnded(Sender: TObject);
begin
  FPause.Enabled := False;
  if (LazarusIDE = nil) or LazarusIDE.IDEIsClosing then
    Exit;
  // durante a compilação as units estão sendo gravadas; volta quando ela acabar
  if LazarusIDE.ToolStatus = itBuilder then
    Exit;
  ForgetClosedFiles;
  CheckActiveEditor;
end;

procedure TLspMainController.CheckActiveEditor;
var
  Source: TSourceEditorInterface;
  Compiler: string;
  Options: TStringList;
begin
  Source := SourceEditorManagerIntf.ActiveEditor;
  if EditorOf(Source) = nil then
    Exit;
  Options := TStringList.Create;
  try
    if not GetCheckOptions(Source.FileName, Compiler, Options) then
      Exit;
    if FServer = nil then
    begin
      if StartServer(Compiler, Options) then
      begin
        FCompiler := Compiler;
        FOptions.Assign(Options);
      end;
      Exit; // continua quando o servidor responder
    end;
    if not FReady then
      Exit;
    if (Compiler <> FCompiler) or (Options.Text <> FOptions.Text) then
    begin
      FCompiler := Compiler;
      FOptions.Assign(Options);
      FServer.Send(BuildConfiguration(Compiler, Options));
    end;
    // o servidor só verifica o último que recebe
    SendModifiedDocuments(Source);
    SendDocument(Source);
  finally
    Options.Free;
  end;
end;

procedure TLspMainController.SendDocument(ASource: TSourceEditorInterface);
var
  Document: TLspDocument;
  Text: string;
begin
  Document := FDocuments.FindOrAdd(ASource.FileName);
  Inc(Document.Version);
  Document.Stamp := StampOf(ASource);
  Text := EditorOf(ASource).Lines.Text;
  if Document.Opened then
    FServer.Send(BuildDidChange(Document.Uri, Text, Document.Version))
  else
    FServer.Send(BuildDidOpen(Document.Uri, Text, Document.Version));
  Document.Opened := True;
end;

{ Os outros arquivos com alterações não salvas também valem para a verificação }
procedure TLspMainController.SendModifiedDocuments(AExcept: TSourceEditorInterface);
var
  i: Integer;
  Source: TSourceEditorInterface;
  Document: TLspDocument;
begin
  for i := 0 to SourceEditorManagerIntf.UniqueSourceEditorCount - 1 do
  begin
    Source := SourceEditorManagerIntf.UniqueSourceEditors[i];
    if (EditorOf(Source) = nil) or not FilenameIsAbsolute(Source.FileName)
      or (CompareFilenames(Source.FileName, AExcept.FileName) = 0) then
      Continue;
    Document := FDocuments.Find(Source.FileName);
    if (Document = nil) or not Document.Opened then
    begin
      if Source.Modified then
        SendDocument(Source);
    end
    else if Document.Stamp <> StampOf(Source) then
      SendDocument(Source);
  end;
end;

procedure TLspMainController.ForgetClosedFiles;
var
  i: Integer;
  Changed: Boolean;
begin
  Changed := False;
  for i := FDocuments.Count - 1 downto 0 do
    if SourceEditorManagerIntf.SourceEditorIntfWithFilename(
      FDocuments[i].FileName) = nil then
    begin
      if FReady and FDocuments[i].Opened then
        FServer.Send(BuildDidClose(FDocuments[i].Uri));
      FDocuments.Delete(i);
      Changed := True;
    end;
  if Changed then
    RefreshList;
end;

function TLspMainController.StartServer(const ACompiler: string;
  AOptions: TStrings): Boolean;
var
  FileName: string;
  Environment: TStringList;
begin
  Result := False;
  FileName := ServerFileName;
  if not FileExistsUTF8(FileName) then
  begin
    FFailed := True;
    Warn(Format(rsNotFound, [FileName]));
    Exit;
  end;
  Environment := TStringList.Create;
  try
    Environment.Values['PP'] := ACompiler;
    Environment.Values['FPCDIR'] := IDEMacroValue('FPCSrcDir');
    Environment.Values['LAZARUSDIR'] := IDEMacroValue('LazarusDir');
    Environment.Values['FPCTARGET'] := IDEMacroValue('TargetOS');
    Environment.Values['FPCTARGETCPU'] := IDEMacroValue('TargetCPU');
    try
      FServer := TLspServerProcess.Create(FileName, Environment);
    except
      on E: Exception do
      begin
        FServer := nil;
        FFailed := True;
        Warn(Format(rsCannotStart, [E.Message]));
        Exit;
      end;
    end;
  finally
    Environment.Free;
  end;
  FReady := False;
  FServer.OnMessage := @ServerMessage;
  FServer.OnExit := @ServerExited;
  FServer.Send(BuildInitialize(ACompiler, AOptions));
  SetStatus(rsStarting);
  Result := True;
end;

procedure TLspMainController.StopServer;
begin
  FReady := False;
  FreeAndNil(FServer);
  FDocuments.ServerLost;
end;

procedure TLspMainController.ServerExited(Sender: TObject);
begin
  FReady := False;
  Inc(FCrashes);
  if FCrashes >= MaxCrashes then
  begin
    FFailed := True;
    ClearAll;
    Warn(Format(rsCrashed, [FCrashes]));
  end;
  // o objeto está em uso por quem chamou; troca depois
  Application.QueueAsyncCall(@RestartAfterExit, 0);
end;

procedure TLspMainController.RestartAfterExit(Data: PtrInt);
begin
  StopServer;
  ScheduleCheck(FSettings.Delay);
end;

procedure TLspMainController.ServerMessage(const AMessage: string);
var
  Published: TLspPublishedDiagnostics;
begin
  case ParseMessage(AMessage, Published) of
    lmkInitialized:
      begin
        FReady := True;
        FServer.Send(BuildInitialized);
        SetStatus(rsReady);
        ScheduleCheck(LspMinDelay);
      end;
    lmkInitializeFailed:
      begin
        FFailed := True;
        Warn(Format(rsCannotStart, [Copy(AMessage, 1, 300)]));
      end;
    lmkDiagnostics:
      begin
        FCrashes := 0;
        ShowDiagnostics(Published);
      end;
  end;
end;

procedure TLspMainController.ShowDiagnostics(
  const APublished: TLspPublishedDiagnostics);
var
  Document: TLspDocument;
  Source: TSourceEditorInterface;
  Editor: TCustomSynEdit;
  Painter: TLspEditorPainter;
  i, k, Column, EndColumn, Line: Integer;
  Text: string;
begin
  Document := FDocuments.FindUri(APublished.Uri);
  // resposta de um texto que já não é o último enviado
  if (Document = nil) or (APublished.Version <> Document.Version) then
    Exit;
  Source := SourceEditorManagerIntf.SourceEditorIntfWithFilename(Document.FileName);
  // já foi digitado mais alguma coisa: outra verificação vem aí
  if (EditorOf(Source) = nil) or (StampOf(Source) <> Document.Stamp) then
    Exit;

  Document.Diagnostics.Clear;
  Editor := EditorOf(Source);
  for i := 0 to High(APublished.Items) do
    if FSettings.Shows(APublished.Items[i].Severity) then
      with APublished.Items[i] do
      begin
        Line := EnsureRange(APublished.Items[i].Line + 1, 1, Max(1, Editor.Lines.Count));
        Text := '';
        if Line <= Editor.Lines.Count then
          Text := Editor.Lines[Line - 1];
        Column := UTF16ToByteColumn(Text, StartChar);
        EndColumn := 0;
        if EndChar > StartChar then
          EndColumn := UTF16ToByteColumn(Text, EndChar);
        Document.Diagnostics.Add(Line, Column, EndColumn, Severity, Message, Text);
      end;

  // o mesmo arquivo pode estar em mais de uma janela
  for i := 0 to SourceEditorManagerIntf.SourceEditorCount - 1 do
  begin
    Source := SourceEditorManagerIntf.SourceEditors[i];
    if CompareFilenames(Source.FileName, Document.FileName) <> 0 then
      Continue;
    Editor := EditorOf(Source);
    if Editor = nil then
      Continue;
    Painter := TLspEditorPainter.ForEditor(Editor);
    Painter.ShowMessages := FSettings.ShowMessages;
    Painter.ClearDiagnostics;
    for k := 0 to Document.Diagnostics.Count - 1 do
      with Document.Diagnostics[k] do
        Painter.AddDiagnostic(Line, Column, EndColumn, Severity, Message);
    RemoveBuildMarks(Editor);
  end;
  RefreshList;
end;

{ As marcas da última compilação ficam no editor mesmo depois do erro corrigido. A
  classe delas é interna da IDE, por isso a comparação pelo nome. }
procedure TLspMainController.RemoveBuildMarks(AEditor: TCustomSynEdit);
var
  i: Integer;
  Marks: TSynEditMarkList;
begin
  Marks := TSynEdit(AEditor).Marks;
  for i := Marks.Count - 1 downto 0 do
    if Marks[i].ClassNameIs('TETMark') then
      Marks[i].Free;
end;

procedure TLspMainController.ClearAll;
var
  i: Integer;
  Painter: TLspEditorPainter;
begin
  for i := 0 to FDocuments.Count - 1 do
    FDocuments[i].Diagnostics.Clear;
  if SourceEditorManagerIntf <> nil then
    for i := 0 to SourceEditorManagerIntf.SourceEditorCount - 1 do
      if EditorOf(SourceEditorManagerIntf.SourceEditors[i]) <> nil then
      begin
        Painter := TLspEditorPainter.Existing(
          EditorOf(SourceEditorManagerIntf.SourceEditors[i]));
        if Painter <> nil then
          Painter.ClearDiagnostics;
      end;
  RefreshList;
end;

procedure TLspMainController.SettingsChanged(Sender: TObject);
begin
  FSettings.SaveToFile(SettingsFileName);
  RestartClick(nil);
end;

procedure TLspMainController.RestartClick(Sender: TObject);
begin
  FPause.Enabled := False;
  StopServer;
  ClearAll;
  FFailed := False;
  FCrashes := 0;
  if FSettings.Enabled then
    ScheduleCheck(ActivateDelay)
  else
    SetStatus(rsDisabled);
end;

procedure TLspMainController.SetStatus(const AStatus: string);
begin
  FStatus := AStatus;
  RefreshList;
end;

procedure TLspMainController.Warn(const AText: string);
begin
  SetStatus(AText);
  AddIDEMessage(mluImportant, 'Lsp4Lazarus: ' + AText);
end;

procedure TLspMainController.RefreshList;
begin
  if LspErrorListForm <> nil then
    LspErrorListForm.ShowDocuments(FDocuments, FStatus);
end;

procedure TLspMainController.JumpTo(const AFileName: string;
  ALine, AColumn: Integer);
begin
  LazarusIDE.DoOpenFileAndJumpToPos(AFileName, Point(AColumn, ALine), -1, -1, -1, []);
end;

procedure TLspMainController.CreateListWindow(Sender: TObject; aFormName: string;
  var AForm: TCustomForm; DoDisableAutoSizing: Boolean);
begin
  if CompareText(aFormName, LspErrorListName) <> 0 then
    Exit;
  IDEWindowCreators.CreateForm(LspErrorListForm, TLspErrorListForm,
    DoDisableAutoSizing, LazarusIDE.OwningComponent);
  LspErrorListForm.Name := LspErrorListName;
  LspErrorListForm.OnJump := @JumpTo;
  AForm := LspErrorListForm;
  RefreshList;
end;

procedure TLspMainController.ShowListClick(Sender: TObject);
begin
  IDEWindowCreators.ShowForm(LspErrorListName, True);
end;

function TLspMainController.SettingsFileName: string;
begin
  Result := AppendPathDelim(LazarusIDE.GetPrimaryConfigPath) + 'lsp4lazarus.json';
end;

function TLspMainController.ServerFileName: string;
var
  Package: TIDEPackage;
begin
  Result := FSettings.ServerPath;
  if Result <> '' then
    Exit;
  Package := PackageEditingInterface.FindPackageWithName('Lsp4Lazarus');
  if Package <> nil then
    Result := AppendPathDelim(Package.DirectoryExpanded) + 'pascal-language-server'
      + PathDelim + 'src' + PathDelim + 'standard' + PathDelim;
  Result := Result + 'pasls' + ExtractFileExt(Application.ExeName);
end;

finalization
  FreeAndNil(LspMainController);

end.
