unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  Process, FileUtil,
  Windows,
  GraphType, FPImage, IntfGraphics, FPCanvas;

type

  { TForm1 }

  TForm1 = class(TForm)
    ButtonReload: TButton;
    ButtonRun: TButton;
    ButtonOpenImage: TButton;
    ButtonSelGmicDir: TButton;
    ComboBoxGmicCommand: TComboBox;
    EditGmicPath: TEdit;
    EditFilePath: TEdit;
    Image1: TImage;
    Label1: TLabel;
    Label2: TLabel;
    Memo1: TMemo;
    OpenDialog1: TOpenDialog;
    Panel1: TPanel;
    SelectDirectoryDialog1: TSelectDirectoryDialog;
    procedure ButtonReloadClick(Sender: TObject);
    procedure ButtonRunClick(Sender: TObject);
    procedure ButtonOpenImageClick(Sender: TObject);
    procedure ButtonSelGmicDirClick(Sender: TObject);
  private
    procedure RunGmicPipe;
    function BitmapToGmicRaw(ABmp: Graphics.TBitmap): TBytes;
    function BitmapToGmicRawFast(ABmp: Graphics.TBitmap): TBytes;
    function BitmapToGmicRawIntf(ABmp: Graphics.TBitmap): TBytes;
    procedure GmicRawToBitmap(const AData: TBytes; ABmp: Graphics.TBitmap);
    procedure GmicRawToBitmapFast(const AData: TBytes; ABmp: Graphics.TBitmap);
    procedure GmicRawToBitmapIntf(const AData: TBytes; ABmp: Graphics.TBitmap);
  public

  end;

var
  Form1: TForm1;

implementation

{$WARN 5044 off : Symbol "ScanLine" is not portable}

{$R *.lfm}

{ TForm1 }

{ 画像を開く }
procedure TForm1.ButtonOpenImageClick(Sender: TObject);
begin
  OpenDialog1.Filter :=
    'Image Files|*.png;*.bmp;*.jpg;*.jpeg|All Files|*.*';
  OpenDialog1.FilterIndex := 1;

  if OpenDialog1.Execute then
  begin
    EditFilePath.Text := OpenDialog1.FileName;

    // TImageに画像を読み込む
    Image1.Picture.LoadFromFile(OpenDialog1.FileName);
    image1.Stretch := True;
    Image1.Proportional := True;
  end;
end;

{ 画像を再読み込み }
procedure TForm1.ButtonReloadClick(Sender: TObject);
begin
  // TImageに画像を読み込む
  Image1.Picture.LoadFromFile(EditFilePath.Text);
  image1.Stretch := True;
  Image1.Proportional := True;
end;

{ gmic CLI の場所を指定 }
procedure TForm1.ButtonSelGmicDirClick(Sender: TObject);
begin
  if SelectDirectoryDialog1.Execute then
  begin
    EditGmicPath.Text := SelectDirectoryDialog1.FileName;
  end;
end;

{ ---------------------------------------- }
{ 実行ボタンを押された時の処理 }
procedure TForm1.ButtonRunClick(Sender: TObject);
var
  CurrentPath: string;
  NewPath: string;
begin
  if Image1.Picture.Graphic = nil then
  begin
    // 画像ファイルがまだ読み込まれていない
    ShowMessage('No image loaded. Please open an image file.');
    Exit;
  end;

  if EditFilePath.Text = '' then
  begin
    // 画像ファイルのパス指定が空
    ShowMessage('Not found image path. Please open an image file.');
    Exit;
  end;

  // 一時的に環境変数PATHの先頭に gmic CLI の場所を追加する
  NewPath := EditGmicPath.Text;
  CurrentPath := SysUtils.GetEnvironmentVariable('PATH');
  if Pos(NewPath, CurrentPath) = 0 then
  begin
    // PATHの中に gmic CLI の場所が見つからない時だけ追加処理をする
    CurrentPath := NewPath + ';' + CurrentPath;
    if not (SetEnvironmentVariable('PATH', PChar(CurrentPath))) then
    begin
      // PATHの更新に失敗
      ShowMessage('Error: PATH update failed.');
      Exit;
    end;
  end;

  if FindDefaultExecutablePath('gmic.exe') = '' then
  begin
    // gmic.exe が見つからない
    ShowMessage('Error: Not found gmic.exe.');
    Exit;
  end;

  // gmic を呼び出して処理させる
  RunGmicPipe;
end;

{ gmic を呼び出してフィルタ処理をさせる }
procedure TForm1.RunGmicPipe;
var
  RawData, Buffer: TBytes;
  GmicProcess: TProcess;
  WorkBmp: Graphics.TBitmap;
  imgW, imgH: integer;
  DataSize: integer;
  CurrentRead: integer;
  TotalRead: integer;
  CmdPart: string;
  CmdList: TStringList;
