unit Ranking_Design;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 出力の縦横比に合わせて見出し・順位帯・背景を設計座標で配置する。

interface

uses Winapi.GDIPAPI, Winapi.GDIPOBJ, Ranking_Data, Ranking_Style;

type
  TRankingCanvas = record
    Width, Height: Single;
    Margin, BodyTop, BodyBottom: Single;
    Wide, Tall: Boolean;
  end;

  TRankingCardKind = (ckRow, ckFeatured, ckPodium);
  TRankingCardDesign = record
    Box: TGPRectF;
    Kind: TRankingCardKind;
    SecondaryColumn: Boolean;
    Pedestal: Single;
  end;

// 短辺を720設計単位とし、同じ倍率で文字・画像を描画する。
function RankingCanvas(PixelWidth, PixelHeight: Integer; out Scale: Single): TRankingCanvas;

// StartRank は1始まり。上位3位の強調はページ内の位置から独立する。
function CardDesign(const Canvas: TRankingCanvas; Layout: TRankingLayout;
  StartRank, Count, Index: Integer): TRankingCardDesign;
procedure PaintBackground(G: TGPGraphics; const Canvas: TRankingCanvas; const Style: TRankingAppearance);
procedure PaintHeading(G: TGPGraphics; const Canvas: TRankingCanvas; const Style: TRankingAppearance;
  FirstRank, LastRank: Integer; ShowUnit: Boolean);
procedure PaintCard(G: TGPGraphics; const Design: TRankingCardDesign;
  const Style: TRankingAppearance; Rank: Integer; const Entry: TRankingEntry;
  ImageMode: Boolean; Image: TGPBitmap; Covered: Boolean);

implementation

uses System.Math, System.SysUtils, Ranking_Graphics, Ranking_Marks;

function RankingCanvas(PixelWidth, PixelHeight: Integer; out Scale: Single): TRankingCanvas;
begin
  Scale := Min(PixelWidth, PixelHeight) / 720;
  Result.Width := PixelWidth / Scale;
  Result.Height := PixelHeight / Scale;
  Result.Wide := Result.Width >= Result.Height * 1.33;
  Result.Tall := Result.Height > Result.Width * 1.15;
  Result.Margin := Min(64, Result.Width * 0.055);
  Result.BodyTop := 161;
  Result.BodyBottom := Result.Height - 65;
  if not Result.Wide then Result.BodyTop := 172;
  if Result.Tall then Result.BodyTop := 182;
end;

function CardDesign(const Canvas: TRankingCanvas; Layout: TRankingLayout;
  StartRank, Count, Index: Integer): TRankingCardDesign;
const
  PODIUM_COLUMN: array[0..2] of Integer = (1, 0, 2);
  PODIUM_STEP: array[0..2] of Integer = (69, 46, 24);
var
  TopCount, ColumnRows, Column, Row: Integer;
  X, Y, W, H, Span, Gap, ColumnGap, ColumnWidth, MaxRow, HeroHeight, PodiumHeight: Single;
