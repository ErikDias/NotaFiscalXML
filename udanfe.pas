unit uDANFE;

{$mode objfpc}{$H+}
{$codepage utf8}
{ Conversões UTF-8 <-> string são intencionais neste projeto. }
{$warn 4104 off}
{$warn 4105 off}

{ Geração do PDF (representação simplificada da NF-e / "DANFE" de conferência)
  a partir dos dados lidos do XML. Usa apenas o pacote fcl-pdf do FPC:
  nenhuma DLL ou componente externo é necessário. }

interface

uses
  Classes, SysUtils, fpPDF, fpTTF, uNFe;

type
  EDANFEError = class(Exception);

{ Gera o arquivo PDF em AFileName. Lança EDANFEError em caso de falha. }
procedure GerarDANFE(AData: TNFeData; const AFileName: string);

implementation

const
  PAGE_W = 210.0;
  PAGE_H = 297.0;
  ML = 8.0;
  MR = 8.0;
  MT = 8.0;
  CW = PAGE_W - ML - MR;          // 194 mm
  CONTENT_BOTTOM = PAGE_H - 15.0; // deixa espaço para o rodapé

  MM_PER_PX = 25.4 / 96.0;

  clGrayBar: TARGBColor = $E8E8E8;
  clGrayLine: TARGBColor = $8C8C8C;
  clGraySoft: TARGBColor = $C8C8C8;
  clGrayText: TARGBColor = $5A5A5A;
  clRowAlt: TARGBColor = $F7F7F7;

type
  TFontPair = record
    Reg: string;
    Bold: string;
  end;

const
  FONT_PAIRS: array[0..4] of TFontPair = (
    (Reg: 'arial.ttf'; Bold: 'arialbd.ttf'),
    (Reg: 'segoeui.ttf'; Bold: 'segoeuib.ttf'),
    (Reg: 'calibri.ttf'; Bold: 'calibrib.ttf'),
    (Reg: 'verdana.ttf'; Bold: 'verdanab.ttf'),
    (Reg: 'DejaVuSans.ttf'; Bold: 'DejaVuSans-Bold.ttf'));

  ITEM_CAPS: array[0..9] of UTF8String = (
    '#', 'CÓDIGO', 'DESCRIÇÃO DO PRODUTO / SERVIÇO', 'NCM', 'CFOP', 'CST',
    'UN', 'QTD', 'VLR. UNIT.', 'VLR. TOTAL');

  ITEM_W: array[0..9] of Single = (7, 20, 63, 12, 11, 10, 8, 16, 21, 26);

type
  TDANFERenderer = class
  private
    FPDF: TPDFDocument;
    FPage: TPDFPage;
    FData: TNFeData;
    FPageNo: Integer;
    FTop: Single;
    FFontReg: Integer;
    FFontBold: Integer;
    FUseTTF: Boolean;
    FCache: TFPFontCacheList;
    FMeasureReg: TFPFontCacheItem;
    FMeasureBold: TFPFontCacheItem;

    procedure SetupFonts;
    function FindFontFiles(out AReg, ABold: string): Boolean;

    function YT(const AFromTop: Single): Single;
    function TW(const S: UTF8String; const ASize: Integer; const ABold: Boolean = False): Single;
    function Fit(const S: UTF8String; const AMaxW: Single; const ASize: Integer;
      const ABold: Boolean = False): UTF8String;
    procedure WrapText(const S: UTF8String; const AMaxW: Single; const ASize: Integer;
      const ABold: Boolean; const ALines: TStrings);

    procedure Txt(const S: UTF8String; const L, T: Single; const ASize: Integer;
      const ABold: Boolean = False; const AColor: TARGBColor = clBlack);
    procedure TxtRight(const S: UTF8String; const R, T: Single; const ASize: Integer;
      const ABold: Boolean = False; const AColor: TARGBColor = clBlack);
    procedure TxtCenter(const S: UTF8String; const C, T: Single; const ASize: Integer;
      const ABold: Boolean = False; const AColor: TARGBColor = clBlack);

    procedure Frame(const L, T, W, H: Single; const AWidth: Single = 0.2;
      const AColor: TARGBColor = $8C8C8C);
    procedure FillBox(const L, T, W, H: Single; const AColor: TARGBColor);
    procedure HLine(const T, L, W: Single; const AWidth: Single = 0.2;
      const AColor: TARGBColor = $8C8C8C);
    procedure VLine(const L, T, H: Single; const AWidth: Single = 0.2;
      const AColor: TARGBColor = $8C8C8C);

    procedure NewPage;
    procedure EnsureSpace(const AH: Single);
    procedure SectionBar(const ATitle: UTF8String);
    procedure Cell(const L, T, W, H: Single; const ACaption, AValue: UTF8String;
      const AValueBold: Boolean = False; const AValueSize: Integer = 8;
      const AAlignRight: Boolean = False);

    procedure DrawFooter;
    procedure DrawHeaderFirst;
    procedure DrawHeaderContinuation;
    procedure DrawEmitente;
    procedure DrawDestinatario;
    procedure DrawCobranca;
    procedure DrawItens;
    procedure DrawItemHeader;
    procedure DrawTotais;
    procedure DrawTransporte;
    procedure DrawInfo;
  public
    constructor Create(AData: TNFeData);
    destructor Destroy; override;
    procedure Render(const AFileName: string);
  end;

