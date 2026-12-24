unit Lsp4Lazarus.Model.Settings;

{ Configurações do pacote, gravadas em JSON na pasta de configuração da IDE. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, Lsp4Lazarus.Model.Diagnostic;

const
  LspMinDelay = 100;
  LspMaxDelay = 5000;

type
  { O que mostrar no editor e na lista }
  TLspShowLevel = (slErrors, slWarnings, slAll);

  { TLspSettings }

  TLspSettings = class
  private
    FDelay: Integer;
    FEnabled: Boolean;
    FServerPath: string;
    FShowLevel: TLspShowLevel;
    FShowMessages: Boolean;
    procedure SetDelay(AValue: Integer);
  public
    constructor Create;
    { Arquivo ausente ou inválido: ficam os valores padrão }
    procedure LoadFromFile(const AFileName: string);
    procedure SaveToFile(const AFileName: string);
    function Shows(ASeverity: TLspSeverity): Boolean;
    property Enabled: Boolean read FEnabled write FEnabled;
    { Mensagem no fim da linha }
    property ShowMessages: Boolean read FShowMessages write FShowMessages;
    property ShowLevel: TLspShowLevel read FShowLevel write FShowLevel;
    { Milissegundos sem digitar antes de verificar }
    property Delay: Integer read FDelay write SetDelay;
    { Vazio: o pasls que está junto do pacote }
    property ServerPath: string read FServerPath write FServerPath;
  end;

implementation

constructor TLspSettings.Create;
begin
  inherited Create;
  FEnabled := True;
  FShowMessages := True;
  FShowLevel := slWarnings;
  FDelay := 500;
end;

procedure TLspSettings.SetDelay(AValue: Integer);
begin
  if AValue < LspMinDelay then
    AValue := LspMinDelay;
  if AValue > LspMaxDelay then
    AValue := LspMaxDelay;
  FDelay := AValue;
end;

function TLspSettings.Shows(ASeverity: TLspSeverity): Boolean;
begin
  case FShowLevel of
    slErrors: Result := ASeverity = lsError;
    slWarnings: Result := ASeverity in [lsError, lsWarning];
  else
    Result := True;
  end;
end;

procedure TLspSettings.LoadFromFile(const AFileName: string);
var
  Text: TStringList;
  Data: TJSONData;
  Level: Integer;
begin
  if not FileExists(AFileName) then
    Exit;
  Data := nil;
  Text := TStringList.Create;
  try
    try
      Text.LoadFromFile(AFileName);
      Data := GetJSON(Text.Text);
      if not (Data is TJSONObject) then
        Exit;
      with TJSONObject(Data) do
      begin
        FEnabled := Get('enabled', FEnabled);
        FShowMessages := Get('showMessages', FShowMessages);
        Level := Get('showLevel', Ord(FShowLevel));
        if (Level >= Ord(Low(TLspShowLevel))) and (Level <= Ord(High(TLspShowLevel))) then
          FShowLevel := TLspShowLevel(Level);
        Delay := Get('delay', FDelay);
        FServerPath := Get('serverPath', FServerPath);
      end;
    except
      on E: Exception do ; // arquivo estragado: valores padrão
    end;
  finally
    Data.Free;
    Text.Free;
  end;
end;

procedure TLspSettings.SaveToFile(const AFileName: string);
var
  Text: TStringList;
  Data: TJSONObject;
begin
  Text := TStringList.Create;
  Data := TJSONObject.Create(['enabled', FEnabled, 'showMessages', FShowMessages,
    'showLevel', Ord(FShowLevel), 'delay', FDelay, 'serverPath', FServerPath]);
  try
    Text.Text := Data.FormatJSON;
    Text.SaveToFile(AFileName);
  finally
    Data.Free;
    Text.Free;
  end;
end;

end.
