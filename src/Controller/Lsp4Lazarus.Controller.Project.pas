unit Lsp4Lazarus.Controller.Project;

{ Descobre com qual compilador e quais opções um arquivo é compilado. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LazFileUtils, LazIDEIntf, ProjectIntf, PackageIntf,
  CompOptsIntf, MacroIntf, CompilerOptions;

{ False se o arquivo não deve ser verificado }
function GetCheckOptions(const AFileName: string; out ACompiler: string;
  AOptions: TStrings): Boolean;
{ Valor de uma macro da IDE, como $(LazarusDir) }
function IDEMacroValue(const AMacro: string): string;

implementation

function IDEMacroValue(const AMacro: string): string;
begin
  Result := '$(' + AMacro + ')';
  if (IDEMacros = nil) or not IDEMacros.SubstituteMacros(Result) then
    Result := '';
end;

function IsCompilable(const AFileName: string): Boolean;
begin
  case LowerCase(ExtractFileExt(AFileName)) of
    '.pas', '.pp', '.p', '.lpr', '.dpr': Result := True;
  else
    Result := False;
  end;
end;

{ Fontes do Lazarus e do FPC: são só consultadas, e não compilam sozinhas }
function IsLibrarySource(const AFileName: string): Boolean;

  function Inside(const AMacro: string): Boolean;
  var
    Folder: string;
  begin
    Folder := IDEMacroValue(AMacro);
    Result := (Folder <> '') and FileIsInPath(AFileName, Folder);
  end;

begin
  Result := Inside('LazarusDir') or Inside('FPCSrcDir');
end;

{ O projeto aberto tem preferência; depois, o primeiro pacote }
function OptionsOfOwners(AOwners: TFPList): TLazCompilerOptions;
var
  Owner: TObject;
  i: Integer;
begin
  Result := nil;
  if AOwners = nil then
    Exit;
  for i := 0 to AOwners.Count - 1 do
  begin
    Owner := TObject(AOwners[i]);
    if (Owner is TLazProject) and (Owner = LazarusIDE.ActiveProject) then
      Exit(TLazProject(Owner).LazCompilerOptions);
    if (Owner is TIDEPackage) and (Result = nil) then
      Result := TIDEPackage(Owner).LazCompilerOptions;
  end;
end;

function FindCompilerOptions(const AFileName: string): TLazCompilerOptions;
var
  Owners: TFPList;
begin
  Owners := PackageEditingInterface.GetOwnersOfUnit(AFileName);
  try
    Result := OptionsOfOwners(Owners);
  finally
    Owners.Free;
  end;
  if Result <> nil then
    Exit;
  // não está listado em nenhum: vale o dono da pasta onde ele fica
  Owners := PackageEditingInterface.GetPossibleOwnersOfUnit(AFileName,
    [piosfIncludeSourceDirectories]);
  try
    Result := OptionsOfOwners(Owners);
  finally
    Owners.Free;
  end;
  if (Result = nil) and (LazarusIDE.ActiveProject <> nil) then
    Result := LazarusIDE.ActiveProject.LazCompilerOptions;
end;

function GetCheckOptions(const AFileName: string; out ACompiler: string;
  AOptions: TStrings): Boolean;
var
  Options: TLazCompilerOptions;
  Params: TStrings;
begin
  Result := False;
  AOptions.Clear;
  ACompiler := '';
  // arquivo novo, ainda sem pasta: não há onde procurar as outras units
  if not FilenameIsAbsolute(AFileName) or not IsCompilable(AFileName)
    or IsLibrarySource(AFileName) then
    Exit;
  Options := FindCompilerOptions(AFileName);
  if not (Options is TBaseCompilerOptions) then
    Exit;
  ACompiler := LazarusIDE.GetFPCompilerFilename;
  if not FileExistsUTF8(ACompiler) then
    Exit;
  Params := TBaseCompilerOptions(Options).MakeCompilerParams(
    [ccloAbsolutePaths, ccloNoLinkerOpts, ccloDoNotAppendOutFileOption]);
  try
    AOptions.Assign(Params);
  finally
    Params.Free;
  end;
  Result := True;
end;

end.