begin
  Result := Default(TRankingCardDesign);
  X := Canvas.Margin;
  Y := Canvas.BodyTop;
  W := Canvas.Width - 2 * X;
  Span := Canvas.BodyBottom - Y;
  Gap := 7;
  ColumnGap := Min(24, W * 0.045);
  ColumnWidth := (W - ColumnGap) / 2;
  MaxRow := 86;
  if Canvas.Tall then
  begin
    Gap := 9;
    MaxRow := 120;
  end;
  TopCount := 0;
  if (Layout in [rlFeatured, rlPodium]) and (StartRank <= 3) then
    TopCount := Min(4 - StartRank, Count);

  if (Layout = rlFeatured) and (TopCount > 0) then
  begin
    if Canvas.Wide then
    begin
      if Index < TopCount then
      begin
        Result.Kind := ckFeatured;
        H := Min(158, (Span - (TopCount - 1) * 10) / TopCount);
        if TopCount = Count then
          Result.Box := MakeRect((Canvas.Width - Min(W, 720)) / 2,
            Y + Index * (H + 10), Min(W, 720), H)
        else
          Result.Box := MakeRect(X, Y + Index * (H + 10), ColumnWidth, H);
      end
      else
      begin
        H := Min(84, Span / (Count - TopCount) - Gap);
        Result.Box := MakeRect(X + ColumnWidth + ColumnGap,
          Y + (Index - TopCount) * (H + Gap), ColumnWidth, H);
      end;
    end
    else
    begin
      // 1列内で上位に多めの高さを割り当てる。
      H := Min(MaxRow, (Span - (Count - 1) * Gap) / (Count + TopCount * 0.48));
      HeroHeight := Min(158, H * 1.48);
      if Index < TopCount then
      begin
        Result.Kind := ckFeatured;
        Result.Box := MakeRect(X, Y + Index * (HeroHeight + Gap), W, HeroHeight);
      end
      else
        Result.Box := MakeRect(X, Y + TopCount * (HeroHeight + Gap) +
          (Index - TopCount) * (H + Gap), W, H);
    end;
    Exit;
  end;

  if TopCount > 0 then
  begin
    PodiumHeight := 232;
    if Canvas.Tall then PodiumHeight := 272;
    if not Canvas.Wide and not Canvas.Tall then PodiumHeight := 198;
    if Index < TopCount then
    begin
      Row := StartRank + Index - 1;
      ColumnGap := Min(18, W * 0.025);
      ColumnWidth := (W - 2 * ColumnGap) / 3;
      Result.Kind := ckPodium;
      Result.Pedestal := PODIUM_STEP[Row];
      Result.Box := MakeRect(X + PODIUM_COLUMN[Row] * (ColumnWidth + ColumnGap),
        Y + 3 + (69 - Result.Pedestal), ColumnWidth, PodiumHeight + Result.Pedestal);
      Exit;
    end;
    Y := Y + PodiumHeight + 89;
    Span := Canvas.BodyBottom - Y;
    Dec(Index, TopCount);
    Dec(Count, TopCount);
  end;

  // 正方形の表彰台では、下段を2列にして各行の高さを確保する。
  if (Layout = rlList) or (not Canvas.Wide and ((TopCount = 0) or Canvas.Tall)) then
  begin
    if Layout = rlList then Gap := Max(5, Gap - 2);
    H := Min(MaxRow, (Span + Gap) / Count - Gap);
    Result.Box := MakeRect(X, Y + Index * (H + Gap), W, H);
    Exit;
  end;

  ColumnRows := (Count + 1) div 2;
  Column := Index div ColumnRows;
  Row := Index mod ColumnRows;
  H := Min(MaxRow, Span / ColumnRows - Gap);
  Result.SecondaryColumn := (Layout = rlColumns) and (Column = 1);
  if Count = 1 then
    Result.Box := MakeRect((Canvas.Width - ColumnWidth) / 2, Y, ColumnWidth, H)
  else
    Result.Box := MakeRect(X + Column * (ColumnWidth + ColumnGap),
      Y + Row * (H + Gap), ColumnWidth, H);
end;

procedure PaintSparkle(G: TGPGraphics; X, Y, Radius: Single; Color: TGPColor);
var Inner: Single;
begin
  Inner := Radius * 0.15;
  FillShape(G, [MakePoint(X, Y - Radius), MakePoint(X + Inner, Y - Inner),
    MakePoint(X + Radius, Y), MakePoint(X + Inner, Y + Inner), MakePoint(X, Y + Radius),
    MakePoint(X - Inner, Y + Inner), MakePoint(X - Radius, Y), MakePoint(X - Inner, Y - Inner)], Color);
end;

procedure PaintBackground(G: TGPGraphics; const Canvas: TRankingCanvas; const Style: TRankingAppearance);
var
  Box: TGPRectF;
  Base, Secondary, Accent: Cardinal;
  Angle, Radius: Single;
  Origin, P1, P2: TGPPointF;

  function P(X, Y: Single): TGPPointF;
  begin
    Result := MakePoint(X * Canvas.Width / 1280, Y * Canvas.Height / 720);
  end;

  procedure SparkleAt(X, Y, Size: Single; Color: TGPColor);
  begin
    // 装飾の中心は幅に合わせるが、星の形は等方のまま描く。
    PaintSparkle(G, X * Canvas.Width / 1280, Y,
      Size * Min(1, Canvas.Width / 1280), Color);
  end;