function Utf8CharCount(const S: UTF8String): Integer;
begin
  Result := Length(UTF8Decode(S));
end;

function Utf8Left(const S: UTF8String; const N: Integer): UTF8String;
begin
  if N <= 0 then
    Result := ''
  else
    Result := UTF8Encode(Copy(UTF8Decode(S), 1, N));
end;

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

function Junta(const A, B: UTF8String; const ASep: UTF8String = '     '): UTF8String;
begin
  if A = '' then
    Result := B
  else if B = '' then
    Result := A
  else
    Result := A + ASep + B;
end;

{ Converte para ASCII (usado apenas no modo de fonte padrão, sem TTF). }
function ParaASCII(const S: UTF8String): string;
var
  U: UnicodeString;
  I: Integer;
  C: WideChar;

  function Mapeia(const AW: WideChar): Char;
  begin
    case AW of
      'á', 'à', 'â', 'ã', 'ä', 'Á', 'À', 'Â', 'Ã', 'Ä': Result := 'a';
      'é', 'è', 'ê', 'ë', 'É', 'È', 'Ê', 'Ë': Result := 'e';
      'í', 'ì', 'î', 'ï', 'Í', 'Ì', 'Î', 'Ï': Result := 'i';
      'ó', 'ò', 'ô', 'õ', 'ö', 'Ó', 'Ò', 'Ô', 'Õ', 'Ö': Result := 'o';
      'ú', 'ù', 'û', 'ü', 'Ú', 'Ù', 'Û', 'Ü': Result := 'u';
      'ç', 'Ç': Result := 'c';
      'ñ', 'Ñ': Result := 'n';
      'º': Result := 'o';
      'ª': Result := 'a';
    else
      if Ord(AW) < 128 then
        Result := Char(Ord(AW))
      else
        Result := '?';
    end;
  end;

begin
  Result := '';
  U := UTF8Decode(S);
  for I := 1 to Length(U) do
  begin
    C := U[I];
    Result := Result + Mapeia(C);
  end;
end;

function PadLeft(const S: string; const ALen: Integer; const AFill: Char): string;
begin
  Result := S;
  while Length(Result) < ALen do
    Result := AFill + Result;
end;

function NumeroNF(const S: UTF8String): string;
var
  D: string;
begin
  D := string(SoDigitos(S));
  if (Length(D) > 0) and (Length(D) < 9) then
    D := PadLeft(D, 9, '0');
  if Length(D) = 9 then
    Result := Copy(D, 1, 3) + '.' + Copy(D, 4, 3) + '.' + Copy(D, 7, 3)
  else
    Result := D;
end;

{ ------------------------------------------------------------------ construtor }

constructor TDANFERenderer.Create(AData: TNFeData);
begin
  inherited Create;
  FData := AData;
  FPageNo := 0;
  FTop := MT;
  FPDF := TPDFDocument.Create(nil);
  try
    FPDF.Infos.Title := 'DANFE NF-e ' + NumeroNF(FData.Numero);
    FPDF.Infos.Author := ParaASCII(FData.EmitNome);
    FPDF.Infos.ApplicationName := 'NotaFiscalXML';
    FPDF.Infos.Producer := 'NotaFiscalXML / Lazarus fcl-pdf';
    FPDF.Infos.CreationDate := Now;
    FPDF.Options := [poCompressText, poCompressFonts, poSubsetFont];
    FPDF.DefaultPaperType := ptA4;
    FPDF.DefaultOrientation := ppoPortrait;
    FPDF.DefaultUnitOfMeasure := uomMillimeters;
    FPDF.StartDocument;
    SetupFonts;
    FPDF.Sections.AddSection;
  except
    FPDF.Free;
    raise;
  end;
end;

destructor TDANFERenderer.Destroy;
begin
  FPDF.Free;
  FCache.Free;
  inherited Destroy;
end;

function TDANFERenderer.FindFontFiles(out AReg, ABold: string): Boolean;
var
  Dirs: array[0..4] of string;
  I, J: Integer;
  Dir: string;
begin
  AReg := '';
  ABold := '';
  Dirs[0] := IncludeTrailingPathDelimiter(GetEnvironmentVariable('WINDIR')) + 'Fonts';
  Dirs[1] := ExtractFilePath(ParamStr(0));
  Dirs[2] := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'fonts';
  Dirs[3] := '/usr/share/fonts/truetype/dejavu';
  Dirs[4] := '/usr/share/fonts/truetype/liberation';
  Result := False;
  for I := 0 to High(FONT_PAIRS) do
    for J := 0 to High(Dirs) do
    begin
      if Dirs[J] = '' then
        Continue;
      Dir := IncludeTrailingPathDelimiter(Dirs[J]);
      if FileExists(Dir + FONT_PAIRS[I].Reg) and FileExists(Dir + FONT_PAIRS[I].Bold) then
      begin
        AReg := Dir + FONT_PAIRS[I].Reg;
        ABold := Dir + FONT_PAIRS[I].Bold;
        Exit(True);
      end;
    end;
