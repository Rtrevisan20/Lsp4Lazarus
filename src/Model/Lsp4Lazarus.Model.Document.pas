unit Lsp4Lazarus.Model.Document;

{ Os arquivos enviados ao servidor e o último resultado de cada um. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl, LazFileUtils,
  Lsp4Lazarus.Model.Diagnostic, Lsp4Lazarus.Model.Protocol;

type
  { TLspDocument }

  TLspDocument = class
  public
    FileName: string;
    Uri: string;
    Opened: Boolean;       // o servidor já conhece o arquivo
    Version: Integer;      // última versão enviada
    Stamp: Int64;          // estado do texto do editor nessa versão
    Diagnostics: TLspDiagnosticList;
    constructor Create(const AFileName: string);
    destructor Destroy; override;
  end;

  TLspDocumentItems = specialize TFPGObjectList<TLspDocument>;

  { TLspDocuments }

  TLspDocuments = class
  private
    FItems: TLspDocumentItems;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TLspDocument;
  public
    constructor Create;
    destructor Destroy; override;
    function Find(const AFileName: string): TLspDocument;
    function FindUri(const AUri: string): TLspDocument;
    function FindOrAdd(const AFileName: string): TLspDocument;
    procedure Delete(AIndex: Integer);
    { O servidor foi reiniciado: não conhece mais nenhum arquivo }
    procedure ServerLost;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TLspDocument read GetItem; default;
  end;

implementation

constructor TLspDocument.Create(const AFileName: string);
begin
  inherited Create;
  FileName := AFileName;
  Uri := FileNameToUri(AFileName);
  Diagnostics := TLspDiagnosticList.Create;
end;

destructor TLspDocument.Destroy;
begin
  Diagnostics.Free;
  inherited Destroy;
end;

constructor TLspDocuments.Create;
begin
  inherited Create;
  FItems := TLspDocumentItems.Create(True);
end;

destructor TLspDocuments.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TLspDocuments.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TLspDocuments.GetItem(AIndex: Integer): TLspDocument;
begin
  Result := FItems[AIndex];
end;

function TLspDocuments.Find(const AFileName: string): TLspDocument;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    if CompareFilenames(FItems[i].FileName, AFileName) = 0 then
      Exit(FItems[i]);
  Result := nil;
end;

function TLspDocuments.FindUri(const AUri: string): TLspDocument;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    if FItems[i].Uri = AUri then
      Exit(FItems[i]);
  Result := nil;
end;

function TLspDocuments.FindOrAdd(const AFileName: string): TLspDocument;
begin
  Result := Find(AFileName);
  if Result = nil then
  begin
    Result := TLspDocument.Create(AFileName);
    FItems.Add(Result);
  end;
end;

procedure TLspDocuments.Delete(AIndex: Integer);
begin
  FItems.Delete(AIndex);
end;

procedure TLspDocuments.ServerLost;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    FItems[i].Opened := False;
end;

end.
