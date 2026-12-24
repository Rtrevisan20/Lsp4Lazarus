program Lsp4LazarusTests;

{$mode objfpc}{$H+}
{$apptype console}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  LazUTF8, Classes, consoletestrunner, Test.Model.Diagnostic,
  Test.Model.Protocol, Test.Model.ServerProcess;

var
  Runner: TTestRunner;
begin
  Runner := TTestRunner.Create(nil);
  Runner.Initialize;
  Runner.Run;
  Runner.Free;
end.
