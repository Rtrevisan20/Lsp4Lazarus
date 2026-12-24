unit Lsp4Lazarus.Model.Protocol;

{ Mensagens do LSP que o pacote usa: montagem, leitura e conversão de posições.
  Não depende da IDE. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, Lsp4Lazarus.Model.Diagnostic;

const
  LspInitializeId = 1;
  LspShutdownId = 2;

type
  { Junta os pedaços recebidos e devolve as mensagens completas. }

  TLspFramer = class
  private
    FBuffer: string;
  public
    procedure Feed(const AData: string);
    function Next(out AMessage: string): Boolean;
  end;

  { Linhas a partir de 0; colunas a partir de 0, em unidades UTF-16. }
  TLspRemoteDiagnostic = record
    Line: Integer;
    StartChar: Integer;
    EndChar: Integer; // na mesma linha; -1 se terminar em outra
    Severity: TLspSeverity;
    Message: string;
  end;

  TLspPublishedDiagnostics = record
    Uri: string;
    Version: Integer;
    Items: array of TLspRemoteDiagnostic;
  end;

  TLspMessageKind = (lmkOther, lmkInitialized, lmkInitializeFailed, lmkDiagnostics);

{ Acrescenta o cabeçalho com o tamanho }
function LspFrame(const AJson: string): string;
function FileNameToUri(const AFileName: string): string;
{ Coluna em bytes, a partir de 1, de uma coluna UTF-16 a partir de 0 }
function UTF16ToByteColumn(const ALineText: string; AChar: Integer): Integer;

function BuildInitialize(const ACompiler: string; AOptions: TStrings): string;
function BuildInitialized: string;
function BuildConfiguration(const ACompiler: string; AOptions: TStrings): string;
function BuildDidOpen(const AUri, AText: string; AVersion: Integer): string;
function BuildDidChange(const AUri, AText: string; AVersion: Integer): string;
function BuildDidClose(const AUri: string): string;
function BuildShutdown: string;
function BuildExit: string;

function ParseMessage(const AJson: string;
  out ADiagnostics: TLspPublishedDiagnostics): TLspMessageKind;

implementation

{ TLspFramer }

procedure TLspFramer.Feed(const AData: string);
begin
  FBuffer := FBuffer + AData;
end;

function TLspFramer.Next(out AMessage: string): Boolean;
const
  LengthHeader = 'content-length:';
var
  HeaderEnd, P, Size: Integer;
  Header: string;
begin
  Result := False;
  AMessage := '';
  HeaderEnd := Pos(#13#10#13#10, FBuffer);
  if HeaderEnd = 0 then
    Exit;
  Header := LowerCase(Copy(FBuffer, 1, HeaderEnd - 1)) + #13;
  Size := 0;
  P := Pos(LengthHeader, Header);
  if P > 0 then
  begin
    Delete(Header, 1, P + Length(LengthHeader) - 1);
    Size := StrToIntDef(Trim(Copy(Header, 1, Pos(#13, Header) - 1)), 0);
  end;
  if Length(FBuffer) < HeaderEnd + 3 + Size then
    Exit;
  AMessage := Copy(FBuffer, HeaderEnd + 4, Size);
  Delete(FBuffer, 1, HeaderEnd + 3 + Size);
  Result := True;
end;

function LspFrame(const AJson: string): string;
begin
  Result := Format('Content-Length: %d'#13#10#13#10, [Length(AJson)]) + AJson;
end;

function FileNameToUri(const AFileName: string): string;
const
  Safe = ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~', '/', ':'];
var
  C: Char;
  Path: string;
begin
  Path := StringReplace(AFileName, '\', '/', [rfReplaceAll]);
  if (Path <> '') and (Path[1] <> '/') then
    Path := '/' + Path;
  Result := 'file://';
  for C in Path do
    if C in Safe then
      Result := Result + C
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
end;

function UTF16ToByteColumn(const ALineText: string; AChar: Integer): Integer;
var
  Units: Integer;
begin
  Result := 1;
  Units := 0;
  while (Result <= Length(ALineText)) and (Units < AChar) do
  begin
    if Ord(ALineText[Result]) >= $F0 then
      Inc(Units, 2) // fora do plano básico: dois códigos UTF-16
    else
      Inc(Units);
    Inc(Result);
    while (Result <= Length(ALineText)) and (Ord(ALineText[Result]) and $C0 = $80) do
      Inc(Result);
  end;
  // posição depois do fim da linha
  Inc(Result, AChar - Units);
end;

function Finish(AMessage: TJSONObject): string;
begin
  AMessage.Strings['jsonrpc'] := '2.0';
  try
    Result := AMessage.AsJSON;
  finally
    AMessage.Free;
  end;
end;

function Notification(const AMethod: string; AParams: TJSONObject): string;
begin
  Result := Finish(TJSONObject.Create(['method', AMethod, 'params', AParams]));
end;

function CheckSettings(const ACompiler: string; AOptions: TStrings): TJSONObject;
var
  Options: TJSONArray;
  S: string;
begin
  Options := TJSONArray.Create;
  for S in AOptions do
    Options.Add(S);
  // a pausa é feita aqui na IDE, então o servidor compila na hora
  Result := TJSONObject.Create(['compilerCheck', True, 'compilerCheckDelay', 0,
    'compiler', ACompiler, 'fpcOptions', Options]);
end;

function BuildInitialize(const ACompiler: string; AOptions: TStrings): string;
begin
  Result := Finish(TJSONObject.Create(['id', LspInitializeId,
    'method', 'initialize',
    'params', TJSONObject.Create([
      'clientInfo', TJSONObject.Create(['name', 'Lsp4Lazarus']),
      'capabilities', TJSONObject.Create,
      'initializationOptions', CheckSettings(ACompiler, AOptions)])]));
end;

function BuildInitialized: string;
begin
  Result := Notification('initialized', TJSONObject.Create);
end;

function BuildConfiguration(const ACompiler: string; AOptions: TStrings): string;
begin
  Result := Notification('workspace/didChangeConfiguration',
    TJSONObject.Create(['settings', CheckSettings(ACompiler, AOptions)]));
end;

function BuildDidOpen(const AUri, AText: string; AVersion: Integer): string;
begin
  Result := Notification('textDocument/didOpen', TJSONObject.Create([
    'textDocument', TJSONObject.Create(['uri', AUri, 'languageId', 'pascal',
      'version', AVersion, 'text', AText])]));
end;

function BuildDidChange(const AUri, AText: string; AVersion: Integer): string;
begin
  Result := Notification('textDocument/didChange', TJSONObject.Create([
    'textDocument', TJSONObject.Create(['uri', AUri, 'version', AVersion]),
    'contentChanges', TJSONArray.Create([TJSONObject.Create(['text', AText])])]));
end;

function BuildDidClose(const AUri: string): string;
begin
  Result := Notification('textDocument/didClose', TJSONObject.Create([
    'textDocument', TJSONObject.Create(['uri', AUri])]));
end;

function BuildShutdown: string;
begin
  Result := Finish(TJSONObject.Create(['id', LspShutdownId, 'method', 'shutdown']));
end;

function BuildExit: string;
begin
  Result := Finish(TJSONObject.Create(['method', 'exit']));
end;

procedure ReadDiagnostics(AParams: TJSONObject; out AResult: TLspPublishedDiagnostics);
var
  Items: TJSONArray;
  Item: TJSONObject;
  i, EndLine: Integer;

  function Number(const APath: string; ADefault: Integer): Integer;
  var
    Data: TJSONData;
  begin
    Data := Item.FindPath(APath);
    if Data is TJSONNumber then
      Result := Data.AsInteger
    else
      Result := ADefault;
  end;

begin
  AResult := Default(TLspPublishedDiagnostics);
  AResult.Uri := AParams.Get('uri', '');
  AResult.Version := AParams.Get('version', -1);
  if not AParams.Find('diagnostics', Items) then
    Exit;
  SetLength(AResult.Items, Items.Count);
  for i := 0 to Items.Count - 1 do
  begin
    Item := Items.Objects[i];
    with AResult.Items[i] do
    begin
      Line := Number('range.start.line', 0);
      StartChar := Number('range.start.character', 0);
      EndLine := Number('range.end.line', Line);
      EndChar := Number('range.end.character', -1);
      if EndLine <> Line then
        EndChar := -1;
      case Number('severity', 1) of
        2: Severity := lsWarning;
        3: Severity := lsInformation;
        4: Severity := lsHint;
      else
        Severity := lsError;
      end;
      Message := Item.Get('message', '');
    end;
  end;
end;

function ParseMessage(const AJson: string;
  out ADiagnostics: TLspPublishedDiagnostics): TLspMessageKind;
var
  Data: TJSONData;
  Obj, Params: TJSONObject;
begin
  Result := lmkOther;
  ADiagnostics := Default(TLspPublishedDiagnostics);
  Data := nil;
  try
    try
      Data := GetJSON(AJson);
      if not (Data is TJSONObject) then
        Exit;
      Obj := TJSONObject(Data);
      if Obj.Get('method', '') = 'textDocument/publishDiagnostics' then
      begin
        if Obj.Find('params', Params) then
        begin
          ReadDiagnostics(Params, ADiagnostics);
          Result := lmkDiagnostics;
        end;
      end
      else if (Obj.Get('method', '') = '') and (Obj.Get('id', 0) = LspInitializeId) then
        if Obj.Find('result') <> nil then
          Result := lmkInitialized
        else
          Result := lmkInitializeFailed;
    except
      on E: Exception do
        Result := lmkOther; // mensagem malformada: ignora
    end;
  finally
    Data.Free;
  end;
end;

end.
