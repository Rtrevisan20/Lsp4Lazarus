unit Lsp4Lazarus.View.Hint;

{ Dica com as mensagens completas quando o mouse para sobre um erro. Fica acima da
  linha, para não cobrir a dica que a própria IDE mostra abaixo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, ExtCtrls, LCLType, LMessages, SynEdit,
  Lsp4Lazarus.View.EditorPainter;

type
  { TLspHint }

  TLspHint = class
  private
    FWindow: THintWindow;
    FTimer: TTimer;
    FShownText: string;
    procedure UserInput(Sender: TObject; Msg: Cardinal);
    procedure TimerFired(Sender: TObject);
    function TextUnderMouse(out AEditor: TCustomSynEdit; out APoint: TPoint): string;
    procedure Hide;
  public
    constructor Create;
    destructor Destroy; override;
  end;

implementation

const
  HintDelay = 400; // ms

constructor TLspHint.Create;
begin
  inherited Create;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.Interval := HintDelay;
  FTimer.OnTimer := @TimerFired;
  Application.AddOnUserInputHandler(@UserInput);
end;

destructor TLspHint.Destroy;
begin
  if Application <> nil then
    Application.RemoveOnUserInputHandler(@UserInput);
  FTimer.Free;
  FWindow.Free;
  inherited Destroy;
end;

function TLspHint.TextUnderMouse(out AEditor: TCustomSynEdit;
  out APoint: TPoint): string;
var
  Control: TControl;
  Painter: TLspEditorPainter;
begin
  Result := '';
  AEditor := nil;
  APoint := Mouse.CursorPos;
  Control := FindDragTarget(APoint, True);
  if not (Control is TCustomSynEdit) then
    Exit;
  AEditor := TCustomSynEdit(Control);
  Painter := TLspEditorPainter.Existing(AEditor);
  if Painter = nil then
    Exit;
  APoint := AEditor.ScreenToClient(APoint);
  Result := Painter.HintAt(APoint.X, APoint.Y);
end;

procedure TLspHint.UserInput(Sender: TObject; Msg: Cardinal);
var
  Editor: TCustomSynEdit;
  P: TPoint;
begin
  if Msg = LM_MOUSEMOVE then
  begin
    if (FShownText <> '') and (TextUnderMouse(Editor, P) = FShownText) then
      Exit;
    Hide;
    FTimer.Enabled := False;
    FTimer.Enabled := Sender is TCustomSynEdit;
  end
  else
  begin
    FTimer.Enabled := False;
    Hide;
  end;
end;

procedure TLspHint.Hide;
begin
  FShownText := '';
  if FWindow <> nil then
    FWindow.Hide;
end;

procedure TLspHint.TimerFired(Sender: TObject);
var
  Editor: TCustomSynEdit;
  P: TPoint;
  Area: TRect;
  Text: string;
begin
  FTimer.Enabled := False;
  if not Application.Active then
    Exit;
  Text := TextUnderMouse(Editor, P);
  if Text = '' then
    Exit;
  if FWindow = nil then
    FWindow := THintWindow.Create(nil);
  Area := FWindow.CalcHintRect(Screen.Width div 2, Text, nil);
  P.Y := (P.Y div Editor.LineHeight) * Editor.LineHeight;
  P := Editor.ClientToScreen(P);
  OffsetRect(Area, P.X, P.Y - Area.Height - 2);
  FWindow.ActivateHint(Area, Text);
  FShownText := Text;
end;

end.
