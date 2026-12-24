unit Lsp4Lazarus.View.OptionsFrame;

{ Página em Ferramentas -> Opções -> Ambiente -> Lsp4Lazarus. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin, EditBtn,
  IDEOptionsIntf, IDEOptEditorIntf, Lsp4Lazarus.Model.Settings;

type
  { TLspOptionsFrame }

  TLspOptionsFrame = class(TAbstractIDEOptionsEditor)
    chkEnabled: TCheckBox;
    chkMessages: TCheckBox;
    cmbLevel: TComboBox;
    edtServer: TFileNameEdit;
    lblDelay: TLabel;
    lblLevel: TLabel;
    lblServer: TLabel;
    lblServerHint: TLabel;
    spnDelay: TSpinEdit;
  public
    function GetTitle: String; override;
    procedure Setup(ADialog: TAbstractOptionsEditorDialog); override;
    procedure ReadSettings(AOptions: TAbstractIDEOptions); override;
    procedure WriteSettings(AOptions: TAbstractIDEOptions); override;
    class function SupportedOptionsClass: TAbstractIDEOptionsClass; override;
  end;

var
  { Preenchidos pelo Controller }
  LspOptionsSettings: TLspSettings = nil;
  LspOptionsChanged: TNotifyEvent = nil;

implementation

{$R *.lfm}

resourcestring
  rsEnabled = 'Mostrar os erros enquanto digito';
  rsMessages = 'Mostrar a mensagem no fim da linha';
  rsLevel = 'Mostrar:';
  rsLevelErrors = 'Só erros';
  rsLevelWarnings = 'Erros e avisos';
  rsLevelAll = 'Tudo, inclusive notas e dicas';
  rsDelay = 'Pausa sem digitar antes de verificar (milissegundos):';
  rsServer = 'Caminho do servidor (pasls):';
  rsServerHint = 'Em branco: usa o pasls da pasta do pacote.';

function TLspOptionsFrame.GetTitle: String;
begin
  Result := 'Lsp4Lazarus';
end;

procedure TLspOptionsFrame.Setup(ADialog: TAbstractOptionsEditorDialog);
begin
  chkEnabled.Caption := rsEnabled;
  chkMessages.Caption := rsMessages;
  lblLevel.Caption := rsLevel;
  cmbLevel.Items.Clear;
  cmbLevel.Items.Add(rsLevelErrors);
  cmbLevel.Items.Add(rsLevelWarnings);
  cmbLevel.Items.Add(rsLevelAll);
  lblDelay.Caption := rsDelay;
  spnDelay.MinValue := LspMinDelay;
  spnDelay.MaxValue := LspMaxDelay;
  lblServer.Caption := rsServer;
  lblServerHint.Caption := rsServerHint;
end;

procedure TLspOptionsFrame.ReadSettings(AOptions: TAbstractIDEOptions);
begin
  if LspOptionsSettings = nil then
    Exit;
  chkEnabled.Checked := LspOptionsSettings.Enabled;
  chkMessages.Checked := LspOptionsSettings.ShowMessages;
  cmbLevel.ItemIndex := Ord(LspOptionsSettings.ShowLevel);
  spnDelay.Value := LspOptionsSettings.Delay;
  edtServer.FileName := LspOptionsSettings.ServerPath;
end;

procedure TLspOptionsFrame.WriteSettings(AOptions: TAbstractIDEOptions);
begin
  if LspOptionsSettings = nil then
    Exit;
  LspOptionsSettings.Enabled := chkEnabled.Checked;
  LspOptionsSettings.ShowMessages := chkMessages.Checked;
  if cmbLevel.ItemIndex >= 0 then
    LspOptionsSettings.ShowLevel := TLspShowLevel(cmbLevel.ItemIndex);
  LspOptionsSettings.Delay := spnDelay.Value;
  LspOptionsSettings.ServerPath := Trim(edtServer.FileName);
  if Assigned(LspOptionsChanged) then
    LspOptionsChanged(Self);
end;

class function TLspOptionsFrame.SupportedOptionsClass: TAbstractIDEOptionsClass;
begin
  Result := IDEEditorGroups.GetByIndex(GroupEnvironment)^.GroupClass;
end;

end.
