unit Ranking_Graphics;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// GDI+ の合成・文字描画と AviUtl2 向けの RGBA 変換を担当する。

interface

uses Winapi.GDIPAPI, Winapi.GDIPOBJ, AviUtl2FilterTypes;

type
  TRankingPixels = TArray<TPIXEL_RGBA>;

// ホストの初期化/終了コールバックから呼ぶ。GDI+ は DLLMain で操作しない。
function StartRankingGraphics: Boolean;
procedure StopRankingGraphics;

function NewBitmap(Width, Height: Integer): TGPBitmap;
function BitmapGraphics(Bitmap: TGPBitmap): TGPGraphics;
function ColorAlpha(Color: Cardinal; Alpha: Byte = 255): TGPColor;
function MixColor(A, B: Cardinal; Weight: Single): Cardinal;
function OffsetBox(const Box: TGPRectF; DX, DY: Single): TGPRectF;
function InsetBox(const Box: TGPRectF; X, Y: Single): TGPRectF;
procedure FillBox(G: TGPGraphics; const Box: TGPRectF; Color: TGPColor);
procedure FillRoundBox(G: TGPGraphics; const Box: TGPRectF; Radius: Single; Color: TGPColor);
procedure FillOval(G: TGPGraphics; const Box: TGPRectF; Color: TGPColor);
procedure FillShape(G: TGPGraphics; const Points: array of TGPPointF; Color: TGPColor);
procedure DrawLine(G: TGPGraphics; X1, Y1, X2, Y2, Weight: Single; Color: TGPColor);
procedure FillGradient(G: TGPGraphics; const Box: TGPRectF;
  Color1, Color2: TGPColor; Angle: Single);
// 文字を一行で収める。縮小して入りきらない場合は末尾を省略する。
procedure DrawFittedText(G: TGPGraphics; const Text, Typeface: string;
  const Box: TGPRectF; Size: Single; Color: TGPColor;
  Alignment: TStringAlignment = StringAlignmentNear; Bold: Boolean = True);
// 呼出側が所有するビットマップを描画する。Opacity は 0..1。
procedure DrawLayer(G: TGPGraphics; Bitmap: TGPBitmap; const Box: TGPRectF;
  Opacity: Single = 1; Source: PGPRectF = nil);
procedure CopyRGBA(Bitmap: TGPBitmap; var Pixels: TRankingPixels);

implementation

uses System.SysUtils, System.Math, Winapi.Windows;

{$POINTERMATH ON}

var
  GraphicsToken: ULONG_PTR;

function StartRankingGraphics: Boolean;
var
  Input: TGdiplusStartupInput;
begin
  if GraphicsToken <> 0 then Exit(True);
  Input := Default(TGdiplusStartupInput);
  Input.GdiplusVersion := 1;
  Input.SuppressExternalCodecs := True;
  Result := GdiplusStartup(GraphicsToken, @Input, nil) = Ok;
end;

procedure StopRankingGraphics;
begin
  if GraphicsToken = 0 then Exit;
  GdiplusShutdown(GraphicsToken);
  GraphicsToken := 0;
end;

function NewBitmap(Width, Height: Integer): TGPBitmap;
begin
  Result := TGPBitmap.Create(Width, Height, PixelFormat32bppPARGB);
  if Result.GetLastStatus = Ok then Exit;
  Result.Free;
  raise EOutOfMemory.Create('Could not allocate ranking bitmap');
end;

function BitmapGraphics(Bitmap: TGPBitmap): TGPGraphics;
begin
  Result := TGPGraphics.Create(Bitmap);
  if Result.GetLastStatus <> Ok then
  begin
    Result.Free;
    raise EOutOfMemory.Create('Could not create ranking graphics');
  end;
  Result.SetSmoothingMode(SmoothingModeAntiAlias);
  Result.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  Result.SetInterpolationMode(InterpolationModeHighQualityBilinear);
  Result.SetPixelOffsetMode(PixelOffsetModeHalf);
end;

