unit uMain;

{$mode objfpc}{$H+}
{$codepage utf8}
{ Conversões UTF-8 <-> string são intencionais neste projeto. }
{$warn 4104 off}
{$warn 4105 off}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, LCLIntf, LCLType, FileUtil, uNFe, uDANFE;

type
  TFormMain = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FNota: TNFeData;
    FUltimoPDF: string;
    FUltimoXML: string;

    FPanelTop: TPanel;
    FBtnSelecionar: TButton;
    FBtnGerar: TButton;
    FBtnAbrir: TButton;
    FChkAbrir: TCheckBox;
    FLblArquivo: TLabel;
    FMemo: TMemo;
    FStatus: TStatusBar;

    procedure MontarInterface;
    procedure AjustarBotoes;
    procedure LimparNota;
    procedure Log(const S: string);
    procedure CarregarArquivo(const AFileName: string);
    procedure GerarPDF(const AFileName: string);
    procedure MostrarResumo;
    function NomePDFPadrao(const AXML: string): string;

    procedure BtnSelecionarClick(Sender: TObject);
    procedure BtnGerarClick(Sender: TObject);
    procedure BtnAbrirClick(Sender: TObject);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of String);
  public
  end;

var
  FormMain: TFormMain;

implementation

{$R *.lfm}

procedure TFormMain.FormCreate(Sender: TObject);
begin
  MontarInterface;
  if (ParamCount >= 1) and FileExists(ParamStr(1)) then
    CarregarArquivo(ParamStr(1));
end;

procedure TFormMain.FormDestroy(Sender: TObject);
begin
  FNota.Free;
end;

procedure TFormMain.MontarInterface;
begin
  Caption := 'NF-e XML para PDF';
  Width := 940;
  Height := 640;
  Position := poScreenCenter;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  AllowDropFiles := True;
  OnDropFiles := @FormDropFiles;

  FPanelTop := TPanel.Create(Self);
  FPanelTop.Parent := Self;
  FPanelTop.Align := alTop;
  FPanelTop.Height := 92;
  FPanelTop.BevelOuter := bvNone;
  FPanelTop.Color := $00F5F5F5;
  FPanelTop.ParentBackground := False;

  FBtnSelecionar := TButton.Create(Self);
  FBtnSelecionar.Parent := FPanelTop;
  FBtnSelecionar.Left := 18;
  FBtnSelecionar.Top := 16;
  FBtnSelecionar.Width := 262;
  FBtnSelecionar.Height := 38;
  FBtnSelecionar.Caption := 'Selecionar XML da NF-e...';
  FBtnSelecionar.Font.Size := 10;
  FBtnSelecionar.OnClick := @BtnSelecionarClick;

  FBtnGerar := TButton.Create(Self);
  FBtnGerar.Parent := FPanelTop;
  FBtnGerar.Left := 290;
  FBtnGerar.Top := 16;
  FBtnGerar.Width := 150;
  FBtnGerar.Height := 38;
  FBtnGerar.Caption := 'Gerar PDF';
  FBtnGerar.Enabled := False;
  FBtnGerar.OnClick := @BtnGerarClick;

  FBtnAbrir := TButton.Create(Self);
  FBtnAbrir.Parent := FPanelTop;
  FBtnAbrir.Left := 450;
  FBtnAbrir.Top := 16;
  FBtnAbrir.Width := 150;
  FBtnAbrir.Height := 38;
  FBtnAbrir.Caption := 'Abrir PDF';
  FBtnAbrir.Enabled := False;
  FBtnAbrir.OnClick := @BtnAbrirClick;

  FChkAbrir := TCheckBox.Create(Self);
  FChkAbrir.Parent := FPanelTop;
  FChkAbrir.Left := 620;
  FChkAbrir.Top := 26;
  FChkAbrir.Width := 230;
  FChkAbrir.Caption := 'Abrir o PDF depois de gerar';
  FChkAbrir.Checked := True;

  FLblArquivo := TLabel.Create(Self);
  FLblArquivo.Parent := FPanelTop;
  FLblArquivo.Left := 20;
  FLblArquivo.Top := 64;
  FLblArquivo.AutoSize := False;
  FLblArquivo.Width := 880;
  FLblArquivo.Height := 20;
  FLblArquivo.Font.Color := clGray;
  FLblArquivo.Caption := 'Nenhum arquivo selecionado. Use o botão acima ou arraste o XML para esta janela.';

  FMemo := TMemo.Create(Self);
  FMemo.Parent := Self;
  FMemo.Align := alClient;
  FMemo.BorderSpacing.Left := 12;
  FMemo.BorderSpacing.Right := 12;
  FMemo.BorderSpacing.Top := 8;
  FMemo.BorderSpacing.Bottom := 4;
  FMemo.ScrollBars := ssAutoVertical;
  FMemo.WordWrap := True;
  FMemo.ReadOnly := True;
  FMemo.Font.Name := 'Consolas';
  FMemo.Font.Size := 9;
  FMemo.Color := clWhite;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;
  FStatus.SimpleText := 'Pronto.';

  AjustarBotoes;
