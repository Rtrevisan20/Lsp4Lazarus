{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit Lsp4Lazarus;

{$warn 5023 off : no warning about unused units}
interface

uses
  Lsp4Lazarus.Reg, Lsp4Lazarus.Model.Diagnostic, 
  Lsp4Lazarus.View.EditorPainter, Lsp4Lazarus.Controller.Main, 
  Lsp4Lazarus.Model.Protocol, Lsp4Lazarus.Model.ServerProcess, 
  Lsp4Lazarus.Model.Settings, Lsp4Lazarus.Model.Document, 
  Lsp4Lazarus.View.ErrorList, Lsp4Lazarus.View.OptionsFrame, 
  Lsp4Lazarus.View.Hint, Lsp4Lazarus.Controller.Project, 
  Lsp4Lazarus.Model.Strings, LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('Lsp4Lazarus.Reg', @Lsp4Lazarus.Reg.Register);
end;

initialization
  RegisterPackage('Lsp4Lazarus', @Register);
end.