begin
  if Style.Background = rbNone then Exit;
  Box := MakeRect(0.0, 0.0, Canvas.Width, Canvas.Height);
  Base := Style.Colors[rcBackground];
  Accent := Style.Colors[rcAccent];
  FillBox(G, Box, ColorAlpha(Base));
  case Style.Background of
    rbGradient:
      begin
        Secondary := MixColor(Base, Accent, 0.14);
        FillGradient(G, Box, ColorAlpha(Secondary), ColorAlpha(MixColor(Base, 0, 0.21)), 54);
      end;
    rbTelevision:
      FillShape(G, [P(0, 310), P(1280, 80), P(1280, 378), P(0, 608)],
        ColorAlpha(MixColor(Base, $FFFFFF, 0.20)));
    rbStage:
      begin
        FillShape(G, [P(0, 0), P(330, 0), P(78, 720), P(0, 720)],
          ColorAlpha(MixColor(Base, 0, 0.14)));
        FillShape(G, [P(1090, 0), P(1280, 0), P(1280, 720), P(913, 720)],
          ColorAlpha(MixColor(Base, 0, 0.08)));
        SparkleAt(138, 76, 26, ColorAlpha(Accent));
        SparkleAt(191, 54, 10, ColorAlpha(Accent));
        if Canvas.Wide then
        begin
          PaintSparkle(G, Canvas.Width - Canvas.Margin - 290, 78, 18, ColorAlpha(Accent));
          PaintSparkle(G, Canvas.Width - Canvas.Margin - 275, 45, 7, ColorAlpha(Accent));
        end
        else
        begin
          SparkleAt(1205, 78, 22, ColorAlpha(Accent));
          SparkleAt(1244, 47, 9, ColorAlpha(Accent));
        end;
      end;
    rbGeometric:
      begin
        FillShape(G, [P(0, 545), P(1080, 0), P(1280, 0), P(0, 645)],
          ColorAlpha(MixColor(Base, $FFFFFF, 0.28)));
        FillShape(G, [P(622, 720), P(1280, 390), P(1280, 720)],
          ColorAlpha(MixColor(Base, Accent, 0.26)));
        SparkleAt(1183, 39, 16, ColorAlpha($FFFFFF, 235));
        SparkleAt(1216, 22, 8, ColorAlpha($FFFFFF, 235));
      end;
    rbRays:
      begin
        Radius := Max(Canvas.Width, Canvas.Height) * 1.25;
        Origin := P(640, 417);
        for var I := 0 to 23 do
        begin
          Angle := I * Pi / 12;
          P1 := MakePoint(Origin.X + Radius * Cos(Angle), Origin.Y + Radius * Sin(Angle));
          P2 := MakePoint(Origin.X + Radius * Cos(Angle + 0.09), Origin.Y + Radius * Sin(Angle + 0.09));
          FillShape(G, [Origin, P1, P2], ColorAlpha(Accent, 34));
        end;
      end;
  end;
end;

procedure PaintHeading(G: TGPGraphics; const Canvas: TRankingCanvas; const Style: TRankingAppearance;
  FirstRank, LastRank: Integer; ShowUnit: Boolean);
var
  Accent: Cardinal;
  RangeText: string;
  TitleBox, RangeBox, UnitBox: TGPRectF;
  TitleAlignment: TStringAlignment;
  Left, Right, Width, TitleWidth, RangeWidth, RuleY: Single;