end;

procedure TFormMain.AjustarBotoes;
begin
  FBtnGerar.Enabled := FNota <> nil;
  FBtnAbrir.Enabled := (FUltimoPDF <> '') and FileExists(FUltimoPDF);
end;

procedure TFormMain.LimparNota;
begin
  FreeAndNil(FNota);
  FUltimoPDF := '';
  AjustarBotoes;
end;

procedure TFormMain.Log(const S: string);
begin
  FMemo.Lines.Add(S);
  FMemo.SelStart := Length(FMemo.Text);
  FMemo.SelLength := 0;
end;

function TFormMain.NomePDFPadrao(const AXML: string): string;
begin
  Result := ChangeFileExt(AXML, '.pdf');
end;

procedure TFormMain.MostrarResumo;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Add('NOTA FISCAL ELETRÔNICA');
    L.Add('------------------------------------------------------------');
    L.Add('Chave de acesso.....: ' + FormatarChave(FNota.Chave));
    L.Add('Número / série......: ' + string(FNota.Numero) + ' / ' + string(FNota.Serie) +
      '     Modelo: ' + string(FNota.Modelo));
    L.Add('Emissão.............: ' + string(FNota.Emissao));
    L.Add('Natureza da operação: ' + string(FNota.NatOp));
    L.Add('Tipo / ambiente.....: ' + DescricaoTipoNF(FNota.TipoNF) + '  ·  ' +
      string(FNota.Ambiente));
    L.Add('Protocolo...........: ' + string(FNota.Protocolo) + '  ' +
      string(FNota.ProtocoloData));
    L.Add('');
    L.Add('Emitente............: ' + string(FNota.EmitNome));
    L.Add('CNPJ................: ' + string(FNota.EmitCNPJ));
    L.Add('Destinatário........: ' + string(FNota.DestNome));
    L.Add('CPF/CNPJ............: ' + string(FNota.DestDoc));
    L.Add('');
    L.Add('Itens...............: ' + IntToStr(FNota.ItemCount));
    for I := 0 to FNota.ItemCount - 1 do
      L.Add('  ' + IntToStr(I + 1) + '. ' + string(FNota.Itens[I].Descricao) + '  (' +
        FormatarQtd(FNota.Itens[I].Quantidade) + ' ' + string(FNota.Itens[I].Unidade) +
        ' x ' + FormatarMoeda(FNota.Itens[I].ValorUnitario) + ')');
    L.Add('');
    L.Add('Valor dos produtos..: ' + FormatarMoeda(FNota.TotProd));
    L.Add('Frete / desconto....: ' + FormatarMoeda(FNota.TotFrete) + ' / ' +
      FormatarMoeda(FNota.TotDesc));
    L.Add('VALOR TOTAL DA NOTA.: ' + FormatarMoeda(FNota.TotNF));
    L.Add('');
    FMemo.Lines.Assign(L);
  finally
    L.Free;
  end;
