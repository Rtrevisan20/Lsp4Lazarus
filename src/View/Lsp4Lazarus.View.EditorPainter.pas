unit Lsp4Lazarus.View.EditorPainter;

{ Desenha os erros em um editor: sublinhado no trecho errado e a mensagem depois
  do fim da linha. A mensagem só existe na tela, nunca no texto do editor.
  O gerenciador de marcações do SynEdit é o dono do objeto e o destrói. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, Graphics, LCLType, LCLIntf, SynEdit,
  SynEditMarkup, SynEditMiscClasses, SynEditTypes,
  Lsp4Lazarus.Model.Diagnostic;

type
  { TLspEditorPainter }

  TLspEditorPainter = class(TSynEditMarkup)
  private
    FDiagnostics: TLspDiagnosticList;
    FShowMessages: Boolean;
    FOnTextChanged: TNotifyEvent;
    function Editor: TCustomSynEdit;
    function GetLineText(ALine: Integer): string;
    function IsVisibleLine(ALine: Integer): Boolean;
    function FindAt(ALine, AColumn: Integer): TLspDiagnostic;
    function MessagePosition(ALine: Integer): TPoint;
    function FitText(ACanvas: TCanvas; const AText: string; AWidth: Integer): string;
    procedure PaintLineMessage(ACanvas: TCanvas; ALine: Integer; const AClip: TRect);
    procedure EditorPainted(Sender: TObject; EventType: TSynPaintEvent;
      const rcClip: TRect);
    procedure EditorResized(Sender: TObject);
    procedure InvalidateDiagnostics;
    procedure SetShowMessages(AValue: Boolean);
  protected
    procedure DoTextChanged(StartLine, EndLine, ACountDiff: Integer); override;
  public
    constructor Create(ASynEdit: TSynEditBase);
    destructor Destroy; override;
    { Devolve o desenhista do editor, criando-o na primeira vez. }
    class function ForEditor(AEditor: TCustomSynEdit): TLspEditorPainter;
    { O desenhista do editor, ou nil se ainda não foi criado }
    class function Existing(AEditor: TCustomSynEdit): TLspEditorPainter;
    procedure ClearDiagnostics;
    procedure AddDiagnostic(ALine, AColumn, AEndColumn: Integer;
      ASeverity: TLspSeverity; const AMessage: string);
    function GetMarkupAttributeAtRowCol(const aRow: Integer;
      const aStartCol: TLazSynDisplayTokenBound;
      const AnRtlInfo: TLazSynDisplayRtlInfo): TSynSelectedColor; override;
    procedure GetNextMarkupColAfterRowCol(const aRow: Integer;
      const aStartCol: TLazSynDisplayTokenBound;
      const AnRtlInfo: TLazSynDisplayRtlInfo;
      out ANextPhys, ANextLog: Integer); override;
    { Mensagens completas do que está no ponto (em pixels) do editor }
    function HintAt(X, Y: Integer): string;
    property Diagnostics: TLspDiagnosticList read FDiagnostics;
    property ShowMessages: Boolean read FShowMessages write SetShowMessages;
    { O texto do editor mudou, por qualquer motivo }
    property OnTextChanged: TNotifyEvent read FOnTextChanged write FOnTextChanged;
  end;

implementation

const
  SeverityColors: array[TLspSeverity] of TColor = (
    TColor($003C3CF0),  // erro: vermelho
    TColor($0000A5E6),  // aviso: laranja
    TColor($00D09030),  // informação: azul
    TColor($00909090)); // dica: cinza
  MessageGap = 4;       // espaço entre o código e a mensagem, em caracteres
  FoldedGap = 8;        // idem, quando a linha mostra o "..." do código dobrado
  MinMessageChars = 8;  // com menos espaço que isso, não desenha

function BlendColors(AColor, ABackground: TColor; APercent: Integer): TColor;
var
  A, B: LongInt;

  function Mix(X, Y: Integer): Integer;
  begin
    Result := (X * APercent + Y * (100 - APercent)) div 100;
  end;

begin
  A := ColorToRGB(AColor);
  B := ColorToRGB(ABackground);
  Result := RGBToColor(Mix(Red(A), Red(B)), Mix(Green(A), Green(B)),
    Mix(Blue(A), Blue(B)));
end;

{ TLspEditorPainter }

constructor TLspEditorPainter.Create(ASynEdit: TSynEditBase);
begin
  inherited Create(ASynEdit);
  FDiagnostics := TLspDiagnosticList.Create;
  FShowMessages := True;
  MarkupInfo.Foreground := clNone;
  MarkupInfo.Background := clNone;
  MarkupInfo.Style := [];
  MarkupInfo.StyleMask := [];
  // sem nenhuma cor definida, o SynEdit considera a marcação desligada
  MarkupInfo.FrameColor := SeverityColors[lsError];
  MarkupInfo.FrameEdges := sfeBottom;
  MarkupInfo.FrameStyle := slsWaved;
  Editor.RegisterPaintEventHandler(@EditorPainted, [peAfterPaint]);
  Editor.AddHandlerOnResize(@EditorResized);
end;

destructor TLspEditorPainter.Destroy;
begin
  Editor.RemoveHandlerOnResize(@EditorResized);
  Editor.UnRegisterPaintEventHandler(@EditorPainted);
  FreeAndNil(FDiagnostics);
  inherited Destroy;
end;

class function TLspEditorPainter.Existing(
  AEditor: TCustomSynEdit): TLspEditorPainter;
begin
  Result := TLspEditorPainter(AEditor.MarkupManager.MarkupByClass[TLspEditorPainter]);
end;

class function TLspEditorPainter.ForEditor(
  AEditor: TCustomSynEdit): TLspEditorPainter;
begin
  Result := Existing(AEditor);
  if Result <> nil then
    Exit;
  Result := TLspEditorPainter.Create(AEditor);
  AEditor.MarkupManager.AddMarkUp(Result);
end;

function TLspEditorPainter.Editor: TCustomSynEdit;
begin
  Result := TCustomSynEdit(SynEdit);
end;

function TLspEditorPainter.GetLineText(ALine: Integer): string;
begin
  if (Lines = nil) or (ALine < 1) or (ALine > Lines.Count) then
    Result := ''
  else
    Result := Lines[ALine - 1];
end;

function TLspEditorPainter.IsVisibleLine(ALine: Integer): Boolean;
begin
  // uma linha escondida por código dobrado não volta para o mesmo número
  Result := (ALine >= 1) and (Lines <> nil) and (ALine <= Lines.Count)
    and (ScreenRowToRow(RowToScreenRow(ALine)) = ALine);
end;

function TLspEditorPainter.FindAt(ALine, AColumn: Integer): TLspDiagnostic;
var
  i: Integer;
  D: TLspDiagnostic;
begin
  Result := nil;
  for i := 0 to FDiagnostics.Count - 1 do
  begin
    D := FDiagnostics[i];
    if (D.Line = ALine) and not D.Edited and (AColumn >= D.Column) and (AColumn < D.EndColumn)
      and ((Result = nil) or (D.Severity < Result.Severity)) then
      Result := D;
  end;
end;

procedure TLspEditorPainter.InvalidateDiagnostics;
var
  i: Integer;
begin
  for i := 0 to FDiagnostics.Count - 1 do
    InvalidateSynLines(FDiagnostics[i].Line, FDiagnostics[i].Line);
end;

procedure TLspEditorPainter.SetShowMessages(AValue: Boolean);
begin
  if FShowMessages = AValue then
    Exit;
  FShowMessages := AValue;
  InvalidateDiagnostics;
end;

procedure TLspEditorPainter.ClearDiagnostics;
begin
  InvalidateDiagnostics;
  FDiagnostics.Clear;
end;

procedure TLspEditorPainter.AddDiagnostic(ALine, AColumn, AEndColumn: Integer;
  ASeverity: TLspSeverity; const AMessage: string);
begin
  FDiagnostics.Add(ALine, AColumn, AEndColumn, ASeverity, AMessage,
    GetLineText(ALine));
  InvalidateSynLines(ALine, ALine);
end;

procedure TLspEditorPainter.DoTextChanged(StartLine, EndLine, ACountDiff: Integer);
begin
  if Assigned(FOnTextChanged) then
    FOnTextChanged(Self);
  if FDiagnostics.Count = 0 then
    Exit;
  InvalidateDiagnostics;
  if FDiagnostics.LinesChanged(StartLine, ACountDiff, @GetLineText) then
    InvalidateDiagnostics;
end;

procedure TLspEditorPainter.EditorResized(Sender: TObject);
begin
  // o corte com "..." depende da largura
  InvalidateDiagnostics;
end;

function TLspEditorPainter.GetMarkupAttributeAtRowCol(const aRow: Integer;
  const aStartCol: TLazSynDisplayTokenBound;
  const AnRtlInfo: TLazSynDisplayRtlInfo): TSynSelectedColor;
var
  D: TLspDiagnostic;
begin
  Result := nil;
  D := FindAt(aRow, aStartCol.Logical);
  if D = nil then
    Exit;
  MarkupInfo.FrameColor := SeverityColors[D.Severity];
  MarkupInfo.SetFrameBoundsLog(D.Column, D.EndColumn);
  Result := MarkupInfo;
end;

procedure TLspEditorPainter.GetNextMarkupColAfterRowCol(const aRow: Integer;
  const aStartCol: TLazSynDisplayTokenBound;
  const AnRtlInfo: TLazSynDisplayRtlInfo; out ANextPhys, ANextLog: Integer);

  procedure Consider(AColumn: Integer);
  begin
    if (AColumn > aStartCol.Logical) and ((ANextLog < 0) or (AColumn < ANextLog)) then
      ANextLog := AColumn;
  end;

var
  i: Integer;
begin
  ANextPhys := -1;
  ANextLog := -1;
  for i := 0 to FDiagnostics.Count - 1 do
    if FDiagnostics[i].Line = aRow then
    begin
      Consider(FDiagnostics[i].Column);
      Consider(FDiagnostics[i].EndColumn);
    end;
end;

function TLspEditorPainter.FitText(ACanvas: TCanvas; const AText: string;
  AWidth: Integer): string;
var
  U: UnicodeString;
  Low, High, Middle: Integer;
begin
  Result := AText;
  if ACanvas.TextWidth(Result) <= AWidth then
    Exit;
  U := UTF8Decode(AText);
  Low := 0;
  High := Length(U);
  while Low < High do
  begin
    Middle := (Low + High + 1) div 2;
    if ACanvas.TextWidth(UTF8Encode(Copy(U, 1, Middle)) + '...') <= AWidth then
      Low := Middle
    else
      High := Middle - 1;
  end;
  Result := UTF8Encode(Copy(U, 1, Low)) + '...';
end;

function TLspEditorPainter.MessagePosition(ALine: Integer): TPoint;
var
  EndOfLine: TPoint;
  Gap: Integer;
begin
  EndOfLine := LogicalToPhysicalPos(Point(Length(GetLineText(ALine)) + 1, ALine));
  Gap := MessageGap;
  if (ALine < Lines.Count) and not IsVisibleLine(ALine + 1) then
    Gap := FoldedGap;
  Result := Editor.ScreenXYToPixels(
    Editor.TextXYToScreenXY(Point(EndOfLine.X + Gap, ALine)));
end;

function TLspEditorPainter.HintAt(X, Y: Integer): string;
var
  Position: TPoint;
  i: Integer;
  D: TLspDiagnostic;
  OverMessage: Boolean;
begin
  Result := '';
  if (FDiagnostics.Count = 0) or (Lines = nil) or (X < Editor.Gutter.Width) then
    Exit;
  Position := Editor.PixelsToLogicalPos(Point(X, Y));
  if (Position.Y < 1) or (Position.Y > Lines.Count)
    or not IsVisibleLine(Position.Y) then
    Exit;
  OverMessage := FShowMessages and (X >= MessagePosition(Position.Y).X);
  for i := 0 to FDiagnostics.Count - 1 do
  begin
    D := FDiagnostics[i];
    if (D.Line = Position.Y) and (OverMessage or (not D.Edited
      and (Position.X >= D.Column) and (Position.X < D.EndColumn))) then
    begin
      if Result <> '' then
        Result := Result + LineEnding;
      Result := Result + D.Message;
    end;
  end;
end;

procedure TLspEditorPainter.PaintLineMessage(ACanvas: TCanvas; ALine: Integer;
  const AClip: TRect);
var
  Severity: TLspSeverity;
  Text: string;
  Pixels: TPoint;
  RightLimit: Integer;
begin
  Pixels := MessagePosition(ALine);
  if (Pixels.Y >= AClip.Bottom) or (Pixels.Y + Editor.LineHeight <= AClip.Top) then
    Exit;
  RightLimit := Editor.ClientWidth - Editor.RightGutter.Width - Editor.CharWidth;
  if RightLimit - Pixels.X < MinMessageChars * Editor.CharWidth then
    Exit;
  Text := FDiagnostics.MessageOfLine(ALine, Severity);
  ACanvas.Font.Color := BlendColors(SeverityColors[Severity], Editor.Color, 75);
  Text := FitText(ACanvas, Text, RightLimit - Pixels.X);
  // com rolagem horizontal, o começo pode cair sobre a margem dos números
  if Pixels.X >= Editor.Gutter.Width then
    ACanvas.TextOut(Pixels.X, Pixels.Y, Text);
end;

procedure TLspEditorPainter.EditorPainted(Sender: TObject;
  EventType: TSynPaintEvent; const rcClip: TRect);
var
  i, k: Integer;
  Repeated: Boolean;
  C: TCanvas;
begin
  if not FShowMessages or (FDiagnostics.Count = 0) or (Lines = nil) then
    Exit;
  C := Editor.Canvas;
  C.SaveHandleState;
  try
    C.Font.Assign(Editor.Font);
    C.Font.Style := [];
    C.Brush.Style := bsClear;
    for i := 0 to FDiagnostics.Count - 1 do
    begin
      Repeated := False;
      for k := 0 to i - 1 do
        if FDiagnostics[k].Line = FDiagnostics[i].Line then
          Repeated := True;
      if not Repeated and IsVisibleLine(FDiagnostics[i].Line) then
        PaintLineMessage(C, FDiagnostics[i].Line, rcClip);
    end;
  finally
    C.RestoreHandleState;
  end;
end;

end.