begin
  RawData := nil;
  Buffer := nil;
  CurrentRead := 0;
  TotalRead := 0;

  // 画像が指定されてない時は何もせずに戻る
  if not Assigned(Image1.Picture.Graphic) then Exit;

  // マウスカーソルを砂時計にして、実行ボタンを無効化
  Screen.Cursor := crHourGlass;
  ButtonRun.Enabled := False;

  WorkBmp := Graphics.TBitmap.Create;
  try
    WorkBmp.Assign(Image1.Picture.Graphic);
    imgW := WorkBmp.Width;
    imgH := WorkBmp.Height;
    DataSize := imgW * imgH * 3;

    // gmic に渡すための画像ベタデータを取得
    // RawData := BitmapToGmicRaw(WorkBmp);
    // RawData := BitmapToGmicRawFast(WorkBmp);
    RawData := BitmapToGmicRawIntf(WorkBmp);

    // G'MIC 実行
    GmicProcess := TProcess.Create(nil);
    try
      GmicProcess.Executable := 'gmic.exe';

      // 引数を一つずつ「トークン」として追加していく
      GmicProcess.Parameters.Clear; // 念のため初期化

      // 入力ファイル(rawデータ)の指定
      // rawデータなので画像情報が含まれていない
      // 画像幅、高さ、枚数、チャンネル数(RGB=3)を指定する必要がある
      GmicProcess.Parameters.Add('input');
      GmicProcess.Parameters.Add(Format('-.raw,uint8,%d,%d,1,3', [imgW, imgH]));

      // ユーザーが入力した gmicコマンドをスペースで分解して追加
      CmdList := TStringList.Create;
      try
        CmdList.Delimiter := ' ';
        CmdList.DelimitedText := ComboBoxGmicCommand.Text;
        for CmdPart in CmdList do
          if CmdPart <> '' then GmicProcess.Parameters.Add(CmdPart);
      finally
        CmdList.Free;
      end;

      // 出力ファイル(rawデータ)の指定
      GmicProcess.Parameters.Add('output');
      GmicProcess.Parameters.Add('-.raw,uint8');

      GmicProcess.Options := [poUsePipes, poNoConsole];
      GmicProcess.Execute;

      // gmicの標準入力に向けて送信
      GmicProcess.Input.Write(RawData[0], Length(RawData));
      GmicProcess.CloseInput;

      // gmicの標準出力から結果を読み取る
      // データサイズ（DataSize）が分かっているので、その分だけ受信する
      SetLength(Buffer, DataSize);

      // G'MICの処理が終わるまで待機しつつ、データが来たら読み取るループ
      while GmicProcess.Running or (GmicProcess.Output.NumBytesAvailable > 0) do
      begin
        // stdoutを読み込み
        if GmicProcess.Output.NumBytesAvailable > 0 then
        begin
          // バッファの空きスペースに読み込む
          CurrentRead := GmicProcess.Output.Read(Buffer[TotalRead],
            DataSize - TotalRead);
          if CurrentRead > 0 then
          begin
            Inc(TotalRead, CurrentRead);
          end;
        end;

        // gmic CLI はstderrにメッセージを出力するのでその内容を読み込み
        // Memoの最後に追加する
        if GmicProcess.Stderr.NumBytesAvailable > 0 then
        begin
          with TStringStream.Create('') do
          try
            CopyFrom(GmicProcess.Stderr, GmicProcess.Stderr.NumBytesAvailable);
            Memo1.Lines.Append(DataString); // 1行ずつ追加
            Application.ProcessMessages;
            // 画面の更新を許可（フリーズ防止）
          finally
            Free;
          end;
        end;

        Sleep(10);
      end;

      // gmic CLI のメッセージ(stderr)を読み込み
      if GmicProcess.Stderr.NumBytesAvailable > 0 then
      begin
        with TStringStream.Create('') do
        try
          CopyFrom(GmicProcess.Stderr, GmicProcess.Stderr.NumBytesAvailable);
          Memo1.Lines.Add(DataString);
        finally
          Free;
        end;
      end;

      if GmicProcess.ExitCode = 0 then
      begin
        // 正常処理されたので TImage に結果画像を書き戻す
        // GmicRawToBitmap(Buffer, WorkBmp);
        // GmicRawToBitmapFast(Buffer, WorkBmp);
        GmicRawToBitmapIntf(Buffer, WorkBmp);
        Image1.Picture.Assign(WorkBmp);
        Memo1.Lines.Add('Done! gmic CLI ExitCode = ' + IntToStr(GmicProcess.ExitCode));
      end
      else
      begin
        // 正常処理されなかった
        Memo1.Lines.Add('Error : gmic CLI ExitCode = ' + IntToStr(GmicProcess.ExitCode));
      end;

      // 最新のログが見えるように Memo は末尾へスクロール
      Memo1.SelStart := Length(Memo1.Text);

    except
      on E: Exception do
      begin
        Memo1.Lines.Add('Error : ' + sLineBreak + E.ClassName + ': ' + E.Message);
        Memo1.SelStart := Length(Memo1.Text);
      end;
    end;
  finally
    // マウスカーソル形状を元に戻して、実行ボタンも有効化
    Screen.Cursor := crDefault;
    ButtonRun.Enabled := True;

    WorkBmp.Free;
    GmicProcess.Free;
  end;
