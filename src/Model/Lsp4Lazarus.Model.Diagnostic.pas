unit Lsp4Lazarus.Model.Diagnostic;

{ Erros e avisos de uma unit. Não depende da IDE nem do SynEdit.
  Linhas e colunas começam em 1; colunas são em bytes (posição lógica). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl;

type
  TLspSeverity = (lsError, lsWarning, lsInformation, lsHint);

  { Devolve o texto atual de uma linha; '' se ela não existir. }
  TLspGetLineText = function(ALine: Integer): string of object;

  { TLspDiagnostic }

  TLspDiagnostic = class
  public
    Line: Integer;
    Column: Integer;
    EndColumn: Integer; // exclusiva
    Severity: TLspSeverity;
    Message: string;
    LineText: string;    // texto atual da linha
    CheckedText: string; // texto da linha quando o erro foi encontrado
    { A linha mudou desde então: a mensagem fica até a próxima verificação, mas
      a posição do trecho não vale mais. }
    function Edited: Boolean;
  end;

  TLspDiagnosticItems = specialize TFPGObjectList<TLspDiagnostic>;

  { TLspDiagnosticList }

  TLspDiagnosticList = class
  private
    FItems: TLspDiagnosticItems;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TLspDiagnostic;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { Se AEndColumn <= AColumn, o trecho é o símbolo que está em AColumn. }
    function Add(ALine, AColumn, AEndColumn: Integer; ASeverity: TLspSeverity;
      const AMessage, ALineText: string): TLspDiagnostic;
    { Acompanha uma edição: desloca os erros das linhas que mudaram de lugar e
      remove os das linhas apagadas. Devolve True se algo mudou. }
    function LinesChanged(AFirstLine, ACountDiff: Integer;
      AGetLineText: TLspGetLineText): Boolean;
    { Texto do fim da linha: a primeira mensagem e quantas faltam, "(+2)". }
    function MessageOfLine(ALine: Integer; out ASeverity: TLspSeverity): string;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TLspDiagnostic read GetItem; default;
  end;

{ Limites do símbolo em AColumn. O FPC às vezes aponta para logo depois do
  símbolo; nesse caso vale o símbolo anterior. }
procedure GetTokenBounds(const ALineText: string; AColumn: Integer;
  out AStart, AEnd: Integer);

implementation

const
  IdentChars = ['A'..'Z', 'a'..'z', '0'..'9', '_', #128..#255];

procedure GetTokenBounds(const ALineText: string; AColumn: Integer;
  out AStart, AEnd: Integer);
var
  Len, i, Open: Integer;
begin
  Len := Length(ALineText);
  AStart := AColumn;
  if AStart > Len + 1 then
    AStart := Len + 1;
  if AStart < 1 then
    AStart := 1;

  // dentro de um texto entre aspas: marca o texto inteiro
  Open := 0;
  for i := 1 to Len do
    if ALineText[i] = '''' then
    begin
      if Open = 0 then
      begin
        if i > AStart then
          Break;
        Open := i;
      end
      else
      begin
        if AStart <= i then
        begin
          AStart := Open;
          AEnd := i + 1;
          Exit;
        end;
        Open := 0;
      end;
    end;

  if ((AStart > Len) or not (ALineText[AStart] in IdentChars))
    and (AStart > 1) and (ALineText[AStart - 1] in IdentChars) then
    Dec(AStart);
  AEnd := AStart + 1;
  if (AStart <= Len) and (ALineText[AStart] in IdentChars) then
  begin
    while (AStart > 1) and (ALineText[AStart - 1] in IdentChars) do
      Dec(AStart);
    while (AEnd <= Len) and (ALineText[AEnd] in IdentChars) do
      Inc(AEnd);
  end;
end;

{ TLspDiagnostic }

function TLspDiagnostic.Edited: Boolean;
begin
  Result := LineText <> CheckedText;
end;

{ TLspDiagnosticList }

constructor TLspDiagnosticList.Create;
begin
  inherited Create;
  FItems := TLspDiagnosticItems.Create(True);
end;

destructor TLspDiagnosticList.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TLspDiagnosticList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TLspDiagnosticList.GetItem(AIndex: Integer): TLspDiagnostic;
begin
  Result := FItems[AIndex];
end;

procedure TLspDiagnosticList.Clear;
begin
  FItems.Clear;
end;

function TLspDiagnosticList.Add(ALine, AColumn, AEndColumn: Integer;
  ASeverity: TLspSeverity; const AMessage, ALineText: string): TLspDiagnostic;
begin
  Result := TLspDiagnostic.Create;
  Result.Line := ALine;
  Result.Column := AColumn;
  Result.EndColumn := AEndColumn;
  if AEndColumn <= AColumn then
    GetTokenBounds(ALineText, AColumn, Result.Column, Result.EndColumn);
  Result.Severity := ASeverity;
  Result.Message := AMessage;
  Result.LineText := ALineText;
  Result.CheckedText := ALineText;
  FItems.Add(Result);
end;

function TLspDiagnosticList.LinesChanged(AFirstLine, ACountDiff: Integer;
  AGetLineText: TLspGetLineText): Boolean;

  function SameText(ADiagnostic: TLspDiagnostic; ALine: Integer): Boolean;
  begin
    Result := (ALine >= AFirstLine) and (AGetLineText(ALine) = ADiagnostic.LineText);
  end;

var
  i, NewLine: Integer;
  D: TLspDiagnostic;
begin
  Result := False;
  for i := FItems.Count - 1 downto 0 do
  begin
    D := FItems[i];
    if D.Line < AFirstLine then
      Continue;
    // na primeira linha alterada, o texto pode ter ficado (Enter no fim dela)
    if ((D.Line = AFirstLine) or (ACountDiff = 0)) and SameText(D, D.Line) then
      Continue;
    NewLine := D.Line + ACountDiff;
    if (ACountDiff <> 0) and SameText(D, NewLine) then
      D.Line := NewLine
    else if (ACountDiff = 0) or ((ACountDiff > 0) and (D.Line = AFirstLine)) then
      D.LineText := AGetLineText(D.Line)
    else
      FItems.Delete(i);
    Result := True;
  end;
end;

function TLspDiagnosticList.MessageOfLine(ALine: Integer;
  out ASeverity: TLspSeverity): string;
var
  i, Others: Integer;
  First: TLspDiagnostic;
begin
  Result := '';
  ASeverity := lsHint;
  First := nil;
  Others := 0;
  for i := 0 to FItems.Count - 1 do
    if FItems[i].Line = ALine then
    begin
      if First = nil then
        First := FItems[i]
      else
      begin
        Inc(Others);
        // o mais grave vem primeiro; empatados, o que está mais à esquerda
        if (FItems[i].Severity < First.Severity)
          or ((FItems[i].Severity = First.Severity)
            and (FItems[i].Column < First.Column)) then
          First := FItems[i];
      end;
    end;
  if First = nil then
    Exit;
  ASeverity := First.Severity;
  Result := StringReplace(First.Message, LineEnding, ' ', [rfReplaceAll]);
  if Others > 0 then
    Result := Result + Format(' (+%d)', [Others]);
end;

end.