end;

procedure TDANFERenderer.SetupFonts;
var
  RegFile, BoldFile: string;
begin
  FUseTTF := FindFontFiles(RegFile, BoldFile);
  if FUseTTF then
  begin
    FFontReg := FPDF.AddFont(RegFile, 'NFeTexto');
    FFontBold := FPDF.AddFont(BoldFile, 'NFeTextoNegrito');
    FCache := TFPFontCacheList.Create;
    FCache.DPI := 96;
    FCache.Add(TFPFontCacheItem.Create(RegFile));
    FCache.Add(TFPFontCacheItem.Create(BoldFile));
    FMeasureReg := FCache.Items[0];
    FMeasureBold := FCache.Items[1];
  end
  else
  begin
    FFontReg := FPDF.AddFont('Helvetica');
    FFontBold := FPDF.AddFont('Helvetica-Bold');
  end;
end;

{ ------------------------------------------------------------------ primitivas }

function TDANFERenderer.YT(const AFromTop: Single): Single;
begin
  Result := PAGE_H - AFromTop;
end;

function TDANFERenderer.TW(const S: UTF8String; const ASize: Integer;
  const ABold: Boolean): Single;
var
  F: TFPFontCacheItem;
begin
  if S = '' then
    Exit(0);
  if FUseTTF then
  begin
    if ABold then
      F := FMeasureBold
    else
      F := FMeasureReg;
    Result := F.TextWidth(S, ASize) * MM_PER_PX;
  end
  else
    Result := Utf8CharCount(S) * ASize * 0.5 * 0.3528;
end;

function TDANFERenderer.Fit(const S: UTF8String; const AMaxW: Single;
  const ASize: Integer; const ABold: Boolean): UTF8String;
var
  Lo, Hi, Mid, Total: Integer;
  Candidato: UTF8String;
begin
  if (S = '') or (AMaxW <= 0) then
    Exit('');
  if TW(S, ASize, ABold) <= AMaxW then
    Exit(S);
  Total := Utf8CharCount(S);
  Lo := 0;
  Hi := Total;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi + 1) div 2;
    Candidato := Utf8Left(S, Mid) + '...';
    if TW(Candidato, ASize, ABold) <= AMaxW then
      Lo := Mid
    else
      Hi := Mid - 1;
  end;
  if Lo <= 0 then
    Result := ''
  else
    Result := Utf8Left(S, Lo) + '...';
end;

procedure TDANFERenderer.WrapText(const S: UTF8String; const AMaxW: Single;
  const ASize: Integer; const ABold: Boolean; const ALines: TStrings);
var
  Linha, Palavra, Resto, Texto: UTF8String;
  I, Inicio: Integer;

  procedure AdicionaLinha(const AText: UTF8String);
  begin
    ALines.Add(string(AText));
  end;

  procedure ProcessaPalavra(const AWord: UTF8String);
  var
    L, Tamanho: Integer;
    Parte: UTF8String;
  begin
    if TW(AWord, ASize, ABold) <= AMaxW then
    begin
      if Linha = '' then
        Linha := AWord
      else if TW(Linha + ' ' + AWord, ASize, ABold) <= AMaxW then
        Linha := Linha + ' ' + AWord
      else
      begin
        AdicionaLinha(Linha);
        Linha := AWord;
      end;
      Exit;
    end;
    if Linha <> '' then
    begin
      AdicionaLinha(Linha);
      Linha := '';
    end;
    Resto := AWord;
    while Resto <> '' do
    begin
      Tamanho := Utf8CharCount(Resto);
      L := Tamanho;
      while (L > 1) and (TW(Utf8Left(Resto, L), ASize, ABold) > AMaxW) do
        Dec(L);
      Parte := Utf8Left(Resto, L);
      if L >= Tamanho then
      begin
        Linha := Parte;
        Resto := '';
      end
      else
      begin
        AdicionaLinha(Parte);
        Resto := Copy(Resto, Length(Parte) + 1, MaxInt);
      end;
    end;
  end;

