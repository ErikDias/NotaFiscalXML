program NotaFiscalXML;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, Forms, uMain;

{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Title := 'NF-e XML para PDF';
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TFormMain, FormMain);
  Application.Run;
end.