begin
  Accent := Style.Colors[rcAccent];
  Left := Canvas.Margin;
  Right := Canvas.Width - Left;
  Width := Right - Left;
  RangeWidth := Min(254, Width * 0.42);
  TitleWidth := Width;
  RuleY := Canvas.BodyTop - 21;
  if Canvas.Wide then
  begin
    TitleWidth := Width - RangeWidth - 64;
    RangeBox := MakeRect(Right - RangeWidth, 56.0, RangeWidth, 46.0);
  end
  else
    RangeBox := MakeRect(Right - RangeWidth, 109.0, RangeWidth, 36.0);

  TitleBox := MakeRect(Left + 19, 33.0, TitleWidth - 35, 80.0);
  if not Canvas.Wide then TitleBox.Y := 20;
  TitleAlignment := StringAlignmentNear;
  case Style.Background of
    rbTelevision:
      begin
        FillBox(G, MakeRect(Left, TitleBox.Y - 2, TitleWidth, 86.0),
          ColorAlpha(Style.Colors[rcCard]));
        FillBox(G, MakeRect(Left, TitleBox.Y - 2, 10.0, 86.0), ColorAlpha(Accent));
        FillBox(G, MakeRect(Left, TitleBox.Y + 81, TitleWidth, 3.0),
          ColorAlpha(Style.Colors[rcBorder]));
      end;
    rbStage:
      begin
        TitleBox.X := Left + 104;
        TitleBox.Width := TitleWidth - 137;
        if not Canvas.Wide then
        begin
          TitleBox.Width := Width - 208;
          RangeBox.X := (Canvas.Width - RangeWidth) / 2;
        end;
        TitleAlignment := StringAlignmentCenter;
        DrawLine(G, TitleBox.X, TitleBox.Y + 82, TitleBox.X + TitleBox.Width,
          TitleBox.Y + 82, 2, ColorAlpha(Accent, 200));
      end;
    rbGeometric:
      FillBox(G, MakeRect(Left + 4, TitleBox.Y + 79, Min(351, TitleWidth * 0.61), 6.0),
        ColorAlpha(Accent));
    else
      begin
        FillBox(G, MakeRect(Left, TitleBox.Y + 9, 5.0, 64.0), ColorAlpha(Accent));
        DrawLine(G, Left, RuleY, Right, RuleY, 2, ColorAlpha(Style.Colors[rcBorder]));
      end;
  end;
  DrawFittedText(G, Style.Title, Style.Typeface, TitleBox,
    Style.Sizes[rtTitle], ColorAlpha(Style.Colors[rcTitle]), TitleAlignment);
  if LastRank > 0 then
  begin
    RangeText := IntToStr(FirstRank) + '位';
    if FirstRank <> LastRank then RangeText := RangeText + ' – ' + IntToStr(LastRank) + '位';
    FillRoundBox(G, RangeBox, 3, ColorAlpha(Style.Colors[rcCard]));
    DrawFittedText(G, RangeText, Style.Typeface, InsetBox(RangeBox, 10, 0),
      Min(30, Style.Sizes[rtRank]), ColorAlpha(Style.Colors[rcRank]), StringAlignmentCenter);
  end;
  if ShowUnit then
  begin
    UnitBox := MakeRect(Right - RangeWidth, Canvas.Height - 49, RangeWidth, 30.0);
    FillRoundBox(G, UnitBox, 3, ColorAlpha(Style.Colors[rcCard]));
    DrawFittedText(G, '単位：' + Style.PointUnit, Style.Typeface, InsetBox(UnitBox, 10, 0),
      Min(23, Style.Sizes[rtPoints]), ColorAlpha(Style.Colors[rcPoints]), StringAlignmentCenter, False);
  end;
end;

procedure PaintImageSlot(G: TGPGraphics; const Box: TGPRectF; Image: TGPBitmap;
  const Style: TRankingAppearance);
var
  Factor, W, H, Cx, Cy, Icon: Single;
  Tint: TGPColor;
begin
  FillRoundBox(G, Box, 5, ColorAlpha(MixColor(Style.Colors[rcCard], Style.Colors[rcBorder], 0.20)));
  if Image = nil then
  begin
    Tint := ColorAlpha(MixColor(Style.Colors[rcBorder], Style.Colors[rcName], 0.35));
    Cx := Box.X + Box.Width / 2;
    Cy := Box.Y + Box.Height / 2;
    Icon := Min(22, Min(Box.Width, Box.Height) * 0.30);
    FillShape(G, [MakePoint(Cx - Icon, Cy + Icon * 0.5), MakePoint(Cx - Icon * 0.3, Cy - Icon * 0.34),
      MakePoint(Cx + Icon * 0.1, Cy + Icon * 0.08), MakePoint(Cx + Icon * 0.46, Cy - Icon * 0.13),
      MakePoint(Cx + Icon, Cy + Icon * 0.5)], Tint);
    FillOval(G, MakeRect(Cx + Icon * 0.24, Cy - Icon * 0.61, Icon * 0.36, Icon * 0.36), Tint);
    Exit;
  end;
  Factor := Min((Box.Width - 2) / Image.GetWidth, (Box.Height - 2) / Image.GetHeight);
  W := Image.GetWidth * Factor;
  H := Image.GetHeight * Factor;
  DrawLayer(G, Image, MakeRect(Box.X + (Box.Width - W) / 2,
    Box.Y + (Box.Height - H) / 2, W, H));
end;

procedure PaintSeal(G: TGPGraphics; const Box: TGPRectF; const Style: TRankingAppearance);
var
  State: GraphicsState;
  Color: Cardinal;
  W: Single;
