unit Lsp4Lazarus.Model.ServerProcess;

{ O processo do servidor pasls. A leitura e a escrita ficam em threads próprias:
  a IDE nunca espera pelo servidor. OnMessage e OnExit são chamados na thread
  principal. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, Process, Pipes, Lsp4Lazarus.Model.Protocol;

type
  TLspMessageEvent = procedure(const AMessage: string) of object;

  { TLspServerProcess }

  TLspServerProcess = class
  private
    FProcess: TProcess;
    FLock: TCriticalSection;
    FOutbox: TStringList;
    FInbox: TStringList;
    FWakeUp: TEvent;
    FReader, FErrorReader, FWriter: TThread;
    FErrorText: string;
    FEnded: Boolean;
    FStopping: Boolean;
    FOnMessage: TLspMessageEvent;
    FOnExit: TNotifyEvent;
    function TakeOutgoing(out AText: string): Boolean;
    procedure Received(const AMessage: string);
    procedure ErrorReceived(const AText: string);
    procedure ReaderEnded;
    procedure Deliver;
    function GetErrorText: string;
  public
    constructor Create(const AExecutable: string; AEnvironment: TStrings);
    { Encerra o servidor. Espera pouco; se ele não sair, é finalizado. }
    destructor Destroy; override;
    procedure Send(const AJson: string);
    { Últimas linhas que o servidor escreveu na saída de erros }
    property ErrorText: string read GetErrorText;
    property OnMessage: TLspMessageEvent read FOnMessage write FOnMessage;
    { O servidor terminou sem ter sido pedido. Não destrua o objeto aqui dentro. }
    property OnExit: TNotifyEvent read FOnExit write FOnExit;
  end;

implementation

const
  StopTimeout = 1500; // ms
  MaxErrorText = 4000;

type
  { TPipeReader }

  TPipeReader = class(TThread)
  private
    FOwner: TLspServerProcess;
    FStream: TInputPipeStream;
    FIsError: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TLspServerProcess; AStream: TInputPipeStream;
      AIsError: Boolean);
  end;

  { TPipeWriter }

  TPipeWriter = class(TThread)
  private
    FOwner: TLspServerProcess;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TLspServerProcess);
  end;

{ TPipeReader }

constructor TPipeReader.Create(AOwner: TLspServerProcess;
  AStream: TInputPipeStream; AIsError: Boolean);
begin
  FOwner := AOwner;
  FStream := AStream;
  FIsError := AIsError;
  inherited Create(False);
end;

procedure TPipeReader.Execute;
var
  Data, Message: string;
  Count: Integer;
  Framer: TLspFramer;
begin
  Data := '';
  Framer := TLspFramer.Create;
  try
    try
      repeat
        SetLength(Data, 65536);
        Count := FStream.Read(Data[1], Length(Data));
        if Count <= 0 then
          Break;
        SetLength(Data, Count);
        if FIsError then
          FOwner.ErrorReceived(Data)
        else
        begin
          Framer.Feed(Data);
          while Framer.Next(Message) do
            FOwner.Received(Message);
        end;
      until False;
    except
      on E: Exception do ; // o servidor terminou
    end;
  finally
    Framer.Free;
  end;
  if not FIsError then
    FOwner.ReaderEnded;
end;

{ TPipeWriter }

constructor TPipeWriter.Create(AOwner: TLspServerProcess);
begin
  FOwner := AOwner;
  inherited Create(False);
end;

procedure TPipeWriter.Execute;
var
  Text: string;
begin
  try
    while not Terminated do
    begin
      while FOwner.TakeOutgoing(Text) do
        FOwner.FProcess.Input.WriteBuffer(Text[1], Length(Text));
      if not Terminated then
        FOwner.FWakeUp.WaitFor(INFINITE);
    end;
  except
    on E: Exception do ; // o servidor terminou; quem avisa é a leitura
  end;
end;

{ TLspServerProcess }

constructor TLspServerProcess.Create(const AExecutable: string;
  AEnvironment: TStrings);
