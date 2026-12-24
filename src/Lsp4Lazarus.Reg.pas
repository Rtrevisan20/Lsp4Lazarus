unit Lsp4Lazarus.Reg;

{ Registro do pacote na IDE do Lazarus. }

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Lsp4Lazarus.Controller.Main;

procedure Register;
begin
  if LspMainController = nil then
    LspMainController := TLspMainController.Create;
  LspMainController.RegisterInIDE;
end;

end.
