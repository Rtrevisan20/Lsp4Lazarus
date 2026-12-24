program PainterVisualTest;

{ Prova que a mensagem e o sublinhado não deixam rastros na tela. Depois de cada
  ação, compara a janela com um redesenho completo do editor.
  Uso: PainterVisualTest <pasta para as imagens> }

{$mode objfpc}{$H+}
{$apptype console}

uses
  Interfaces, Classes, SysUtils, Types, Forms, Controls, Graphics, LCLType,
  LCLIntf, SynEdit, SynEditTypes, SynEditKeyCmds, SynHighlighterPas,
  Lsp4Lazarus.Model.Diagnostic, Lsp4Lazarus.View.EditorPainter;

var
  Form: TForm;
  Editor: TSynEdit;
  Painter: TLspEditorPainter;
  Folder: string;
  Failures: Integer = 0;

procedure Settle;
var
  i: Integer;
begin
  for i := 1 to 4 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
end;

function Capture: TBitmap;
var
  DC: HDC;
begin
  Result := TBitmap.Create;
  DC := GetDC(Editor.Handle);
  Result.LoadFromDevice(DC);
  ReleaseDC(Editor.Handle, DC);
end;

function CountDifferences(A, B: TBitmap): Integer;
var
  PA, PB: PLongWord;
  i: Integer;
begin
  Result := -1; // tamanhos diferentes: não dá para comparar
  if (A.Width <> B.Width) or (A.Height <> B.Height) then
    Exit;
  Result := 0;
  PA := PLongWord(A.RawImage.Data);
  PB := PLongWord(B.RawImage.Data);
  for i := 0 to Integer(A.RawImage.DataSize div 4) - 1 do
    if (PA[i] and $FFFFFF) <> (PB[i] and $FFFFFF) then
      Inc(Result);
end;

function CountColors(A: TBitmap): Integer; // até 50; uma captura vazia tem 1
type
  TSeenColors = array[0..49] of LongWord;
var
  P: PLongWord;
  Seen: TSeenColors;
  i, k: Integer;
  Found: Boolean;
begin
  Result := 0;
  Seen := Default(TSeenColors);
  P := PLongWord(A.RawImage.Data);
  for i := 0 to Integer(A.RawImage.DataSize div 4) - 1 do
  begin
    Found := False;
    for k := 0 to Result - 1 do
      if Seen[k] = (P[i] and $FFFFFF) then
      begin
        Found := True;
        Break;
      end;
    if not Found then
    begin
      Seen[Result] := P[i] and $FFFFFF;
      Inc(Result);
      if Result = 50 then
        Exit;
    end;
  end;
end;

procedure SavePng(A: TBitmap; const AName: string);
var
  Png: TPortableNetworkGraphic;
begin
  Png := TPortableNetworkGraphic.Create;
  Png.Assign(A);
  Png.SaveToFile(Folder + AName + '.png');
  Png.Free;
end;

procedure Report(AOk: Boolean; const AName, ADetail: string);
begin
  if not AOk then
    Inc(Failures);
  WriteLn(BoolToStr(AOk, 'ok    ', 'FALHA '), AName, '  ', ADetail);
end;

procedure Check(const AName: string);
var
  Before, After: TBitmap;
  Diff: Integer;
begin
  Settle;
  Before := Capture;
  Editor.Invalidate;
  Settle;
  After := Capture;
  Diff := CountDifferences(Before, After);
  SavePng(Before, AName);
  if Diff <> 0 then
    SavePng(After, AName + '_esperado');
  Report(Diff = 0, AName, Format('%d pixels diferentes, %d erros',
    [Diff, Painter.Diagnostics.Count]));
  Before.Free;
  After.Free;
end;

procedure Fill;
var
  i: Integer;
begin
  Editor.Lines.BeginUpdate;
  Editor.Lines.Clear;
  Editor.Lines.Add('unit Demo;');
  Editor.Lines.Add('interface');
  Editor.Lines.Add('implementation');
  for i := 1 to 30 do
  begin
    Editor.Lines.Add(Format('procedure Teste%d;', [i]));
    Editor.Lines.Add('var i: Integer;');
    Editor.Lines.Add('begin');
    Editor.Lines.Add('  i := ''abc'';');
    Editor.Lines.Add('end;');
  end;
  Editor.Lines.Add('end.');
  Editor.Lines.EndUpdate;
end;

procedure Mark;
var
  i: Integer;
begin
  Painter.ClearDiagnostics;
  for i := 0 to Editor.Lines.Count - 1 do
    if Pos('''abc''', Editor.Lines[i]) > 0 then
      Painter.AddDiagnostic(i + 1, 8, 0, lsError,
        'Incompatible types: got "Constant String" expected "LongInt"');
  Painter.AddDiagnostic(4, 11, 0, lsWarning, 'Aviso com acentuação: não usado');
end;

{ Linha da tela, a partir de 1, em que uma linha do texto aparece }
function ScreenLine(ALine: Integer): Integer;
begin
  Result := Editor.TextXYToScreenXY(Point(1, ALine)).Y;
end;

procedure Run;
var
  Original: string;
  Clean, Again, WithoutMarks: TBitmap;
  Count, Diff: Integer;