function ColorAlpha(Color: Cardinal; Alpha: Byte): TGPColor;
begin
  Result := (Color and $FFFFFF) or (Cardinal(Alpha) shl 24);
end;

function MixColor(A, B: Cardinal; Weight: Single): Cardinal;
var
  Shift, X, Y: Integer;
begin
  Result := 0;
  for var Channel := 0 to 2 do
  begin
    Shift := Channel * 8;
    X := (A shr Shift) and $FF;
    Y := (B shr Shift) and $FF;
    Result := Result or (Cardinal(Round(X + (Y - X) * Weight)) shl Shift);
  end;
end;

function OffsetBox(const Box: TGPRectF; DX, DY: Single): TGPRectF;
begin
  Result := MakeRect(Box.X + DX, Box.Y + DY, Box.Width, Box.Height);
end;

function InsetBox(const Box: TGPRectF; X, Y: Single): TGPRectF;
begin
  Result := MakeRect(Box.X + X, Box.Y + Y, Box.Width - 2 * X, Box.Height - 2 * Y);
end;

procedure FillBox(G: TGPGraphics; const Box: TGPRectF; Color: TGPColor);
var Brush: TGPSolidBrush;
begin
  if (Box.Width <= 0) or (Box.Height <= 0) then Exit;
  Brush := TGPSolidBrush.Create(Color);
  try
    G.FillRectangle(Brush, Box);
  finally
    Brush.Free;
  end;
end;

procedure FillRoundBox(G: TGPGraphics; const Box: TGPRectF; Radius: Single; Color: TGPColor);
var
  Path: TGPGraphicsPath;
  Brush: TGPSolidBrush;
  D: Single;
begin
  D := Min(Radius * 2, Min(Box.Width, Box.Height));
  if D <= 0 then
  begin
    FillBox(G, Box, Color);
    Exit;
  end;
  Path := TGPGraphicsPath.Create;
  try
    Path.AddArc(Box.X, Box.Y, D, D, 180, 90);
    Path.AddArc(Box.X + Box.Width - D, Box.Y, D, D, 270, 90);
    Path.AddArc(Box.X + Box.Width - D, Box.Y + Box.Height - D, D, D, 0, 90);
    Path.AddArc(Box.X, Box.Y + Box.Height - D, D, D, 90, 90);
    Path.CloseFigure;
    Brush := TGPSolidBrush.Create(Color);
    try
      G.FillPath(Brush, Path);
    finally
      Brush.Free;
    end;
  finally
    Path.Free;
  end;
end;

procedure FillOval(G: TGPGraphics; const Box: TGPRectF; Color: TGPColor);
var Brush: TGPSolidBrush;
begin
  Brush := TGPSolidBrush.Create(Color);
  try
    G.FillEllipse(Brush, Box);
  finally
    Brush.Free;
  end;
end;

procedure FillShape(G: TGPGraphics; const Points: array of TGPPointF; Color: TGPColor);
var Brush: TGPSolidBrush;
begin
  Brush := TGPSolidBrush.Create(Color);
  try
    G.FillPolygon(Brush, PGPPointF(@Points[0]), Length(Points));
  finally
    Brush.Free;
  end;
end;

procedure DrawLine(G: TGPGraphics; X1, Y1, X2, Y2, Weight: Single; Color: TGPColor);
var Pen: TGPPen;
begin
  Pen := TGPPen.Create(Color, Weight);
  try
    G.DrawLine(Pen, X1, Y1, X2, Y2);
  finally
    Pen.Free;
  end;
end;

procedure FillGradient(G: TGPGraphics; const Box: TGPRectF;
  Color1, Color2: TGPColor; Angle: Single);
var Brush: TGPLinearGradientBrush;
begin
  Brush := TGPLinearGradientBrush.Create(Box, Color1, Color2, Angle);
  try
    G.FillRectangle(Brush, Box);
  finally
    Brush.Free;
  end;
end;

procedure DrawFittedText(G: TGPGraphics; const Text, Typeface: string;
  const Box: TGPRectF; Size: Single; Color: TGPColor; Alignment: TStringAlignment; Bold: Boolean);
