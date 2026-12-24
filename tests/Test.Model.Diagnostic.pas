unit Test.Model.Diagnostic;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Lsp4Lazarus.Model.Diagnostic;

type
  TTestDiagnostic = class(TTestCase)
  private
    FText: TStringList;
    FList: TLspDiagnosticList;
    function GetLine(ALine: Integer): string;
    procedure AddAt(ALine: Integer);
    procedure CheckToken(const AText: string; AColumn: Integer; const AExpected: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TokenBounds;
    procedure EditedLineKeepsMessage;
    procedure EditedLineStillShifts;
    procedure NeighbourLineKeepsError;
    procedure InsertAboveShifts;
    procedure InsertDirectlyAboveShifts;
    procedure EnterAtEndOfLineKeeps;
    procedure DeleteAboveShifts;
    procedure DeleteTheLineRemoves;
    procedure ReplaceAllTextRemoves;
    procedure MessageCountsAndPriority;
  end;

implementation

function TTestDiagnostic.GetLine(ALine: Integer): string;
begin
  if (ALine < 1) or (ALine > FText.Count) then
    Result := ''
  else
    Result := FText[ALine - 1];
end;

procedure TTestDiagnostic.AddAt(ALine: Integer);
begin
  FList.Add(ALine, 1, 0, lsError, 'erro', GetLine(ALine));
end;

procedure TTestDiagnostic.CheckToken(const AText: string; AColumn: Integer;
  const AExpected: string);
var
  S, E: Integer;
begin
  GetTokenBounds(AText, AColumn, S, E);
  AssertEquals(AText + ' @' + IntToStr(AColumn), AExpected, Copy(AText, S, E - S));
end;

procedure TTestDiagnostic.SetUp;
begin
  FText := TStringList.Create;
  FText.CommaText := 'a1,b2,c3,d4,e5';
  FList := TLspDiagnosticList.Create;
end;

procedure TTestDiagnostic.TearDown;
begin
  FList.Free;
  FText.Free;
end;

procedure TTestDiagnostic.TokenBounds;
begin
  CheckToken('  i := ''abc'';', 8, '''abc''');
  CheckToken('  i := ''a b'';', 10, '''a b''');
  CheckToken('  Foo;', 3, 'Foo');
  CheckToken('  Foo;', 5, 'Foo');
  CheckToken('  L.Add(1);', 10, '1');   // o FPC aponta para depois do "1"
  CheckToken('  Foo', 6, 'Foo');        // depois do fim da linha
  CheckToken('  Foo', 99, 'Foo');
  CheckToken('x := (', 6, '(');
  CheckToken('', 1, '');
end;

procedure TTestDiagnostic.EditedLineKeepsMessage;
begin
  AddAt(3);
  FText[2] := 'c3x';
  AssertTrue(FList.LinesChanged(3, 0, @GetLine));
  // a mensagem fica até a próxima verificação, sem o sublinhado
  AssertEquals(1, FList.Count);
  AssertTrue(FList[0].Edited);
  FText[2] := FList[0].CheckedText;
  FList.LinesChanged(3, 0, @GetLine);
  AssertFalse('desfeito', FList[0].Edited);
end;

procedure TTestDiagnostic.EditedLineStillShifts;
begin
  AddAt(3);
  FText[2] := 'c3x';
  FList.LinesChanged(3, 0, @GetLine);
  FText.Insert(0, 'nova');
  FList.LinesChanged(1, 1, @GetLine);
  AssertEquals(4, FList[0].Line);
  AssertTrue(FList[0].Edited);
end;

procedure TTestDiagnostic.NeighbourLineKeepsError;
begin
  // o SynEdit avisa um intervalo maior que a linha editada
  AddAt(4);
  FText[2] := 'c3x';
  AssertFalse(FList.LinesChanged(3, 0, @GetLine));
  AssertEquals(4, FList[0].Line);
end;

procedure TTestDiagnostic.InsertAboveShifts;
begin
  AddAt(4);
  FText.Insert(1, 'nova');
  FList.LinesChanged(2, 1, @GetLine);
  AssertEquals(5, FList[0].Line);
end;

procedure TTestDiagnostic.InsertDirectlyAboveShifts;
begin
  AddAt(3);
  FText.Insert(2, '');
  FList.LinesChanged(3, 1, @GetLine);
  AssertEquals(1, FList.Count);
  AssertEquals(4, FList[0].Line);
end;

procedure TTestDiagnostic.EnterAtEndOfLineKeeps;
begin
  AddAt(3);
  FText.Insert(3, '');
  FList.LinesChanged(3, 1, @GetLine);
  AssertEquals(1, FList.Count);
  AssertEquals(3, FList[0].Line);
end;

procedure TTestDiagnostic.DeleteAboveShifts;
begin
  AddAt(5);
  FText.Delete(1);
  FList.LinesChanged(2, -1, @GetLine);
  AssertEquals(4, FList[0].Line);
end;

procedure TTestDiagnostic.DeleteTheLineRemoves;
begin
  AddAt(3);
  FText.Delete(2);
  FList.LinesChanged(3, -1, @GetLine);
  AssertEquals(0, FList.Count);
end;

procedure TTestDiagnostic.ReplaceAllTextRemoves;
begin
  AddAt(2);
  AddAt(5);
  FText.CommaText := 'x,y';
  FList.LinesChanged(1, -3, @GetLine);
  AssertEquals(0, FList.Count);
end;

procedure TTestDiagnostic.MessageCountsAndPriority;
var
  Severity: TLspSeverity;
begin
  FList.Add(1, 5, 6, lsHint, 'dica', 'abcdefghi');
  FList.Add(1, 7, 8, lsError, 'segundo', 'abcdefghi');
  FList.Add(1, 2, 3, lsError, 'primeiro', 'abcdefghi');
  AssertEquals('primeiro (+2)', FList.MessageOfLine(1, Severity));
  AssertTrue(Severity = lsError);
  AssertEquals('', FList.MessageOfLine(2, Severity));
end;

initialization
  RegisterTest(TTestDiagnostic);

end.