begin
  Fill;
  Settle;
  Clean := Capture;
  SavePng(Clean, '00_inicio');
  Report(CountColors(Clean) > 2, 'captura_valida',
    IntToStr(CountColors(Clean)) + ' cores');
  // controle, ainda sem o Lsp4Lazarus: selecionar tudo muda a margem do SynEdit?
  Editor.SelectAll;
  Settle;
  Editor.LogicalCaretXY := Point(1, 1);
  Settle;
  Again := Capture;
  WriteLn('controle sem Lsp4Lazarus: selecionar e voltar muda ',
    CountDifferences(Clean, Again), ' pixels');
  Clean.Free;
  Clean := Again;
  Painter := TLspEditorPainter.ForEditor(Editor);
  Report(TLspEditorPainter.ForEditor(Editor) = Painter, 'um_por_editor', '');
  Original := Editor.Lines.Text;
  Mark;
  Check('01_marcado');
  Again := Capture;
  Report(CountDifferences(Clean, Again) > 500, 'desenhou_algo', '');
  Again.Free;
  Editor.TopLine := 6;
  Check('02_rolar_baixo');
  Editor.TopLine := 3;
  Check('03_rolar_cima');
  Editor.TopLine := 40;
  Editor.TopLine := 1;
  Check('04_rolar_longe');
  Editor.LeftChar := 6;
  Check('05_rolar_lado');
  Editor.LeftChar := 1;
  Check('06_voltar_lado');
  Report(Editor.Lines.Text = Original, 'texto_intacto', '');

  Editor.LogicalCaretXY := Point(1, 4);
  Editor.CommandProcessor(ecFoldCurrent, '', nil);
  Report(ScreenLine(9) < 9, 'dobrou_mesmo',
    'linha 9 na posição ' + IntToStr(ScreenLine(9)));
  Check('07_dobrado');
  Editor.CommandProcessor(EcUnFoldCurrent, '', nil);
  Report(ScreenLine(9) = 9, 'desdobrou_mesmo', '');
  Check('08_desdobrado');

  Editor.LogicalCaretXY := Point(1, 7);
  Editor.CommandProcessor(ecInsertLine, '', nil);
  Check('09_linha_inserida');
  Report(Painter.Diagnostics[0].Line = 8, 'erro_desceu',
    'linha ' + IntToStr(Painter.Diagnostics[0].Line));
  Editor.CommandProcessor(ecUndo, '', nil);
  Check('10_desfeito');

  Count := Painter.Diagnostics.Count;
  Editor.LogicalCaretXY := Point(8, 7);
  Editor.CommandProcessor(ecChar, 'x', nil);
  Check('11_digitou_na_linha');
  Report((Painter.Diagnostics.Count = Count) and Painter.Diagnostics[0].Edited,
    'mensagem_fica_ao_editar', '');

  Form.Width := 520;
  Check('12_janela_menor');
  Form.Width := 900;
  Check('13_janela_maior');
  Form.Width := 260;
  Check('14_sem_espaco');
  Form.Width := 900;

  Editor.SelectAll;
  Check('15_selecionado');
  Report(Pos('Incompatible', Editor.SelText) = 0, 'mensagem_nao_selecionavel', '');
  Editor.LogicalCaretXY := Point(1, 1);

  Painter.ShowMessages := False;
  Check('16_so_sublinhado');
  Again := Capture;
  Painter.ClearDiagnostics;
  Settle;
  WithoutMarks := Capture;
  Report(CountDifferences(Again, WithoutMarks) > 50, 'sublinhado_aparece',
    IntToStr(CountDifferences(Again, WithoutMarks)) + ' pixels');
  Again.Free;
  WithoutMarks.Free;
  Painter.ShowMessages := True;

  Editor.Lines.Text := Original;
  Editor.TopLine := 1;
  Painter.ClearDiagnostics;
  Editor.LogicalCaretXY := Point(1, 1);
  Settle;
  Again := Capture;
  SavePng(Again, '18_limpo');
  Diff := CountDifferences(Clean, Again);
  Report(Diff = 0, '18_limpo_igual_ao_inicio', IntToStr(Diff) + ' pixels diferentes');
  Again.Free;
  Clean.Free;

  // por último, porque a margem não volta às cores iniciais
  Editor.Color := $00322F2D;
  Editor.Font.Color := $00D0D0D0;
  Mark;
  Check('19_tema_escuro');
end;

begin
  Folder := IncludeTrailingPathDelimiter(ParamStr(1));
  Application.Initialize;
  Form := TForm.CreateNew(nil);
  Form.SetBounds(60, 60, 900, 420);
  Form.ShowInTaskBar := stNever;
  Form.FormStyle := fsStayOnTop;
  Editor := TSynEdit.Create(Form);
  Editor.Parent := Form;
  Editor.Align := alClient;
  Editor.Highlighter := TSynPasSyn.Create(Form);
  Editor.Options := Editor.Options + [eoHideRightMargin] - [eoSmartTabs];
  Editor.Font.Name := 'Consolas';
  Editor.Font.Size := 11;
  ShowWindow(Form.Handle, SW_SHOWNOACTIVATE);
  Form.Visible := True;
  try
    Run;
  except
    on E: Exception do
      Report(False, 'excecao', E.ClassName + ': ' + E.Message);
  end;
  Form.Free; // também prova que destruir o editor não quebra
  WriteLn('falhas: ', Failures);
  Halt(Ord(Failures > 0));
end.