begin
  Color := Style.Colors[rcSeal];
  FillRoundBox(G, Box, 7, ColorAlpha(Color));
  State := G.Save;
  try
    G.SetClip(InsetBox(Box, 8, 3), CombineModeIntersect);
    var X := Box.X - Box.Height;
    while X < Box.X + Box.Width do
    begin
      DrawLine(G, X, Box.Y + Box.Height, X + Box.Height, Box.Y,
        1, ColorAlpha(Style.Colors[rcAccent], 75));
      X := X + 20;
    end;
  finally
    G.Restore(State);
  end;
  W := Min(Box.Width * 0.72, 126);
  FillRoundBox(G, MakeRect(Box.X + (Box.Width - W) / 2,
    Box.Y + Box.Height * 0.14, W, Box.Height * 0.72), 6, ColorAlpha(Color));
  DrawFittedText(G, '未発表', Style.Typeface, InsetBox(Box, 4, 0), 23,
    ColorAlpha(Style.Colors[rcName]), StringAlignmentCenter);
end;

procedure PaintCard(G: TGPGraphics; const Design: TRankingCardDesign;
  const Style: TRankingAppearance; Rank: Integer; const Entry: TRankingEntry;
  ImageMode: Boolean; Image: TGPBitmap; Covered: Boolean);
var
  Box, Badge, RankBox, MarkBox, Area, NameBox, PointsBox, ImageBox: TGPRectF;
  Border, Base, Band, MedalColor: Cardinal;
  Height, ChipWidth, ImageWidth, PointWidth, MarkSize, TextScale, Radius: Single;
  Points, RankText: string;
  HasMark, InlineMark: Boolean;
  Alignment: TStringAlignment;
