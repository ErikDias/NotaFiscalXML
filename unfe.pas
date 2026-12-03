unit uNFe;

{$mode objfpc}{$H+}
{$codepage utf8}
{ Conversões UTF-8 <-> string são intencionais neste projeto. }
{$warn 4104 off}
{$warn 4105 off}

{ Leitura e interpretação do XML da NF-e (modelo 55) e da NFC-e (modelo 65).
  Tolera XML com ou sem namespace, com raiz <nfeProc>, <NFe> ou <enviNFe>. }

interface

uses
  Classes, SysUtils, DOM, XMLRead;

type
  ENFeError = class(Exception);

  TNFeItem = record
    Codigo: UTF8String;
    Descricao: UTF8String;
    NCM: UTF8String;
    CFOP: UTF8String;
    CST: UTF8String;
    Unidade: UTF8String;
    Quantidade: Double;
    ValorUnitario: Double;
    ValorTotal: Double;
  end;

  TNFeDuplicata = record
    Numero: UTF8String;
    Vencimento: UTF8String;
    Valor: Double;
  end;

  TNFeData = class
  private
    function GetItemCount: Integer;
    function GetDuplicataCount: Integer;
  public
    Arquivo: UTF8String;

    // Identificação
    Chave: UTF8String;              // 44 dígitos
    Protocolo: UTF8String;
    ProtocoloData: UTF8String;
    Numero: UTF8String;
    Serie: UTF8String;
    Modelo: UTF8String;
    NatOp: UTF8String;
    TipoNF: UTF8String;
    Emissao: UTF8String;            // dd/mm/aaaa hh:nn
    Saida: UTF8String;
    Ambiente: UTF8String;
    Finalidade: UTF8String;
    Presenca: UTF8String;
    Versao: UTF8String;

    // Emitente
    EmitNome: UTF8String;
    EmitFantasia: UTF8String;
    EmitCNPJ: UTF8String;
    EmitIE: UTF8String;
    EmitIM: UTF8String;
    EmitCRT: UTF8String;
    EmitEndereco: UTF8String;
    EmitBairro: UTF8String;
    EmitCEP: UTF8String;
    EmitCidade: UTF8String;
    EmitUF: UTF8String;
    EmitFone: UTF8String;

    // Destinatário
    DestNome: UTF8String;
    DestDoc: UTF8String;
    DestIE: UTF8String;
    DestEmail: UTF8String;
    DestEndereco: UTF8String;
    DestBairro: UTF8String;
    DestCEP: UTF8String;
    DestCidade: UTF8String;
    DestUF: UTF8String;
    DestFone: UTF8String;

    // Totais
    TotBC: Double;
    TotICMS: Double;
    TotICMSDeson: Double;
    TotFCP: Double;
    TotBCST: Double;
    TotST: Double;
    TotFCPST: Double;
    TotProd: Double;
    TotFrete: Double;
    TotSeg: Double;
    TotDesc: Double;
    TotII: Double;
    TotIPI: Double;
    TotPIS: Double;
    TotCOFINS: Double;
    TotOutro: Double;
    TotTrib: Double;
    TotNF: Double;

    // Transporte
    FreteMod: UTF8String;
    TranspNome: UTF8String;
    TranspDoc: UTF8String;
    TranspIE: UTF8String;
    TranspEndereco: UTF8String;
    TranspCidade: UTF8String;
    TranspUF: UTF8String;
    VeicPlaca: UTF8String;
    VeicUF: UTF8String;
    VeicRNTC: UTF8String;
    PesoLiquido: Double;
    PesoBruto: Double;

    // Cobrança e pagamento
    FatNumero: UTF8String;
    FatValor: Double;
    Duplicatas: array of TNFeDuplicata;
    Pagamento: UTF8String;
    Troco: UTF8String;

    // Informações adicionais
    InfoComplementar: UTF8String;
    InfoFisco: UTF8String;

    Itens: array of TNFeItem;

    constructor Create;
    destructor Destroy; override;

    property ItemCount: Integer read GetItemCount;
    property DuplicataCount: Integer read GetDuplicataCount;
  end;

{ Lê o XML indicado e devolve os dados da nota. Lança ENFeError em caso de erro. }
function NFeCarregar(const AFileName: string): TNFeData;

