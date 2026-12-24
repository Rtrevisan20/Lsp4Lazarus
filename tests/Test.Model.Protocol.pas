unit Test.Model.Protocol;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, fpjson, jsonparser,
  Lsp4Lazarus.Model.Diagnostic, Lsp4Lazarus.Model.Protocol,
  Lsp4Lazarus.Model.Settings;

type
  TTestProtocol = class(TTestCase)
  published
    procedure FramerJoinsPieces;
    procedure FramerSplitsMessages;
    procedure FramerCountsBytes;
    procedure Uri;
    procedure UTF16Columns;
    procedure TextSurvivesJson;
    procedure ReadsDiagnostics;
    procedure ReadsResponses;
    procedure IgnoresGarbage;
  end;

  TTestSettings = class(TTestCase)
  published
    procedure SaveAndLoad;
    procedure BrokenFileKeepsDefaults;
    procedure Levels;
  end;

implementation

procedure TTestProtocol.FramerJoinsPieces;
var
  F: TLspFramer;
  All, M: string;
  i: Integer;
begin
  F := TLspFramer.Create;
  All := 'Content-Type: x'#13#10 + LspFrame('{"a":1}');
  for i := 1 to Length(All) - 1 do
  begin
    F.Feed(All[i]);
    AssertFalse(F.Next(M));
  end;
  F.Feed(All[Length(All)]);
  AssertTrue(F.Next(M));
  AssertEquals('{"a":1}', M);
  AssertFalse(F.Next(M));
  F.Free;
end;

procedure TTestProtocol.FramerSplitsMessages;
var
  F: TLspFramer;
  M: string;
begin
  F := TLspFramer.Create;
  F.Feed(LspFrame('{}') + LspFrame('[1]') + 'Content-Le');
  AssertTrue(F.Next(M));
  AssertEquals('{}', M);
  AssertTrue(F.Next(M));
  AssertEquals('[1]', M);
  AssertFalse(F.Next(M));
  F.Free;
end;

procedure TTestProtocol.FramerCountsBytes;
var
  F: TLspFramer;
  M: string;
begin
  F := TLspFramer.Create;
  F.Feed(LspFrame('"não"') + LspFrame('2'));
  AssertTrue(F.Next(M));
  AssertEquals('"não"', M);
  AssertTrue(F.Next(M));
  AssertEquals('2', M);
  F.Free;
end;

procedure TTestProtocol.Uri;
begin
  AssertEquals('file:///D:/a%20b/c%C3%B3d%23.pas', FileNameToUri('D:\a b\cód#.pas'));
  AssertEquals('file:///home/x.pas', FileNameToUri('/home/x.pas'));
end;

procedure TTestProtocol.UTF16Columns;
begin
  AssertEquals(1, UTF16ToByteColumn('abc', 0));
  AssertEquals(3, UTF16ToByteColumn('abc', 2));
  AssertEquals('depois do acento', 4, UTF16ToByteColumn('ção', 2) - 1);
  AssertEquals('emoji ocupa duas posições', 5, UTF16ToByteColumn(#$F0#$9F#$98#$80'x', 2));
  AssertEquals('depois do fim', 6, UTF16ToByteColumn('abc', 5));
end;

procedure TTestProtocol.TextSurvivesJson;
const
  Text = 'a := ''ç"\'';'#13#10#9'b'#1'c';
var
  Data: TJSONData;
begin
  Data := GetJSON(BuildDidOpen('file:///x.pas', Text, 3));
  AssertEquals(Text, Data.FindPath('params.textDocument.text').AsString);
  AssertEquals(3, Data.FindPath('params.textDocument.version').AsInteger);
  Data.Free;
end;

procedure TTestProtocol.ReadsDiagnostics;
var
  D: TLspPublishedDiagnostics;
begin
  AssertTrue(ParseMessage('{"jsonrpc":"2.0","method":"textDocument/publishDiagnostics",'
    + '"params":{"uri":"file:///a.pas","version":7,"diagnostics":[{"range":{"start":'
    + '{"line":4,"character":2},"end":{"line":4,"character":5}},"severity":2,'
    + '"message":"oi"},{"range":{"start":{"line":1,"character":0},"end":{"line":2,'
    + '"character":0}},"message":"x"}]}}', D) = lmkDiagnostics);
  AssertEquals('file:///a.pas', D.Uri);
  AssertEquals(7, D.Version);
  AssertEquals(2, Length(D.Items));
  AssertEquals(4, D.Items[0].Line);
  AssertEquals(5, D.Items[0].EndChar);
  AssertTrue(D.Items[0].Severity = lsWarning);
  AssertEquals('oi', D.Items[0].Message);
  AssertEquals(-1, D.Items[1].EndChar);
  AssertTrue(D.Items[1].Severity = lsError);
end;

procedure TTestProtocol.ReadsResponses;
var
  D: TLspPublishedDiagnostics;
begin
  AssertTrue(ParseMessage('{"id":1,"result":{}}', D) = lmkInitialized);
  AssertTrue(ParseMessage('{"id":1,"error":{"code":1,"message":"m"}}', D) = lmkInitializeFailed);
  AssertTrue(ParseMessage('{"id":2,"result":null}', D) = lmkOther);
  AssertTrue(ParseMessage('{"id":1,"method":"window/x"}', D) = lmkOther);
end;

procedure TTestProtocol.IgnoresGarbage;
var
  D: TLspPublishedDiagnostics;
begin
  AssertTrue(ParseMessage('', D) = lmkOther);
  AssertTrue(ParseMessage('{"a":', D) = lmkOther);
  AssertTrue(ParseMessage('[1]', D) = lmkOther);
end;

procedure TTestSettings.SaveAndLoad;
var
  A, B: TLspSettings;
  FileName: string;
begin
  FileName := GetTempFileName('', 'lsp');
  A := TLspSettings.Create;
  B := TLspSettings.Create;
  A.Enabled := False;
  A.ShowMessages := False;
  A.ShowLevel := slAll;
  A.Delay := 700;
  A.ServerPath := 'C:\ação\pasls.exe';
  A.SaveToFile(FileName);
  B.LoadFromFile(FileName);
  AssertFalse(B.Enabled);
  AssertFalse(B.ShowMessages);
  AssertTrue(B.ShowLevel = slAll);
  AssertEquals(700, B.Delay);
  AssertEquals(A.ServerPath, B.ServerPath);
  A.Free;
  B.Free;
  DeleteFile(FileName);
end;

procedure TTestSettings.BrokenFileKeepsDefaults;
var
  A: TLspSettings;
  FileName: string;
begin
  FileName := GetTempFileName('', 'lsp');
  with TStringList.Create do
  begin
    Text := '{"enabled": fal';
    SaveToFile(FileName);
    Free;
  end;
  A := TLspSettings.Create;
  A.LoadFromFile(FileName);
  A.LoadFromFile('naoexiste.json');
  AssertTrue(A.Enabled);
  AssertEquals(500, A.Delay);
  A.Delay := 1;
  AssertEquals(LspMinDelay, A.Delay);
  A.Free;
  DeleteFile(FileName);
end;

procedure TTestSettings.Levels;
var
  A: TLspSettings;
begin
  A := TLspSettings.Create;
  AssertTrue(A.Shows(lsWarning));
  AssertFalse(A.Shows(lsHint));
  A.ShowLevel := slErrors;
  AssertTrue(A.Shows(lsError));
  AssertFalse(A.Shows(lsWarning));
  A.Free;
end;

initialization
  RegisterTests([TTestProtocol, TTestSettings]);

end.
