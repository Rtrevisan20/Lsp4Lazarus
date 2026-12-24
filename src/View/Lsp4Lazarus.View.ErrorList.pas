unit Lsp4Lazarus.View.ErrorList;

{ Janela com a lista de erros dos arquivos abertos. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, ComCtrls, ExtCtrls,
  Lsp4Lazarus.Model.Diagnostic, Lsp4Lazarus.Model.Document;

const
  LspErrorListName = 'Lsp4LazarusErrorList';

type
  TLspJumpEvent = procedure(const AFileName: string; ALine, AColumn: Integer) of object;

  { TLspErrorListForm }

  TLspErrorListForm = class(TForm)
    lvErrors: TListView;
    pnlStatus: TPanel;
    procedure lvErrorsDblClick(Sender: TObject);
    procedure lvErrorsKeyPress(Sender: TObject; var Key: Char);
  private
    FOnJump: TLspJumpEvent;
    procedure JumpToSelected;
  public
    constructor Create(TheOwner: TComponent); override;
    procedure ShowDocuments(ADocuments: TLspDocuments; const AStatus: string);
    property OnJump: TLspJumpEvent read FOnJump write FOnJump;
  end;

var
  LspErrorListForm: TLspErrorListForm = nil;

implementation

{$R *.lfm}

resourcestring
  rsCaption = 'Erros do código (Lsp4Lazarus)';
  rsKind = 'Tipo';
  rsFile = 'Arquivo';
  rsLine = 'Linha';
  rsMessage = 'Mensagem';
  rsError = 'Erro';
  rsWarning = 'Aviso';
  rsNote = 'Nota';
  rsHint = 'Dica';

function SeverityName(ASeverity: TLspSeverity): string;
begin
  case ASeverity of
    lsError: Result := rsError;
    lsWarning: Result := rsWarning;
    lsInformation: Result := rsNote;
  else
    Result := rsHint;
  end;
end;

constructor TLspErrorListForm.Create(TheOwner: TComponent);
begin
  inherited Create(TheOwner);
  Caption := rsCaption;
  lvErrors.Columns[0].Caption := rsKind;
  lvErrors.Columns[1].Caption := rsFile;
  lvErrors.Columns[2].Caption := rsLine;
  lvErrors.Columns[3].Caption := rsMessage;
end;

procedure TLspErrorListForm.ShowDocuments(ADocuments: TLspDocuments;
  const AStatus: string);
var
  i, k: Integer;
  Document: TLspDocument;
  D: TLspDiagnostic;
  Item: TListItem;
begin
  pnlStatus.Caption := AStatus;
  lvErrors.BeginUpdate;
  try
    lvErrors.Items.Clear;
    for i := 0 to ADocuments.Count - 1 do
    begin
      Document := ADocuments[i];
      for k := 0 to Document.Diagnostics.Count - 1 do
      begin
        D := Document.Diagnostics[k];
        Item := lvErrors.Items.Add;
        Item.Caption := SeverityName(D.Severity);
        Item.SubItems.Add(ExtractFileName(Document.FileName));
        Item.SubItems.Add(IntToStr(D.Line));
        Item.SubItems.Add(D.Message);
        // guardados no próprio item: a lista de documentos pode mudar
        Item.SubItems.Add(Document.FileName);
        Item.SubItems.Add(IntToStr(D.Column));
      end;
    end;
  finally
    lvErrors.EndUpdate;
  end;
end;

procedure TLspErrorListForm.JumpToSelected;
var
  Item: TListItem;
begin
  Item := lvErrors.Selected;
  if (Item <> nil) and Assigned(FOnJump) then
    FOnJump(Item.SubItems[3], StrToIntDef(Item.SubItems[1], 1),
      StrToIntDef(Item.SubItems[4], 1));
end;

procedure TLspErrorListForm.lvErrorsDblClick(Sender: TObject);
begin
  JumpToSelected;
end;

procedure TLspErrorListForm.lvErrorsKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    Key := #0;
    JumpToSelected;
  end;
end;

end.