{ Utilitários de formatação (padrão brasileiro). }
function SoDigitos(const S: UTF8String): UTF8String;
function FormatarDocumento(const S: UTF8String): UTF8String;
function FormatarCEP(const S: UTF8String): UTF8String;
function FormatarFone(const S: UTF8String): UTF8String;
function FormatarChave(const S: UTF8String): UTF8String;
function FormatarDataHora(const AISO: UTF8String): UTF8String;
function FormatarMoeda(const V: Double): UTF8String;
function FormatarValor(const V: Double): UTF8String;
function FormatarQtd(const V: Double): UTF8String;
function FormatarDec(const V: Double; const ADec: Integer): UTF8String;
function DescricaoFrete(const ACod: UTF8String): UTF8String;
function DescricaoTipoNF(const ACod: UTF8String): UTF8String;
function DescricaoAmbiente(const ACod: UTF8String): UTF8String;
function DescricaoFinalidade(const ACod: UTF8String): UTF8String;

implementation

var
  FmtBR: TFormatSettings;
  FmtXML: TFormatSettings;

{ ------------------------------------------------------------------ utilidades }

function TrimU(const S: UTF8String): UTF8String;
var
  A, B: Integer;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [#9, #10, #13, ' ']) do
    Inc(A);
  while (B >= A) and (S[B] in [#9, #10, #13, ' ']) do
    Dec(B);
  Result := Copy(S, A, B - A + 1);
end;

function SoDigitos(const S: UTF8String): UTF8String;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (S[I] >= '0') and (S[I] <= '9') then
      Result := Result + S[I];
end;

function FormatarDocumento(const S: UTF8String): UTF8String;
var
  D: UTF8String;
begin
  D := SoDigitos(S);
  if Length(D) = 14 then
    Result := Copy(D, 1, 2) + '.' + Copy(D, 3, 3) + '.' + Copy(D, 6, 3) + '/' +
      Copy(D, 9, 4) + '-' + Copy(D, 13, 2)
  else if Length(D) = 11 then
    Result := Copy(D, 1, 3) + '.' + Copy(D, 4, 3) + '.' + Copy(D, 7, 3) + '-' + Copy(D, 10, 2)
  else
    Result := D;
end;

function FormatarCEP(const S: UTF8String): UTF8String;
var
  D: UTF8String;
begin
  D := SoDigitos(S);
  if Length(D) = 8 then
    Result := Copy(D, 1, 5) + '-' + Copy(D, 6, 3)
  else
    Result := D;
end;

function FormatarFone(const S: UTF8String): UTF8String;
var
  D: UTF8String;
begin
  D := SoDigitos(S);
  if Length(D) = 11 then
    Result := '(' + Copy(D, 1, 2) + ') ' + Copy(D, 3, 5) + '-' + Copy(D, 8, 4)
  else if Length(D) = 10 then
    Result := '(' + Copy(D, 1, 2) + ') ' + Copy(D, 3, 4) + '-' + Copy(D, 7, 4)
  else
    Result := D;
end;

function FormatarChave(const S: UTF8String): UTF8String;
var
  D: UTF8String;
  I: Integer;
begin
  D := SoDigitos(S);
  Result := '';
  I := 1;
  while I <= Length(D) do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Copy(D, I, 4);
    Inc(I, 4);
  end;
end;

function FormatarDataHora(const AISO: UTF8String): UTF8String;
var
  S: UTF8String;
  Data, Hora: UTF8String;
begin
  Result := '';
  S := TrimU(AISO);
  if Length(S) < 10 then
    Exit;
  // formato esperado: aaaa-mm-ddThh:nn:ss-03:00 (ou somente aaaa-mm-dd)
  Data := Copy(S, 9, 2) + '/' + Copy(S, 6, 2) + '/' + Copy(S, 1, 4);
  if (Length(S) >= 16) and (S[11] = 'T') then
  begin
    Hora := Copy(S, 12, 5);
    Result := Data + ' ' + Hora;
  end
  else
    Result := Data;
end;

function FormatarValor(const V: Double): UTF8String;
begin
  Result := UTF8String(FormatFloat('#,##0.00', V, FmtBR));
end;

function FormatarMoeda(const V: Double): UTF8String;
begin
  Result := 'R$ ' + FormatarValor(V);
end;

function FormatarDec(const V: Double; const ADec: Integer): UTF8String;
var
  S: string;
  P, MinDec: Integer;
begin
  if ADec <= 0 then
    Exit(UTF8String(FormatFloat('#,##0', V, FmtBR)));
  if ADec < 2 then
    MinDec := ADec
  else
    MinDec := 2;
  S := FormatFloat('#,##0.' + StringOfChar('0', ADec), V, FmtBR);
  P := Pos(FmtBR.DecimalSeparator, S);
  if P > 0 then
    while (Length(S) > P + MinDec) and (S[Length(S)] = '0') do
      Delete(S, Length(S), 1);
  Result := UTF8String(S);
end;

function FormatarQtd(const V: Double): UTF8String;
begin
  Result := FormatarDec(V, 4);
end;

function DescricaoFrete(const ACod: UTF8String): UTF8String;
begin
  if ACod = '0' then
    Result := '0 - Contratação do Frete por conta do Remetente (CIF)'
  else if ACod = '1' then
    Result := '1 - Contratação do Frete por conta do Destinatário (FOB)'
  else if ACod = '2' then
    Result := '2 - Contratação do Frete por conta de Terceiros'
  else if ACod = '3' then
    Result := '3 - Transporte Próprio por conta do Remetente'
  else if ACod = '4' then
    Result := '4 - Transporte Próprio por conta do Destinatário'
  else if ACod = '9' then
    Result := '9 - Sem Ocorrência de Transporte'
  else
    Result := ACod;
end;

function DescricaoTipoNF(const ACod: UTF8String): UTF8String;
begin
  if ACod = '0' then
    Result := '0 - Entrada'
  else if ACod = '1' then
    Result := '1 - Saída'
  else
    Result := ACod;
end;

function DescricaoAmbiente(const ACod: UTF8String): UTF8String;
begin
  if ACod = '1' then
    Result := 'Produção'
  else if ACod = '2' then
    Result := 'Homologação'
  else
    Result := ACod;
end;

function DescricaoFinalidade(const ACod: UTF8String): UTF8String;
begin
  if ACod = '1' then
    Result := 'NF-e normal'
  else if ACod = '2' then
    Result := 'NF-e complementar'
  else if ACod = '3' then
    Result := 'NF-e de ajuste'
  else if ACod = '4' then
    Result := 'Devolução de mercadoria'
  else
    Result := ACod;
end;

{ ------------------------------------------------------------------ DOM helper }

function LocalNameOf(N: TDOMNode): string;
var
  S: string;
  P: Integer;
begin
  Result := '';
  if N = nil then
    Exit;
  S := string(N.NodeName);
  P := Pos(':', S);
  if P > 0 then
    Result := Copy(S, P + 1, MaxInt)
  else
    Result := S;
end;

function ChildElem(N: TDOMNode; const AName: string): TDOMNode;
var
  I: Integer;
  C: TDOMNode;
begin
  Result := nil;
  if N = nil then
    Exit;
  for I := 0 to N.ChildNodes.Count - 1 do
  begin
    C := N.ChildNodes[I];
    if C.NodeType <> ELEMENT_NODE then
      Continue;
    if SameText(LocalNameOf(C), AName) then
      Exit(C);
  end;
end;

function PathElem(N: TDOMNode; const APath: array of string): TDOMNode;
var
  I: Integer;
begin
  Result := N;
  for I := Low(APath) to High(APath) do
  begin
    Result := ChildElem(Result, APath[I]);
    if Result = nil then
      Exit;
  end;
end;

function NodeText(N: TDOMNode): UTF8String;
begin
  if N = nil then
    Exit('');
  Result := UTF8Encode(N.TextContent);
  Result := TrimU(Result);
end;

function PathText(N: TDOMNode; const APath: array of string): UTF8String;
begin
  Result := NodeText(PathElem(N, APath));
end;

function AttrOf(N: TDOMNode; const AName: string): UTF8String;
var
  E: TDOMElement;
begin
  Result := '';
  if (N = nil) or not (N is TDOMElement) then
    Exit;
  E := TDOMElement(N);
  if E.HasAttribute(AName) then
    Result := TrimU(UTF8Encode(E.GetAttribute(AName)));
end;

function NumPath(N: TDOMNode; const APath: array of string): Double;
var
  S: UTF8String;
begin
  S := PathText(N, APath);
  Result := StrToFloatDef(string(S), 0.0, FmtXML);
end;

function ComposeEndereco(N: TDOMNode): UTF8String;
var
  S: UTF8String;

  procedure Add(const AValue: UTF8String);
  begin
    if AValue = '' then
      Exit;
    if S <> '' then
      S := S + ', ';
    S := S + AValue;
  end;

begin
  S := '';
  if N <> nil then
  begin
    Add(PathText(N, ['xLgr']));
    Add(PathText(N, ['nro']));
    Add(PathText(N, ['xCpl']));
  end;
  Result := S;
end;

{ ------------------------------------------------------------------ NF-e parser }

function NFeCarregar(const AFileName: string): TNFeData;
var
  Doc: TXMLDocument;
  Root, NFe, Inf, Prot, Node, Det, Prod, Imp, Icms, Vol, Pag, DetPag: TDOMNode;
  D: TNFeData;
  I, J, Idx: Integer;
  Tmp: UTF8String;
begin
  Result := nil;
  if not FileExists(AFileName) then
    raise ENFeError.Create('Arquivo não encontrado: ' + AFileName);

  Doc := nil;
  try
    try
      ReadXMLFile(Doc, AFileName);
    except
      on E: Exception do
        raise ENFeError.Create('Não foi possível ler o XML: ' + E.Message);
    end;

    Root := Doc.DocumentElement;
    if Root = nil then
      raise ENFeError.Create('O arquivo XML está vazio.');

    if SameText(LocalNameOf(Root), 'NFe') then
      NFe := Root
    else
      NFe := ChildElem(Root, 'NFe');

    if NFe = nil then
      raise ENFeError.Create('O XML selecionado não contém uma NF-e (elemento <NFe> não encontrado).');

    Inf := ChildElem(NFe, 'infNFe');
    if Inf = nil then
      raise ENFeError.Create('O XML não contém o elemento <infNFe>.');

    Prot := ChildElem(Root, 'protNFe');
    if Prot = nil then
      Prot := ChildElem(NFe, 'protNFe');

    D := TNFeData.Create;
    try
      D.Arquivo := UTF8String(AFileName);
      D.Versao := AttrOf(NFe, 'versao');

      // ----- identificação
      D.Numero := PathText(Inf, ['ide', 'nNF']);
      D.Serie := PathText(Inf, ['ide', 'serie']);
      D.Modelo := PathText(Inf, ['ide', 'mod']);
      D.NatOp := PathText(Inf, ['ide', 'natOp']);
      D.TipoNF := PathText(Inf, ['ide', 'tpNF']);
      D.Ambiente := DescricaoAmbiente(PathText(Inf, ['ide', 'tpAmb']));
      D.Finalidade := DescricaoFinalidade(PathText(Inf, ['ide', 'finNFe']));
      D.Emissao := FormatarDataHora(PathText(Inf, ['ide', 'dhEmi']));
      if D.Emissao = '' then
        D.Emissao := FormatarDataHora(PathText(Inf, ['ide', 'dEmi']));
      D.Saida := FormatarDataHora(PathText(Inf, ['ide', 'dhSaiEnt']));
      if D.Saida = '' then
        D.Saida := FormatarDataHora(PathText(Inf, ['ide', 'dSaiEnt']));

      D.Chave := SoDigitos(AttrOf(Inf, 'Id'));
      if Length(D.Chave) <> 44 then
        D.Chave := SoDigitos(PathText(Prot, ['infProt', 'chNFe']));

      if Prot <> nil then
      begin
        D.Protocolo := PathText(Prot, ['infProt', 'nProt']);
        D.ProtocoloData := FormatarDataHora(PathText(Prot, ['infProt', 'dhRecbto']));
      end;

      // ----- emitente
      Node := ChildElem(Inf, 'emit');
      if Node <> nil then
      begin
        D.EmitNome := PathText(Node, ['xNome']);
        D.EmitFantasia := PathText(Node, ['xFant']);
        D.EmitCNPJ := FormatarDocumento(PathText(Node, ['CNPJ']));
        if D.EmitCNPJ = '' then
          D.EmitCNPJ := FormatarDocumento(PathText(Node, ['CPF']));
        D.EmitIE := PathText(Node, ['IE']);
        D.EmitIM := PathText(Node, ['IM']);
        D.EmitCRT := PathText(Node, ['CRT']);
        D.EmitEndereco := ComposeEndereco(ChildElem(Node, 'enderEmit'));
        D.EmitBairro := PathText(Node, ['enderEmit', 'xBairro']);
        D.EmitCEP := FormatarCEP(PathText(Node, ['enderEmit', 'CEP']));
        D.EmitCidade := PathText(Node, ['enderEmit', 'xMun']);
        D.EmitUF := PathText(Node, ['enderEmit', 'UF']);
        D.EmitFone := FormatarFone(PathText(Node, ['enderEmit', 'fone']));
      end;

      // ----- destinatário
      Node := ChildElem(Inf, 'dest');
      if Node <> nil then
      begin
        D.DestNome := PathText(Node, ['xNome']);
        Tmp := PathText(Node, ['CNPJ']);
        if Tmp = '' then
          Tmp := PathText(Node, ['CPF']);
        if Tmp = '' then
          Tmp := PathText(Node, ['idEstrangeiro']);
        D.DestDoc := FormatarDocumento(Tmp);
        D.DestIE := PathText(Node, ['IE']);
        D.DestEmail := PathText(Node, ['email']);
        D.DestEndereco := ComposeEndereco(ChildElem(Node, 'enderDest'));
        D.DestBairro := PathText(Node, ['enderDest', 'xBairro']);
        D.DestCEP := FormatarCEP(PathText(Node, ['enderDest', 'CEP']));
        D.DestCidade := PathText(Node, ['enderDest', 'xMun']);
        D.DestUF := PathText(Node, ['enderDest', 'UF']);
        D.DestFone := FormatarFone(PathText(Node, ['enderDest', 'fone']));
      end;

      // ----- totais
      Node := PathElem(Inf, ['total', 'ICMSTot']);
      D.TotBC := NumPath(Node, ['vBC']);
      D.TotICMS := NumPath(Node, ['vICMS']);
      D.TotICMSDeson := NumPath(Node, ['vICMSDeson']);
      D.TotFCP := NumPath(Node, ['vFCP']);
      D.TotBCST := NumPath(Node, ['vBCST']);
      D.TotST := NumPath(Node, ['vST']);
      D.TotFCPST := NumPath(Node, ['vFCPST']);
      D.TotProd := NumPath(Node, ['vProd']);
      D.TotFrete := NumPath(Node, ['vFrete']);
      D.TotSeg := NumPath(Node, ['vSeg']);
      D.TotDesc := NumPath(Node, ['vDesc']);
      D.TotII := NumPath(Node, ['vII']);
      D.TotIPI := NumPath(Node, ['vIPI']);
      D.TotPIS := NumPath(Node, ['vPIS']);
      D.TotCOFINS := NumPath(Node, ['vCOFINS']);
      D.TotOutro := NumPath(Node, ['vOutro']);
      D.TotTrib := NumPath(Node, ['vTotTrib']);
      D.TotNF := NumPath(Node, ['vNF']);

      // ----- itens
      SetLength(D.Itens, 0);
      Idx := 0;
      for I := 0 to Inf.ChildNodes.Count - 1 do
      begin
        Det := Inf.ChildNodes[I];
        if (Det.NodeType <> ELEMENT_NODE) or not SameText(LocalNameOf(Det), 'det') then
          Continue;
        Prod := ChildElem(Det, 'prod');
        if Prod = nil then
          Continue;
        SetLength(D.Itens, Idx + 1);
        D.Itens[Idx].Codigo := PathText(Prod, ['cProd']);
        D.Itens[Idx].Descricao := PathText(Prod, ['xProd']);
        D.Itens[Idx].NCM := PathText(Prod, ['NCM']);
        D.Itens[Idx].CFOP := PathText(Prod, ['CFOP']);
        D.Itens[Idx].Unidade := PathText(Prod, ['uCom']);
        D.Itens[Idx].Quantidade := NumPath(Prod, ['qCom']);
        D.Itens[Idx].ValorUnitario := NumPath(Prod, ['vUnCom']);
        D.Itens[Idx].ValorTotal := NumPath(Prod, ['vProd']);
        Imp := ChildElem(Det, 'imposto');
        Icms := ChildElem(Imp, 'ICMS');
        if Icms <> nil then
        begin
          D.Itens[Idx].CST := PathText(Icms, ['CST']);
          if D.Itens[Idx].CST = '' then
            D.Itens[Idx].CST := PathText(Icms, ['CSOSN']);
        end;
        Inc(Idx);
      end;

      // ----- transporte
      Node := ChildElem(Inf, 'transp');
      if Node <> nil then
      begin
        D.FreteMod := DescricaoFrete(PathText(Node, ['modFrete']));
        D.TranspNome := PathText(Node, ['transporta', 'xNome']);
        Tmp := PathText(Node, ['transporta', 'CNPJ']);
        if Tmp = '' then
          Tmp := PathText(Node, ['transporta', 'CPF']);
        D.TranspDoc := FormatarDocumento(Tmp);
        D.TranspIE := PathText(Node, ['transporta', 'IE']);
        D.TranspEndereco := PathText(Node, ['transporta', 'xEnder']);
        D.TranspCidade := PathText(Node, ['transporta', 'xMun']);
        D.TranspUF := PathText(Node, ['transporta', 'UF']);
        D.VeicPlaca := PathText(Node, ['veicTransp', 'placa']);
        D.VeicUF := PathText(Node, ['veicTransp', 'UF']);
        D.VeicRNTC := PathText(Node, ['veicTransp', 'RNTC']);
        Vol := ChildElem(Node, 'vol');
        if Vol <> nil then
        begin
          D.PesoLiquido := NumPath(Vol, ['pesoL']);
          D.PesoBruto := NumPath(Vol, ['pesoB']);
        end;
      end;

      // ----- cobrança
      Node := ChildElem(Inf, 'cobr');
      if Node <> nil then
      begin
        D.FatNumero := PathText(Node, ['fat', 'nFat']);
        D.FatValor := NumPath(Node, ['fat', 'vLiq']);
        if D.FatValor = 0 then
          D.FatValor := NumPath(Node, ['fat', 'vOrig']);
        for I := 0 to Node.ChildNodes.Count - 1 do
        begin
          Det := Node.ChildNodes[I];
          if (Det.NodeType <> ELEMENT_NODE) or not SameText(LocalNameOf(Det), 'dup') then
            Continue;
          J := Length(D.Duplicatas);
          SetLength(D.Duplicatas, J + 1);
          D.Duplicatas[J].Numero := PathText(Det, ['nDup']);
          D.Duplicatas[J].Vencimento := FormatarDataHora(PathText(Det, ['dVenc']));
          D.Duplicatas[J].Valor := NumPath(Det, ['vDup']);
        end;
      end;

      // ----- pagamento
      Node := ChildElem(Inf, 'pag');
      if Node <> nil then
      begin
        Tmp := '';
        for I := 0 to Node.ChildNodes.Count - 1 do
        begin
          DetPag := Node.ChildNodes[I];
          if (DetPag.NodeType <> ELEMENT_NODE) or not SameText(LocalNameOf(DetPag), 'detPag') then
            Continue;
          if Tmp <> '' then
            Tmp := Tmp + ' | ';
          Tmp := Tmp + PathText(DetPag, ['tPag']) + ' ' + FormatarMoeda(NumPath(DetPag, ['vPag']));
        end;
        D.Pagamento := Tmp;
        D.Troco := FormatarMoeda(NumPath(Node, ['vTroco']));
      end;

      // ----- informações adicionais
      Node := ChildElem(Inf, 'infAdic');
      D.InfoComplementar := PathText(Node, ['infCpl']);
      D.InfoFisco := PathText(Node, ['infAdFisco']);

      // Ajuste de acentuação do texto em caixa alta do emitente
      Result := D;
    except
      D.Free;
      raise;
    end;
  finally
    Doc.Free;
  end;
end;

{ ------------------------------------------------------------------ TNFeData }

constructor TNFeData.Create;
begin
  inherited Create;
  SetLength(Itens, 0);
  SetLength(Duplicatas, 0);
end;

destructor TNFeData.Destroy;
begin
  inherited Destroy;
end;

function TNFeData.GetItemCount: Integer;
begin
  Result := Length(Itens);
end;

function TNFeData.GetDuplicataCount: Integer;
begin
  Result := Length(Duplicatas);
end;

initialization
  FmtBR := DefaultFormatSettings;
  FmtBR.ThousandSeparator := '.';
  FmtBR.DecimalSeparator := ',';

  FmtXML := DefaultFormatSettings;
  FmtXML.DecimalSeparator := '.';

end.