begin
  ALines.Clear;
  Texto := TrimU(S);
  if Texto = '' then
    Exit;
  Linha := '';
  Inicio := 1;
  for I := 1 to Length(Texto) + 1 do
  begin
    if (I > Length(Texto)) or (Texto[I] = ' ') or (Texto[I] in [#9, #10, #13]) then
    begin
      if I > Inicio then
      begin
        Palavra := Copy(Texto, Inicio, I - Inicio);
        if Palavra <> '' then
          ProcessaPalavra(Palavra);
      end;
      Inicio := I + 1;
    end;
  end;
  if Linha <> '' then
    AdicionaLinha(Linha);
end;

procedure TDANFERenderer.Txt(const S: UTF8String; const L, T: Single;
  const ASize: Integer; const ABold: Boolean; const AColor: TARGBColor);
var
  S2: UTF8String;
begin
  if S = '' then
    Exit;
  if ABold then
    FPage.SetFont(FFontBold, ASize)
  else
    FPage.SetFont(FFontReg, ASize);
  FPage.SetColor(AColor, False);
  if FUseTTF then
    FPage.WriteText(L, YT(T), S)
  else
  begin
    S2 := UTF8String(ParaASCII(S));
    FPage.WriteText(L, YT(T), S2);
  end;
end;

procedure TDANFERenderer.TxtRight(const S: UTF8String; const R, T: Single;
  const ASize: Integer; const ABold: Boolean; const AColor: TARGBColor);
begin
  Txt(S, R - TW(S, ASize, ABold), T, ASize, ABold, AColor);
end;

procedure TDANFERenderer.TxtCenter(const S: UTF8String; const C, T: Single;
  const ASize: Integer; const ABold: Boolean; const AColor: TARGBColor);
begin
  Txt(S, C - TW(S, ASize, ABold) / 2, T, ASize, ABold, AColor);
end;

procedure TDANFERenderer.Frame(const L, T, W, H: Single;
  const AWidth: Single; const AColor: TARGBColor);
begin
  FPage.SetColor(AColor, True);
  FPage.DrawRect(L, YT(T + H), W, H, AWidth, False, True);
end;

procedure TDANFERenderer.FillBox(const L, T, W, H: Single; const AColor: TARGBColor);
begin
  FPage.SetColor(AColor, False);
  FPage.SetColor(AColor, True);
  FPage.DrawRect(L, YT(T + H), W, H, 0.0, True, False);
  FPage.SetColor(clBlack, False);
end;

procedure TDANFERenderer.HLine(const T, L, W: Single; const AWidth: Single;
  const AColor: TARGBColor);
begin
  FPage.SetColor(AColor, True);
  FPage.DrawLine(L, YT(T), L + W, YT(T), AWidth);
end;

procedure TDANFERenderer.VLine(const L, T, H: Single; const AWidth: Single;
  const AColor: TARGBColor);
begin
  FPage.SetColor(AColor, True);
  FPage.DrawLine(L, YT(T + H), L, YT(T), AWidth);
end;

procedure TDANFERenderer.Cell(const L, T, W, H: Single;
  const ACaption, AValue: UTF8String; const AValueBold: Boolean;
  const AValueSize: Integer; const AAlignRight: Boolean);
var
  CaptionBaseline, ValueBaseline: Single;
begin
  Frame(L, T, W, H);
  CaptionBaseline := T + 3.2;
  ValueBaseline := T + H - 1.9;
  if ValueBaseline < CaptionBaseline + 2.4 then
    ValueBaseline := CaptionBaseline + 2.4;
  Txt(ACaption, L + 1.5, CaptionBaseline, 5, False, clGrayText);
  if AAlignRight then
    TxtRight(Fit(AValue, W - 3.0, AValueSize, AValueBold), L + W - 1.5,
      ValueBaseline, AValueSize, AValueBold)
  else
    Txt(Fit(AValue, W - 3.0, AValueSize, AValueBold), L + 1.5, ValueBaseline,
      AValueSize, AValueBold);
end;

procedure TDANFERenderer.NewPage;
begin
  Inc(FPageNo);
  FPage := FPDF.Pages.AddPage;
  FPDF.Sections[0].AddPage(FPage);
  FPage.PaperType := ptA4;
  FPage.Orientation := ppoPortrait;
  FPage.UnitOfMeasure := uomMillimeters;
  FTop := MT;
  DrawFooter;
  if FPageNo > 1 then
    DrawHeaderContinuation;
end;

procedure TDANFERenderer.EnsureSpace(const AH: Single);
begin
  if FTop + AH > CONTENT_BOTTOM then
    NewPage;
end;

procedure TDANFERenderer.SectionBar(const ATitle: UTF8String);
const
  BAR_H = 4.8;
begin
  EnsureSpace(BAR_H + 12);
  FillBox(ML, FTop, CW, BAR_H, clGrayBar);
  Frame(ML, FTop, CW, BAR_H, 0.2, clGraySoft);
  Txt(ATitle, ML + 1.8, FTop + 3.4, 5, True, clBlack);
  FTop := FTop + BAR_H;
end;

{ ------------------------------------------------------------------ rodapé/headers }

procedure TDANFERenderer.DrawFooter;
var
  S: string;
begin
  HLine(PAGE_H - 11.5, ML, CW, 0.2, clGraySoft);
  S := 'NotaFiscalXML - representação simplificada da NF-e gerada a partir do XML. Documento sem valor fiscal.';
  Txt(UTF8String(S), ML, PAGE_H - 7.5, 5, False, clGrayText);
  TxtRight('Página ' + IntToStr(FPageNo) + '   ·   ' +
    string(FormatDateTime('dd/mm/yyyy hh:nn', Now)), ML + CW, PAGE_H - 7.5, 5,
    False, clGrayText);
end;

procedure TDANFERenderer.DrawHeaderFirst;
var
  T, L, WNum, WChave: Single;
  ChaveTxt: UTF8String;
begin
  T := FTop;

  // bloco 1: identificação do documento
  L := ML;
  Frame(L, T, 27, 16);
  TxtCenter('DANFE', L + 13.5, T + 7.6, 13, True);
  TxtCenter('Documento Auxiliar', L + 13.5, T + 11.6, 4, False, clGrayText);
  TxtCenter('da Nota Fiscal Eletrônica', L + 13.5, T + 14.1, 4, False, clGrayText);
  L := L + 27;

  // tipo de operação
  Frame(L, T, 21, 16);
  TxtCenter('OPERAÇÃO', L + 10.5, T + 3.4, 4, False, clGrayText);
  if FData.TipoNF = '0' then
    TxtCenter('ENTRADA', L + 10.5, T + 8.7, 7, True)
  else if FData.TipoNF = '1' then
    TxtCenter('SAÍDA', L + 10.5, T + 8.7, 7, True)
  else
    TxtCenter(FData.TipoNF, L + 10.5, T + 8.7, 7, True);
  TxtCenter('0 - Entrada / 1 - Saída', L + 10.5, T + 13.4, 4, False, clGrayText);
  L := L + 21;

  // número / série
  WNum := 32;
  Frame(L, T, WNum, 16);
  TxtCenter('NÚMERO', L + WNum / 2, T + 3.4, 4, False, clGrayText);
  TxtCenter(UTF8String(NumeroNF(FData.Numero)), L + WNum / 2, T + 9.0, 11, True);
  TxtCenter('SÉRIE ' + FData.Serie + '   ·   MODELO ' + FData.Modelo,
    L + WNum / 2, T + 13.4, 4, False, clGrayText);
  L := L + WNum;

  // chave de acesso
  WChave := ML + CW - L;
  Frame(L, T, WChave, 16);
  Txt('CHAVE DE ACESSO', L + 1.5, T + 3.4, 4, False, clGrayText);
  ChaveTxt := FormatarChave(FData.Chave);
  if ChaveTxt = '' then
    ChaveTxt := 'Chave de acesso não informada no XML';
  Txt(Fit(ChaveTxt, WChave - 3, 9, True), L + 1.5, T + 9.2, 9, True);
  Txt('Consulta de autenticidade em www.nfe.fazenda.gov.br/portal',
    L + 1.5, T + 12.6, 4, False, clGrayText);
  if FData.Protocolo <> '' then
    Txt('Protocolo: ' + FData.Protocolo + '   ' + FData.ProtocoloData,
      L + 1.5, T + 14.9, 4, False, clGrayText);

  // linha 2: natureza, datas, ambiente
  T := T + 16;
  Cell(ML, T, 64, 13, 'NATUREZA DA OPERAÇÃO', FData.NatOp, True, 8);
  Cell(ML + 64, T, 34, 13, 'DATA DE EMISSÃO', FData.Emissao, False, 7);
  Cell(ML + 98, T, 30, 13, 'SAÍDA / ENTRADA', FData.Saida, False, 7);
  Cell(ML + 128, T, 34, 13, 'AMBIENTE', FData.Ambiente, False, 7);
  Cell(ML + 162, T, 32, 13, 'FINALIDADE', FData.Finalidade, False, 6);

  FTop := T + 13 + 3;
end;

procedure TDANFERenderer.DrawHeaderContinuation;
var
  T: Single;
begin
  T := FTop;
  FillBox(ML, T, CW, 11, clGrayBar);
  Frame(ML, T, CW, 11, 0.2, clGraySoft);
  Txt('DANFE  ·  NF-e nº ' + UTF8String(NumeroNF(FData.Numero)) + '  ·  Série ' +
    FData.Serie, ML + 2, T + 4.6, 7, True);
  Txt('Chave: ' + FormatarChave(FData.Chave), ML + 2, T + 8.6, 5, False,
    clGrayText);
  TxtRight('Página ' + IntToStr(FPageNo), ML + CW - 2, T + 4.6, 7, True);
  FTop := T + 11 + 4;
end;

{ ------------------------------------------------------------------ seções }

procedure TDANFERenderer.DrawEmitente;
var
  T, Y: Single;
  Linha, Doc: UTF8String;
begin
  SectionBar('EMITENTE');
  T := FTop;
  Frame(ML, T, 118, 20);
  Txt('RAZÃO SOCIAL', ML + 2, T + 3.4, 4, False, clGrayText);
  Txt(Fit(FData.EmitNome, 114, 10, True), ML + 2, T + 8.6, 10, True);
  Y := T + 12.4;
  if FData.EmitFantasia <> '' then
  begin
    Txt(Fit('Nome fantasia: ' + FData.EmitFantasia, 114, 6, False), ML + 2, Y, 6,
      False);
    Y := Y + 3.6;
  end;
  Doc := '';
  if FData.EmitCNPJ <> '' then
    Doc := 'CNPJ: ' + FData.EmitCNPJ;
  if FData.EmitIE <> '' then
    Doc := Junta(Doc, 'IE: ' + FData.EmitIE);
  if FData.EmitIM <> '' then
    Doc := Junta(Doc, 'IM: ' + FData.EmitIM);
  if FData.EmitCRT <> '' then
    Doc := Junta(Doc, 'CRT: ' + FData.EmitCRT);
  if Doc <> '' then
    Txt(Fit(Doc, 114, 6, False), ML + 2, Y, 6, False);

  Frame(ML + 118, T, 76, 20);
  Txt('ENDEREÇO', ML + 120, T + 3.4, 4, False, clGrayText);
  Y := T + 7.6;
  if FData.EmitEndereco <> '' then
  begin
    Txt(Fit(FData.EmitEndereco, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  if FData.EmitBairro <> '' then
  begin
    Txt(Fit('Bairro: ' + FData.EmitBairro, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  Linha := '';
  if FData.EmitCEP <> '' then
    Linha := 'CEP: ' + FData.EmitCEP;
  if (FData.EmitCidade <> '') or (FData.EmitUF <> '') then
    Linha := Junta(Linha, FData.EmitCidade + '/' + FData.EmitUF, '  -  ');
  if Linha <> '' then
  begin
    Txt(Fit(Linha, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  if FData.EmitFone <> '' then
    Txt(Fit('Fone: ' + FData.EmitFone, 72, 6, False), ML + 120, Y, 6, False);

  FTop := T + 20;
end;

procedure TDANFERenderer.DrawDestinatario;
var
  T, Y: Single;
  Linha, NomeDest: UTF8String;
begin
  SectionBar('DESTINATÁRIO / REMETENTE');
  T := FTop;
  if FData.DestNome = '' then
    NomeDest := 'Consumidor não identificado'
  else
    NomeDest := FData.DestNome;
  Frame(ML, T, 118, 20);
  Txt('RAZÃO SOCIAL / NOME', ML + 2, T + 3.4, 4, False, clGrayText);
  Txt(Fit(NomeDest, 114, 9, True), ML + 2, T + 8.4, 9, True);
  Y := T + 12.2;
  Linha := '';
  if FData.DestDoc <> '' then
    Linha := 'CPF/CNPJ: ' + FData.DestDoc;
  if FData.DestIE <> '' then
    Linha := Junta(Linha, 'IE: ' + FData.DestIE);
  if Linha <> '' then
  begin
    Txt(Fit(Linha, 114, 6, False), ML + 2, Y, 6, False);
    Y := Y + 3.5;
  end;
  if FData.DestEmail <> '' then
  begin
    Txt(Fit('E-mail: ' + FData.DestEmail, 114, 6, False), ML + 2, Y, 6, False);
    Y := Y + 3.5;
  end;
  if FData.DestFone <> '' then
    Txt(Fit('Fone: ' + FData.DestFone, 114, 6, False), ML + 2, Y, 6, False);

  Frame(ML + 118, T, 76, 20);
  Txt('ENDEREÇO', ML + 120, T + 3.4, 4, False, clGrayText);
  Y := T + 7.6;
  if FData.DestEndereco <> '' then
  begin
    Txt(Fit(FData.DestEndereco, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  if FData.DestBairro <> '' then
  begin
    Txt(Fit('Bairro: ' + FData.DestBairro, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  Linha := '';
  if FData.DestCEP <> '' then
    Linha := 'CEP: ' + FData.DestCEP;
  if (FData.DestCidade <> '') or (FData.DestUF <> '') then
    Linha := Junta(Linha, FData.DestCidade + '/' + FData.DestUF, '  -  ');
  if Linha <> '' then
  begin
    Txt(Fit(Linha, 72, 6, False), ML + 120, Y, 6, False);
    Y := Y + 3.6;
  end;
  if FData.DestFone <> '' then
    Txt(Fit('Telefone: ' + FData.DestFone, 72, 6, False), ML + 120, Y, 6, False);

  FTop := T + 20;
end;

procedure TDANFERenderer.DrawCobranca;
var
  T: Single;
  S: UTF8String;
  I: Integer;
begin
  if (FData.FatNumero = '') and (FData.DuplicataCount = 0) then
    Exit;
  SectionBar('COBRANÇA / FATURA');
  T := FTop;
  Cell(ML, T, 50, 9, 'FATURA', FData.FatNumero, False, 7);
  Cell(ML + 50, T, 45, 9, 'VALOR', FormatarMoeda(FData.FatValor), True, 7, True);
  S := '';
  for I := 0 to FData.DuplicataCount - 1 do
  begin
    if S <> '' then
      S := S + '   |   ';
    S := S + 'Nº ' + FData.Duplicatas[I].Numero + '  venc. ' +
      FData.Duplicatas[I].Vencimento + '  ' + FormatarMoeda(FData.Duplicatas[I].Valor);
  end;
  Cell(ML + 95, T, 99, 9, 'DUPLICATAS (Nº / VENCIMENTO / VALOR)', S, False, 6);
  FTop := T + 9;
end;

procedure TDANFERenderer.DrawItemHeader;
var
  I: Integer;
  X: Single;
begin
  FillBox(ML, FTop, CW, 6, clGrayBar);
  Frame(ML, FTop, CW, 6, 0.2, clGraySoft);
  X := ML;
  for I := 0 to 9 do
  begin
    if I > 0 then
      VLine(X, FTop, 6, 0.15, clGraySoft);
    if (I = 0) or (I = 3) or (I = 4) or (I = 5) or (I = 6) then
      TxtCenter(ITEM_CAPS[I], X + ITEM_W[I] / 2, FTop + 4.1, 4, True, clGrayText)
    else if (I >= 7) then
      TxtRight(ITEM_CAPS[I], X + ITEM_W[I] - 1, FTop + 4.1, 4, True, clGrayText)
    else
      Txt(ITEM_CAPS[I], X + 1, FTop + 4.1, 4, True, clGrayText);
    X := X + ITEM_W[I];
  end;
  FTop := FTop + 6;
end;

procedure TDANFERenderer.DrawItens;
var
  I, K, NLin: Integer;
  Linhas: TStringList;
  X, RH: Single;
  Desc: UTF8String;
begin
  SectionBar('DADOS DOS PRODUTOS / SERVIÇOS');
  DrawItemHeader;

  if FData.ItemCount = 0 then
  begin
    RH := 7;
    EnsureSpace(RH);
    Frame(ML, FTop, CW, RH);
    Txt('Nenhum item informado no XML.', ML + 2, FTop + 4.6, 7, False, clGrayText);
    FTop := FTop + RH;
    Exit;
  end;

  Linhas := TStringList.Create;
  try
    for I := 0 to FData.ItemCount - 1 do
    begin
      Linhas.Clear;
      WrapText(FData.Itens[I].Descricao, ITEM_W[2] - 3, 7, False, Linhas);
      if Linhas.Count = 0 then
        Linhas.Add('');
      if Linhas.Count > 2 then
      begin
        Linhas[1] := string(Fit(UTF8String(Linhas[1]), ITEM_W[2] - 3, 7, False));
        while Linhas.Count > 2 do
          Linhas.Delete(Linhas.Count - 1);
      end;
      NLin := Linhas.Count;
      RH := 4.6 + (NLin - 1) * 3.2;
      if RH < 7 then
        RH := 7;
      if FTop + RH > CONTENT_BOTTOM then
      begin
        NewPage;
        DrawItemHeader;
        if FTop + RH > CONTENT_BOTTOM then
          RH := CONTENT_BOTTOM - FTop; // proteção contra página impossível
      end;

      Frame(ML, FTop, CW, RH);
      X := ML;
      for K := 0 to 9 do
      begin
        if K > 0 then
          VLine(X, FTop, RH, 0.15, clGraySoft);
        X := X + ITEM_W[K];
      end;

      // conteúdo
      X := ML;
      TxtCenter(IntToStr(I + 1), X + ITEM_W[0] / 2, FTop + 4.6, 6, False, clGrayText);
      X := X + ITEM_W[0];
      Txt(Fit(FData.Itens[I].Codigo, ITEM_W[1] - 2, 6, False), X + 1, FTop + 4.6, 6, False);
      X := X + ITEM_W[1];
      for K := 0 to NLin - 1 do
        Txt(UTF8String(Linhas[K]), X + 1, FTop + 4.6 + K * 3.2, 7, False);
      X := X + ITEM_W[2];
      TxtCenter(FData.Itens[I].NCM, X + ITEM_W[3] / 2, FTop + 4.6, 6, False);
      X := X + ITEM_W[3];
      TxtCenter(FData.Itens[I].CFOP, X + ITEM_W[4] / 2, FTop + 4.6, 6, False);
      X := X + ITEM_W[4];
      TxtCenter(FData.Itens[I].CST, X + ITEM_W[5] / 2, FTop + 4.6, 6, False);
      X := X + ITEM_W[5];
      TxtCenter(FData.Itens[I].Unidade, X + ITEM_W[6] / 2, FTop + 4.6, 6, False);
      X := X + ITEM_W[6];
      TxtRight(FormatarQtd(FData.Itens[I].Quantidade), X + ITEM_W[7] - 1,
        FTop + 4.6, 6, False);
      X := X + ITEM_W[7];
      TxtRight(FormatarDec(FData.Itens[I].ValorUnitario, 4), X + ITEM_W[8] - 1,
        FTop + 4.6, 6, False);
      X := X + ITEM_W[8];
      TxtRight(FormatarValor(FData.Itens[I].ValorTotal), X + ITEM_W[9] - 1,
        FTop + 4.6, 6, True);

      FTop := FTop + RH;
    end;
  finally
    Linhas.Free;
  end;
end;

procedure TDANFERenderer.DrawTotais;
var
  T, CellW, H: Single;
  Rows: array[0..2] of array[0..3] of UTF8String;
  Vals: array[0..2] of array[0..3] of UTF8String;
  R, C: Integer;
begin
  SectionBar('CÁLCULO DO IMPOSTO');
  EnsureSpace(20);
  T := FTop;
  H := 6;
  CellW := 33;

  Rows[0][0] := 'BASE CÁLC. ICMS';       Vals[0][0] := FormatarValor(FData.TotBC);
  Rows[0][1] := 'VALOR ICMS';            Vals[0][1] := FormatarValor(FData.TotICMS);
  Rows[0][2] := 'BASE ICMS ST';          Vals[0][2] := FormatarValor(FData.TotBCST);
  Rows[0][3] := 'VALOR ICMS ST';         Vals[0][3] := FormatarValor(FData.TotST);
  Rows[1][0] := 'VALOR DOS PRODUTOS';    Vals[1][0] := FormatarValor(FData.TotProd);
  Rows[1][1] := 'VALOR DO FRETE';        Vals[1][1] := FormatarValor(FData.TotFrete);
  Rows[1][2] := 'VALOR DO SEGURO';       Vals[1][2] := FormatarValor(FData.TotSeg);
  Rows[1][3] := 'DESCONTO';              Vals[1][3] := FormatarValor(FData.TotDesc);
  Rows[2][0] := 'OUTRAS DESPESAS';       Vals[2][0] := FormatarValor(FData.TotOutro);
  Rows[2][1] := 'VALOR DO IPI';          Vals[2][1] := FormatarValor(FData.TotIPI);
  Rows[2][2] := 'VALOR DO PIS';          Vals[2][2] := FormatarValor(FData.TotPIS);
  Rows[2][3] := 'VALOR DO COFINS';       Vals[2][3] := FormatarValor(FData.TotCOFINS);

  for R := 0 to 2 do
    for C := 0 to 3 do
      Cell(ML + C * CellW, T + R * H, CellW, H, Rows[R][C], Vals[R][C], False, 7, True);

  // caixa do total
  Frame(ML + 132, T, 62, 18, 0.4, clBlack);
  TxtCenter('VALOR TOTAL DA NOTA', ML + 163, T + 4.4, 5, False, clGrayText);
  TxtRight(FormatarMoeda(FData.TotNF), ML + 192, T + 12.9, 13, True);
  if FData.TotTrib > 0 then
    TxtRight('Trib. aprox.: ' + FormatarMoeda(FData.TotTrib), ML + 192, T + 16.9, 5,
      False, clGrayText);

  // valores desonerados / FCP, quando existirem
  FTop := T + 18;
end;

procedure TDANFERenderer.DrawTransporte;
var
  T: Single;
  Peso: UTF8String;
begin
  SectionBar('TRANSPORTE / VOLUMES');
  EnsureSpace(18);
  T := FTop;
  Cell(ML, T, 90, 9, 'TRANSPORTADORA', FData.TranspNome, False, 7);
  Cell(ML + 90, T, 60, 9, 'MODALIDADE DO FRETE', FData.FreteMod, False, 6);
  Cell(ML + 150, T, 44, 9, 'PLACA / UF', FData.VeicPlaca + '  ' + FData.VeicUF,
    False, 7);
  Cell(ML, T + 9, 90, 9, 'ENDEREÇO', FData.TranspEndereco, False, 6);
  Cell(ML + 90, T + 9, 60, 9, 'MUNICÍPIO / UF',
    FData.TranspCidade + '  ' + FData.TranspUF, False, 6);
  Peso := 'Peso bruto: ' + FormatarValor(FData.PesoBruto) + ' kg   ·   Peso líquido: ' +
    FormatarValor(FData.PesoLiquido) + ' kg';
  Cell(ML + 150, T + 9, 44, 9, 'PESOS', Peso, False, 5);
  FTop := T + 18;
end;

procedure TDANFERenderer.DrawInfo;
var
  Linhas: TStringList;
  Texto: UTF8String;
  I: Integer;
begin
  Texto := '';
  if FData.InfoFisco <> '' then
    Texto := 'Fisco: ' + FData.InfoFisco;
  if FData.InfoComplementar <> '' then
  begin
    if Texto <> '' then
      Texto := Texto + '   |   ';
    Texto := Texto + FData.InfoComplementar;
  end;
  if FData.Pagamento <> '' then
  begin
    if Texto <> '' then
      Texto := Texto + '   |   ';
    Texto := Texto + 'Pagamento: ' + FData.Pagamento;
    if FData.Troco <> '' then
      Texto := Texto + '   Troco: ' + FData.Troco;
  end;
  if Texto = '' then
    Exit;

  SectionBar('INFORMAÇÕES COMPLEMENTARES');
  Linhas := TStringList.Create;
  try
    WrapText(Texto, CW - 4, 6, False, Linhas);
    for I := 0 to Linhas.Count - 1 do
    begin
      EnsureSpace(4.2);
      Txt(UTF8String(Linhas[I]), ML + 2, FTop + 3.4, 6, False);
      FTop := FTop + 4.2;
    end;
  finally
    Linhas.Free;
  end;
end;

{ ------------------------------------------------------------------ render }

procedure TDANFERenderer.Render(const AFileName: string);
var
  Dir: string;
begin
  if AFileName = '' then
    raise EDANFEError.Create('Caminho do PDF não informado.');
  Dir := ExtractFilePath(AFileName);
  if (Dir <> '') and not DirectoryExists(Dir) then
    raise EDANFEError.Create('A pasta de destino não existe: ' + Dir);

  NewPage;
  DrawHeaderFirst;
  DrawEmitente;
  DrawDestinatario;
  DrawCobranca;
  DrawItens;
  DrawTotais;
  DrawTransporte;
  DrawInfo;

  try
    FPDF.SaveToFile(AFileName);
  except
    on E: Exception do
      raise EDANFEError.Create('Falha ao gravar o PDF: ' + E.Message);
  end;
end;

procedure GerarDANFE(AData: TNFeData; const AFileName: string);
var
  R: TDANFERenderer;
begin
  if AData = nil then
    raise EDANFEError.Create('Nenhuma nota fiscal carregada.');
  R := TDANFERenderer.Create(AData);
  try
    R.Render(AFileName);
  finally
    R.Free;
  end;
end;

end.