end;

procedure TFormMain.CarregarArquivo(const AFileName: string);
var
  Nota: TNFeData;
begin
  Screen.Cursor := crHourGlass;
  try
    try
      Nota := NFeCarregar(AFileName);
    except
      on E: Exception do
      begin
        FStatus.SimpleText := 'Falha ao ler o XML.';
        MessageDlg('Não foi possível ler a nota fiscal',
          E.Message + LineEnding + LineEnding + AFileName, mtError, [mbOK], 0);
        Exit;
      end;
    end;

    FreeAndNil(FNota);
    FNota := Nota;
    FUltimoXML := AFileName;
    FUltimoPDF := '';
    FLblArquivo.Font.Color := clBlack;
    FLblArquivo.Caption := AFileName;
    MostrarResumo;
    Log('');
    AjustarBotoes;
    FStatus.SimpleText := 'NF-e lida com sucesso. Gerando o PDF...';
    GerarPDF(NomePDFPadrao(AFileName));
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TFormMain.GerarPDF(const AFileName: string);
var
  Destino: string;
  Dlg: TSaveDialog;
  Feito: Boolean;
begin
  if FNota = nil then
    Exit;
  Destino := AFileName;
  Feito := False;
  Screen.Cursor := crHourGlass;
  try
    while not Feito do
    begin
      try
        GerarDANFE(FNota, Destino);
        Feito := True;
      except
        on E: Exception do
        begin
          FStatus.SimpleText := 'Falha ao gerar o PDF.';
          if MessageDlg('Não foi possível gerar o PDF',
            E.Message + LineEnding + LineEnding +
            'Deseja escolher outro local para salvar o arquivo?',
            mtError, [mbYes, mbNo], 0) <> mrYes then
            Exit;
          Dlg := TSaveDialog.Create(Self);
          try
            Dlg.Title := 'Salvar o PDF da NF-e';
            Dlg.Filter := 'Arquivo PDF (*.pdf)|*.pdf';
            Dlg.DefaultExt := 'pdf';
            Dlg.FileName := ExtractFileName(Destino);
            Dlg.InitialDir := ExtractFileDir(Destino);
            if not Dlg.Execute then
              Exit;
            Destino := Dlg.FileName;
          finally
            Dlg.Free;
          end;
        end;
      end;
    end;

    FUltimoPDF := Destino;
    Log('');
    Log('PDF gerado com sucesso:');
    Log('  ' + Destino);
    FStatus.SimpleText := 'PDF gerado: ' + Destino;
    AjustarBotoes;
    if FChkAbrir.Checked then
      OpenDocument(Destino);
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TFormMain.BtnSelecionarClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  Dlg := TOpenDialog.Create(Self);
  try
    Dlg.Title := 'Selecione o XML da NF-e';
    Dlg.Filter := 'Arquivos XML (*.xml)|*.xml|Todos os arquivos (*.*)|*.*';
    if FUltimoXML <> '' then
      Dlg.InitialDir := ExtractFileDir(FUltimoXML);
    if Dlg.Execute then
      CarregarArquivo(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

procedure TFormMain.BtnGerarClick(Sender: TObject);
begin
  if FNota = nil then
    Exit;
  GerarPDF(NomePDFPadrao(FUltimoXML));
end;

procedure TFormMain.BtnAbrirClick(Sender: TObject);
begin
  if (FUltimoPDF <> '') and FileExists(FUltimoPDF) then
    OpenDocument(FUltimoPDF);
end;

procedure TFormMain.FormDropFiles(Sender: TObject; const FileNames: array of String);
begin
  if Length(FileNames) > 0 then
    CarregarArquivo(FileNames[0]);
end;

end.