end;

{ TImage(TBitmap) から G'MIC形式(RRR...GGG...BBB...)へ変換 }
function TForm1.BitmapToGmicRaw(ABmp: Graphics.TBitmap): TBytes;
var
  x, y, Idx: integer;
  imgW, imgH: integer;
  c: TColor;
  R_Off, G_Off, B_Off: integer;
  RawData: TBytes;
begin
  RawData := nil;
  imgW := ABmp.Width;
  imgH := ABmp.Height;
  SetLength(RawData, imgW * imgH * 3);

  R_Off := 0;
  G_Off := imgW * imgH;
  B_Off := imgW * imgH * 2;

  Idx := 0;
  for y := 0 to imgH - 1 do
    for x := 0 to imgW - 1 do
    begin
      c := ABmp.Canvas.Pixels[x, y];
      RawData[R_Off + Idx] := Red(c);
      RawData[G_Off + Idx] := Green(c);
      RawData[B_Off + Idx] := Blue(c);
      Inc(Idx);
    end;

  Result := RawData;
end;

type
  // 1ピクセル分のメモリ構造（Windowsのpf32bitはBGRA順）
  TRGBQuad = record
    b, g, r, a: byte;
  end;
  PRGBQuad = ^TRGBQuad;

{ TImage(TBitmap) から G'MIC形式へ変換。ScanLineで高速化。Windows上でのみ動作する }
function TForm1.BitmapToGmicRawFast(ABmp: Graphics.TBitmap): TBytes;
var
  x, y, imgW, imgH: integer;
  R_Off, G_Off, B_Off, Idx: integer;
  P: PRGBQuad;
  TempBmp: Graphics.TBitmap;
begin
  imgW := ABmp.Width;
  imgH := ABmp.Height;
  if (imgW <= 0) or (imgH <= 0) then Exit(nil);

  // 安全のために一時的なビットマップにコピーして「実体化」させる
  TempBmp := Graphics.TBitmap.Create;
  try
    TempBmp.PixelFormat := pf32bit;
    TempBmp.SetSize(imgW, imgH);
    // 元の画像をキャンバス経由でコピー（これで確実にピクセルが描画される）
    TempBmp.Canvas.Draw(0, 0, ABmp);

    SetLength(Result, imgW * imgH * 3);
    R_Off := 0;
    G_Off := imgW * imgH;
    B_Off := imgW * imgH * 2;

    for y := 0 to imgH - 1 do
    begin
      P := PRGBQuad(TempBmp.ScanLine[y]);
      Idx := y * imgW;
      for x := 0 to imgW - 1 do
      begin
        Result[R_Off + Idx] := P^.r;
        Result[G_Off + Idx] := P^.g;
        Result[B_Off + Idx] := P^.b;
        Inc(P);
        Inc(Idx);
      end;
    end;
  finally
    TempBmp.Free;
  end;
end;

{ TImage(TBitmap) から G'MIC形式へ変換。TLazIntfImageを使って移植性を高めた版 }
function TForm1.BitmapToGmicRawIntf(ABmp: Graphics.TBitmap): TBytes;
var
  IntfImg: TLazIntfImage;
  x, y: integer;
  imgW, imgH: integer;
  R_Off, G_Off, B_Off: integer;
  Idx: integer;
  CurColor: TFPColor; // Lazarus標準の16bit RGBA構造体
begin
  Result := nil;
  imgW := ABmp.Width;
  imgH := ABmp.Height;
  if (imgW <= 0) or (imgH <= 0) then Exit;

  // 1. TBitmapの内容を元にTLazIntfImageを作成
  IntfImg := TLazIntfImage.Create(0, 0);
  try
    // Bitmapの内容をIntfImgにコピー（形式変換も自動で行われる）
    IntfImg.LoadFromBitmap(ABmp.Handle, ABmp.MaskHandle);

    SetLength(Result, imgW * imgH * 3);
    R_Off := 0;
    G_Off := imgW * imgH;
    B_Off := imgW * imgH * 2;

    Idx := 0;
    for y := 0 to imgH - 1 do
    begin
      for x := 0 to imgW - 1 do
      begin
        // ピクセル情報取得（TFPColor型: 各チャンネル 0-65535）
        CurColor := IntfImg.Colors[x, y];

        // 3. 16bitから8bit(0-255)へ変換して格納
        Result[R_Off + Idx] := CurColor.red shr 8;
        Result[G_Off + Idx] := CurColor.green shr 8;
        Result[B_Off + Idx] := CurColor.blue shr 8;
        Inc(Idx);
      end;
    end;
  finally
    IntfImg.Free;
  end;
end;

{ G'MIC形式(RRR...GGG...BBB...) から TBitmap へ戻す }
procedure TForm1.GmicRawToBitmap(const AData: TBytes; ABmp: Graphics.TBitmap);
var
  x, y, Idx: integer;
  imgW, imgH: integer;
  R_Off, G_Off, B_Off: integer;
begin
  imgW := ABmp.Width;
  imgH := ABmp.Height;

  R_Off := 0;
  G_Off := imgW * imgH;
  B_Off := imgW * imgH * 2;

  Idx := 0;
  for y := 0 to imgH - 1 do
    for x := 0 to imgW - 1 do
    begin
      ABmp.Canvas.Pixels[x, y] :=
        RGBToColor(AData[R_Off + Idx], AData[G_Off + Idx], AData[B_Off + Idx]);
      Inc(Idx);
    end;
end;

{ G'MIC形式から TBitmap へ戻す。高速化版。Windows上でのみ動作する }
procedure TForm1.GmicRawToBitmapFast(const AData: TBytes; ABmp: Graphics.TBitmap);
var
  x, y, imgW, imgH: integer;
  R_Off, G_Off, B_Off, Idx: integer;
  P: PRGBQuad;
begin
  imgW := ABmp.Width;
  imgH := ABmp.Height;

  // データサイズが足りない場合は処理しない（安全策）
  if Length(AData) < (imgW * imgH * 3) then Exit;

  // 内部形式を32bitに固定し、メモリを実体化させる
  ABmp.PixelFormat := pf32bit;
  if ABmp.Handle = 0 then;

  R_Off := 0;
  G_Off := imgW * imgH;
  B_Off := imgW * imgH * 2;

  ABmp.BeginUpdate;
  try
    for y := 0 to imgH - 1 do
    begin
      P := PRGBQuad(ABmp.ScanLine[y]);
      Idx := y * imgW;

      for x := 0 to imgW - 1 do
      begin
        // G'MICの各プレーンから値を取り出し、Bitmapのメモリ(BGRA)に直接書き込む
        P^.r := AData[R_Off + Idx];
        P^.g := AData[G_Off + Idx];
        P^.b := AData[B_Off + Idx];
        P^.a := 255; // アルファ値（不透明）を明示的にセット

        Inc(P);
        Inc(Idx);
      end;
    end;
  finally
    ABmp.EndUpdate;
  end;
end;

{ G'MIC形式から TBitmap へ戻す。TLazIntfImage使用版 }
procedure TForm1.GmicRawToBitmapIntf(const AData: TBytes; ABmp: Graphics.TBitmap);
var
  IntfImg: TLazIntfImage;
  x, y: integer;
  imgW, imgH: integer;
  R_Off, G_Off, B_Off: integer;
  Idx: integer;
  CurColor: TFPColor;
begin
  imgW := ABmp.Width;
  imgH := ABmp.Height;
  if Length(AData) < (imgW * imgH * 3) then Exit;

  // TBitmapから現在の設定でインターフェース画像を作成
  IntfImg := ABmp.CreateIntfImage;
  try
    R_Off := 0;
    G_Off := imgW * imgH;
    B_Off := imgW * imgH * 2;

    Idx := 0;
    for y := 0 to imgH - 1 do
    begin
      for x := 0 to imgW - 1 do
      begin
        // 8bit(0-255)を16bit(0-65535)に変換
        CurColor.red := AData[R_Off + Idx] shl 8;
        CurColor.green := AData[G_Off + Idx] shl 8;
        CurColor.blue := AData[B_Off + Idx] shl 8;
        CurColor.alpha := 65535; // 不透明

        IntfImg.Colors[x, y] := CurColor;
        Inc(Idx);
      end;
    end;

    // 加工したデータを元のBitmapへ反映
    ABmp.LoadFromIntfImage(IntfImg);
  finally
    IntfImg.Free;
  end;
end;

end.