begin
  Height := Design.Box.Height - Design.Pedestal;
  Box := MakeRect(1.0, 1.0, Design.Box.Width - 2, Height - 2);
  Base := Style.Colors[rcCard];
  Border := Style.Colors[rcBorder];
  Band := Style.Colors[rcAccent];
  if Design.SecondaryColumn then Band := Border;
  Radius := 5;
  case Style.Layout of
    rlList:
      begin
        Band := MixColor(Base, Band, 0.73);
        if not Odd(Rank) then Base := MixColor(Base, Border, 0.54);
        Radius := 0;
      end;
    rlColumns:
      begin
        Border := Band;
        Band := MixColor(Base, Band, 0.86);
        Radius := 2;
      end;
    else Band := MixColor(Base, Band, 0.27);
  end;

  HasMark := (Rank <= 3) and (Style.Mark <> rmNone) and not Covered;
  InlineMark := HasMark and (Style.Mark in [rmCrown, rmMedal]);
  MedalColor := Style.Colors[rcAccent];
  if Rank <= 3 then MedalColor := Style.Colors[TRankingColor(Ord(rcGold) + Rank - 1)];

  if Design.Pedestal > 0 then
  begin
    FillBox(G, MakeRect(17.0, Height - 6, Box.Width - 32, Design.Pedestal + 5),
      ColorAlpha(MixColor(Base, MedalColor, 0.32)));
    FillBox(G, MakeRect(17.0, Height - 2, Box.Width - 32, 3.0), ColorAlpha(MedalColor));
  end;
  FillRoundBox(G, Box, Radius, ColorAlpha(Border));
  FillRoundBox(G, InsetBox(Box, 1, 1), Max(0, Radius - 1), ColorAlpha(Base));

  Points := Entry.Points;
  if (Points <> '') and (Style.UnitMode = ruEach) and (Style.PointUnit <> '') then
    Points := Points + ' ' + Style.PointUnit;
  RankText := IntToStr(Rank);
  TextScale := 1;
  Alignment := StringAlignmentNear;
  case Design.Kind of
    ckPodium:
      begin
        TextScale := 1.12;
        Badge := MakeRect(15.0, 11.0, Min(101, Box.Width * 0.46), 50.0);
        MarkBox := MakeRect(Box.Width - 60, 11.0, 45.0, 45.0);
        Area := MakeRect(22.0, 65.0, Box.Width - 42, Height - 80);
        NameBox := Area;
        if ImageMode then
        begin
          ImageBox := Area;
          ImageBox.Height := Area.Height * 0.58;
          NameBox.Y := Area.Y + ImageBox.Height + 5;
          NameBox.Height := Area.Height - ImageBox.Height - 5;
        end;
        Alignment := StringAlignmentCenter;
      end;
    ckFeatured:
      begin
        TextScale := 1.2;
        Badge := MakeRect(2.0, 2.0, 118.0, Height - 4);
        MarkSize := Min(56, Badge.Height * 0.48);
        MarkBox := MakeRect(Badge.X + (Badge.Width - MarkSize) / 2, 8.0, MarkSize, MarkSize);
        Area := MakeRect(140.0, 11.0, Box.Width - 156, Height - 22);
        NameBox := Area;
        if ImageMode then
        begin
          ImageBox := MakeRect(Area.X, Area.Y, Area.Width * 0.40, Area.Height);
          NameBox.X := Area.X + ImageBox.Width + 12;
          NameBox.Width := Area.Width - ImageBox.Width - 12;
        end;
      end;
    else
      begin
        ChipWidth := EnsureRange(Height * 1.18, 58, 92);
        Badge := MakeRect(2.0, 2.0, ChipWidth, Height - 4);
        MarkSize := Min(35, Height - 10);
        MarkBox := MakeRect(Badge.X + Badge.Width + 4, (Height - MarkSize) / 2, MarkSize, MarkSize);
        Area := MakeRect(Badge.X + Badge.Width + 14, 5.0, Box.Width - Badge.Width - 30, Height - 10);
        if HasMark and not InlineMark then
        begin
          Area.X := Area.X + MarkSize;
          Area.Width := Area.Width - MarkSize;
        end;
        NameBox := Area;
        if ImageMode then
        begin
          ImageWidth := Min(Height * 1.27, Box.Width * 0.19);
          ImageBox := MakeRect(Area.X, Area.Y, ImageWidth, Area.Height);
          NameBox.X := NameBox.X + ImageWidth + 11;
          NameBox.Width := NameBox.Width - ImageWidth - 11;
        end;
      end;
  end;

  PointsBox := NameBox;
  if Points <> '' then
    if Design.Kind = ckRow then
    begin
      PointWidth := Min(NameBox.Width * 0.43, 226);
      NameBox.Width := NameBox.Width - PointWidth - 8;
      PointsBox.X := Area.X + Area.Width - PointWidth;
      PointsBox.Width := PointWidth;
    end
    else
    begin
      NameBox.Height := NameBox.Height * 0.61;
      PointsBox.Y := NameBox.Y + NameBox.Height;
      PointsBox.Height := PointsBox.Height - NameBox.Height;
    end;

  RankBox := InsetBox(Badge, 4, 0);
  if InlineMark then
  begin
    if Style.Mark = rmCrown then
      Band := MixColor(Base, Band, 0.18);
    if Design.Kind = ckFeatured then MarkSize := Min(102, Badge.Height - 14)
    else MarkSize := Min(Badge.Width - 8, Badge.Height - 3);
    MarkBox := MakeRect(Badge.X + (Badge.Width - MarkSize) / 2,
      Badge.Y + (Badge.Height - MarkSize) / 2, MarkSize, MarkSize);
    RankBox := MarkBox;
    if Style.Mark = rmCrown then
      RankBox := MakeRect(MarkBox.X, MarkBox.Y + MarkSize * 0.30, MarkSize, MarkSize * 0.51);
  end
  else if HasMark and (Design.Kind = ckFeatured) then
  begin
    RankBox.Y := MarkBox.Y + MarkBox.Height;
    RankBox.Height := Badge.Y + Badge.Height - RankBox.Y;
  end;

  FillRoundBox(G, Badge, Max(0, Radius - 1), ColorAlpha(Band));
  if HasMark then DrawRankingMark(G, Style.Mark, Rank, MarkBox, MedalColor);
  DrawFittedText(G, RankText, Style.Typeface, RankBox, Style.Sizes[rtRank] * TextScale,
    ColorAlpha(Style.Colors[rcRank]), StringAlignmentCenter);
  if Covered then
  begin
    PaintSeal(G, Area, Style);
    Exit;
  end;
  if ImageMode then PaintImageSlot(G, ImageBox, Image, Style);
  DrawFittedText(G, Entry.Name, Style.Typeface, NameBox, Style.Sizes[rtName] * TextScale,
    ColorAlpha(Style.Colors[rcName]), Alignment);
  if Design.Kind = ckRow then Alignment := StringAlignmentFar;
  DrawFittedText(G, Points, Style.Typeface, PointsBox, Style.Sizes[rtPoints] * TextScale,
    ColorAlpha(Style.Colors[rcPoints]), Alignment);
end;

end.
