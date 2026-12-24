unit Test.Model.ServerProcess;

{ Usa o pasls de verdade. O caminho vem da variável LSP_TEST_SERVER, e o do
  compilador, de PP; sem elas, os testes são ignorados. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  Lsp4Lazarus.Model.Protocol, Lsp4Lazarus.Model.ServerProcess;

type
  TTestServerProcess = class(TTestCase)
  private
    FServer: TLspServerProcess;
    FKinds: array[TLspMessageKind] of Integer;
    FLast: TLspPublishedDiagnostics;
    FExits: Integer;
    procedure Received(const AMessage: string);
    procedure Exited(Sender: TObject);
    procedure StartServer;
    function WaitFor(AKind: TLspMessageKind; ACount: Integer): Boolean;
  protected
    procedure TearDown; override;
  published
    procedure ReportsErrors;
    procedure BigTextDoesNotBlock;
    procedure StopsQuickly;
    procedure ReportsUnexpectedExit;
    procedure MissingExecutable;
  end;

implementation

procedure TTestServerProcess.Received(const AMessage: string);
var
  D: TLspPublishedDiagnostics;
  Kind: TLspMessageKind;
begin
  Kind := ParseMessage(AMessage, D);
  Inc(FKinds[Kind]);
  if Kind = lmkDiagnostics then
    FLast := D;
end;

procedure TTestServerProcess.Exited(Sender: TObject);
begin
  if Sender = FServer then
    Inc(FExits);
end;

procedure TTestServerProcess.StartServer;
var
  Options: TStringList;
begin
  FillChar(FKinds, SizeOf(FKinds), 0);
  FExits := 0;
  if not FileExists(GetEnvironmentVariable('LSP_TEST_SERVER')) then
    Ignore('defina LSP_TEST_SERVER e PP');
  FServer := TLspServerProcess.Create(GetEnvironmentVariable('LSP_TEST_SERVER'), nil);
  FServer.OnMessage := @Received;
  FServer.OnExit := @Exited;
  Options := TStringList.Create;
  Options.Add('-Sh');
  FServer.Send(BuildInitialize(GetEnvironmentVariable('PP'), Options));
  Options.Free;
  AssertTrue('initialize', WaitFor(lmkInitialized, 1));
end;

procedure TTestServerProcess.TearDown;
begin
  FreeAndNil(FServer);
end;

function TTestServerProcess.WaitFor(AKind: TLspMessageKind; ACount: Integer): Boolean;
var
  Start: QWord;
begin
  Start := GetTickCount64;
  while (FKinds[AKind] < ACount) and (GetTickCount64 - Start < 15000) do
    CheckSynchronize(10);
  Result := FKinds[AKind] >= ACount;
end;

procedure TTestServerProcess.ReportsErrors;
var
  Uri: string;
begin
  StartServer;
  Uri := FileNameToUri(GetTempDir(False) + 'pasta ção' + PathDelim + 'demo.pas');
  ForceDirectories(GetTempDir(False) + 'pasta ção');
  FServer.Send(BuildDidOpen(Uri,
    'unit demo;'#10'interface'#10'var a: Nada;'#10'implementation'#10'end.', 1));
  AssertTrue(WaitFor(lmkDiagnostics, 1));
  AssertEquals(Uri, FLast.Uri);
  AssertEquals(1, FLast.Version);
  AssertTrue(Length(FLast.Items) > 0);
  AssertEquals(2, FLast.Items[0].Line);
  AssertEquals(7, FLast.Items[0].StartChar);
  FServer.Send(BuildDidChange(Uri,
    'unit demo;'#10'interface'#10'var a: Integer;'#10'implementation'#10'end.', 2));
  AssertTrue(WaitFor(lmkDiagnostics, 2));
  AssertEquals(2, FLast.Version);
  AssertEquals(0, Length(FLast.Items));
  RemoveDir(GetTempDir(False) + 'pasta ção');
end;

procedure TTestServerProcess.BigTextDoesNotBlock;
var
  Start: QWord;
  i: Integer;
  Text: string;
begin
  StartServer;
  Text := 'unit demo; interface implementation'#10
    + StringOfChar(' ', 5 * 1024 * 1024) + #10'end.';
  Start := GetTickCount64;
  for i := 1 to 5 do
    FServer.Send(BuildDidOpen(FileNameToUri(GetTempDir(False) + 'demo.pas'), Text, i));
  AssertTrue('envio não espera o servidor', GetTickCount64 - Start < 1500);
  AssertTrue(WaitFor(lmkDiagnostics, 1));
end;

procedure TTestServerProcess.StopsQuickly;
var
  Start: QWord;
begin
  StartServer;
  Start := GetTickCount64;
  FreeAndNil(FServer);
  AssertTrue(GetTickCount64 - Start < 1000);
  CheckSynchronize(50);
  AssertEquals('parada pedida não é queda', 0, FExits);
end;

procedure TTestServerProcess.ReportsUnexpectedExit;
var
  Start: QWord;
begin
  StartServer;
  FServer.Send(BuildExit); // sai sem que o cliente tenha pedido para parar
  Start := GetTickCount64;
  while (FExits = 0) and (GetTickCount64 - Start < 5000) do
    CheckSynchronize(10);
  AssertEquals(1, FExits);
  FServer.Send(BuildInitialized); // enviar para um processo morto não falha
  CheckSynchronize(100);
end;

procedure TTestServerProcess.MissingExecutable;
begin
  try
    TLspServerProcess.Create(GetTempDir + 'naoexiste.exe', nil).Free;
  except
    on E: Exception do
      Exit;
  end;
  Fail('deveria falhar');
end;

initialization
  RegisterTest(TTestServerProcess);

end.