var
  i: Integer;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FWakeUp := TEvent.Create(nil, False, False, '');
  FOutbox := TStringList.Create;
  FInbox := TStringList.Create;
  FProcess := TProcess.Create(nil);
  FProcess.Executable := AExecutable;
  FProcess.CurrentDirectory := ExtractFileDir(AExecutable);
  FProcess.Options := [poUsePipes, poNoConsole];
  for i := 1 to GetEnvironmentVariableCount do
    if (AEnvironment = nil)
      or (AEnvironment.IndexOfName(Copy(GetEnvironmentString(i), 1,
        Pos('=', GetEnvironmentString(i)) - 1)) < 0) then
      FProcess.Environment.Add(GetEnvironmentString(i));
  if AEnvironment <> nil then
    FProcess.Environment.AddStrings(AEnvironment);
  FProcess.Execute;
  FReader := TPipeReader.Create(Self, FProcess.Output, False);
  FErrorReader := TPipeReader.Create(Self, FProcess.Stderr, True);
  FWriter := TPipeWriter.Create(Self);
end;

destructor TLspServerProcess.Destroy;
var
  Start: QWord;
begin
  FStopping := True;
  if FWriter <> nil then
  begin
    if FProcess.Running then
    begin
      Send(BuildShutdown);
      Send(BuildExit);
      Start := GetTickCount64;
      while FProcess.Running and (GetTickCount64 - Start < StopTimeout) do
        Sleep(10);
    end;
    if FProcess.Running then
      FProcess.Terminate(1);
    // sem o processo, as leituras e escritas pendentes terminam
    FWriter.Terminate;
    FWakeUp.SetEvent;
    FWriter.WaitFor;
    FReader.WaitFor;
    FErrorReader.WaitFor;
    FWriter.Free;
    FReader.Free;
    FErrorReader.Free;
  end;
  TThread.RemoveQueuedEvents(@Deliver);
  FProcess.Free;
  FInbox.Free;
  FOutbox.Free;
  FWakeUp.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TLspServerProcess.Send(const AJson: string);
begin
  FLock.Acquire;
  try
    FOutbox.Add(LspFrame(AJson));
  finally
    FLock.Release;
  end;
  FWakeUp.SetEvent;
end;

function TLspServerProcess.TakeOutgoing(out AText: string): Boolean;
begin
  FLock.Acquire;
  try
    Result := FOutbox.Count > 0;
    AText := '';
    if Result then
    begin
      AText := FOutbox[0];
      FOutbox.Delete(0);
    end;
  finally
    FLock.Release;
  end;
end;

procedure TLspServerProcess.Received(const AMessage: string);
begin
  FLock.Acquire;
  try
    FInbox.Add(AMessage);
  finally
    FLock.Release;
  end;
  TThread.Queue(nil, @Deliver);
end;

procedure TLspServerProcess.ErrorReceived(const AText: string);
begin
  FLock.Acquire;
  try
    FErrorText := FErrorText + AText;
    if Length(FErrorText) > MaxErrorText then
      Delete(FErrorText, 1, Length(FErrorText) - MaxErrorText);
  finally
    FLock.Release;
  end;
end;

function TLspServerProcess.GetErrorText: string;
begin
  FLock.Acquire;
  try
    Result := FErrorText;
  finally
    FLock.Release;
  end;
end;

procedure TLspServerProcess.ReaderEnded;
begin
  FLock.Acquire;
  FEnded := True;
  FLock.Release;
  TThread.Queue(nil, @Deliver);
end;

procedure TLspServerProcess.Deliver;
var
  Message: string;
  Found, Ended: Boolean;
begin
  if FStopping then
    Exit;
  repeat
    FLock.Acquire;
    Found := FInbox.Count > 0;
    Ended := FEnded and not Found;
    if Found then
    begin
      Message := FInbox[0];
      FInbox.Delete(0);
    end;
    FLock.Release;
    if Found and Assigned(FOnMessage) then
      FOnMessage(Message);
  until not Found;
  if Ended then
  begin
    FStopping := True; // avisa uma vez só
    if Assigned(FOnExit) then
      FOnExit(Self);
  end;
end;

end.