var
  Font: TGPFont;
  Format: TGPStringFormat;
  Brush: TGPSolidBrush;
  Measured: TGPRectF;
  Family: string;
  Weight: Integer;
  Scale: Single;

  function OpenFont: TGPFont;
  begin
    Result := TGPFont.Create(Family, Size, Weight, UnitPixel);
    if Result.GetLastStatus = Ok then Exit;
    Result.Free;
    Family := 'Segoe UI';
    Result := TGPFont.Create(Family, Size, Weight, UnitPixel);
  end;

begin
  if (Text = '') or (Box.Width < 1) or (Box.Height < 1) then Exit;
  Size := Min(Size, Box.Height * 0.80);
  Family := Typeface;
  Weight := FontStyleRegular;
  if Bold then Weight := FontStyleBold;
  Format := TGPStringFormat.Create(StringFormatFlagsNoWrap);
  try
    Format.SetAlignment(Alignment);
    Format.SetLineAlignment(StringAlignmentCenter);
    Font := OpenFont;
    try
      G.MeasureString(Text, Length(Text), Font, MakePoint(Single(0), Single(0)), Format, Measured);
      if Measured.Width > Box.Width then
      begin
        Scale := Box.Width / Measured.Width;
        Size := Max(Min(Size, 8), Size * Scale * 0.98);
        FreeAndNil(Font);
        Font := OpenFont;
      end;
      Format.SetTrimming(StringTrimmingEllipsisCharacter);
      Brush := TGPSolidBrush.Create(Color);
      try
        G.DrawString(Text, Length(Text), Font, Box, Format, Brush);
      finally
        Brush.Free;
      end;
    finally
      Font.Free;
    end;
  finally
    Format.Free;
  end;
end;

procedure DrawLayer(G: TGPGraphics; Bitmap: TGPBitmap; const Box: TGPRectF;
  Opacity: Single; Source: PGPRectF);
var
  Matrix: TColorMatrix;
  Attr: TGPImageAttributes;
  Crop: TGPRectF;
begin
  if (Bitmap = nil) or (Opacity <= 0) or (Box.Width <= 0) or (Box.Height <= 0) then Exit;
  Crop := MakeRect(Single(0), Single(0), Single(Bitmap.GetWidth), Single(Bitmap.GetHeight));
  if Source <> nil then Crop := Source^;
  Attr := TGPImageAttributes.Create;
  try
    Attr.SetWrapMode(WrapModeTileFlipXY);
    if Opacity < 1 then
    begin
      Matrix := Default(TColorMatrix);
      for var I := 0 to 4 do Matrix[I, I] := 1;
      Matrix[3, 3] := Opacity;
      Attr.SetColorMatrix(Matrix);
    end;
    G.DrawImage(Bitmap, Box, Crop.X, Crop.Y, Crop.Width, Crop.Height, UnitPixel, Attr);
  finally
    Attr.Free;
  end;
end;

procedure CopyRGBA(Bitmap: TGPBitmap; var Pixels: TRankingPixels);
var
  Bits: TBitmapData;
  Src, Dest: PCardinal;
  Width, Height: Integer;
begin
  Width := Bitmap.GetWidth;
  Height := Bitmap.GetHeight;
  SetLength(Pixels, Width * Height);
  if Bitmap.LockBits(MakeRect(0, 0, Width, Height), ImageLockModeRead,
    PixelFormat32bppARGB, Bits) <> Ok then
    raise EInvalidOp.Create('Could not read ranking bitmap');
  try
    Dest := PCardinal(@Pixels[0]);
    for var Y := 0 to Height - 1 do
    begin
      Src := PCardinal(PByte(Bits.Scan0) + NativeInt(Y) * Bits.Stride);
      for var X := 0 to Width - 1 do
      begin
        Dest^ := (Src^ and $FF00FF00) or ((Src^ and $FF) shl 16) or ((Src^ shr 16) and $FF);
        Inc(Src);
        Inc(Dest);
      end;
    end;
  finally
    Bitmap.UnlockBits(Bits);
  end;
end;

end.
