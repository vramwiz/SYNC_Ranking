unit Ranking_Style;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 設定の値型、プリセット、描画キャッシュが比較する外観を定義する。

interface

uses Ranking_Data;

const
  DEFAULT_TITLE = 'ランキング発表';
  DEFAULT_FONT = 'Yu Gothic UI';

type
  TRankingAspect = (raScene, raWide, raSquare, raPortrait);
  TRankingLayout = (rlList, rlColumns, rlFeatured, rlPodium);
  TRankingMark = (rmNone, rmCrown, rmMedal, rmTrophy, rmStar, rmLaurel, rmRibbon,
    rmEmblem, rmGem);
  TRankingBackground = (rbNone, rbSolid, rbGradient, rbTelevision, rbStage,
    rbGeometric, rbRays);
  TRankingReveal = (rrNone, rrSlide, rrSeal, rrFade, rrZoom, rrWipe, rrShutter,
    rrFlip, rrSpotlight, rrAll);
  TRankingPageMotion = (rpCut, rpHorizontal, rpVertical, rpFade, rpTurn);
  TRankingUnitMode = (ruNone, ruEach, ruCommon);
  TRankingPreset = (rsTelevision, rsSimple, rsCeremony, rsGame);
  TRankingColor = (rcTitle, rcRank, rcName, rcPoints, rcBorder, rcCard,
    rcGold, rcSilver, rcBronze, rcAccent, rcSeal, rcBackground);
  TRankingColors = array[TRankingColor] of Cardinal; // $RRGGBB
  TRankingText = (rtTitle, rtRank, rtName, rtPoints);
  TRankingSizes = array[TRankingText] of Integer;

  TRankingAppearance = record
    Title, Typeface, PointUnit: string;
    Aspect: TRankingAspect;
    Layout: TRankingLayout;
    Mark: TRankingMark;
    Background: TRankingBackground;
    UnitMode: TRankingUnitMode;
    BackgroundOpacity, PageSize: Integer;
    Colors: TRankingColors;
    Sizes: TRankingSizes;
    function SameBackground(const Other: TRankingAppearance): Boolean;
    function SamePage(const Other: TRankingAppearance): Boolean;
  end;

  TRankingSettings = record
    Memo, Json: string;
    Rank: Double;
    Order: TRankingOrder;
    Reveal: TRankingReveal;
    PageMotion: TRankingPageMotion;
    Appearance: TRankingAppearance;
  end;

// 色と関連する演出の初期値を返す。内容・現在順位・発表順は呼出側で維持する。
function RankingPreset(Preset: TRankingPreset): TRankingSettings;

// 明示された比率がシーン内に収まる最大の出力寸法を返す。
procedure FitRankingOutput(Aspect: TRankingAspect; var Width, Height: Integer);

implementation

uses System.Math;

const
  // 彩度の高い背景・順位帯に、白い行と濃い本文を重ねる。
  PALETTES: array[TRankingPreset] of TRankingColors = (
    ($25202A, $242028, $1F1B24, $29232E, $4AD0D0, $FFFEFC,
     $E9AE27, $A3A6AC, $CD855D, $FFE345, $FDE4ED, $F36A9C),
    ($20506C, $17465F, $182733, $244052, $8DCBE3, $FFFFFF,
     $A27E3E, $798A93, $92634D, $A9DCEE, $D8EFF8, $F5FAFD),
    ($FFFFFF, $302111, $221712, $35251C, $F8DF9C, $FFFEFA,
     $E1B33D, $BABDC2, $CF8852, $FFDD67, $FFF0C7, $B81420),
    ($35230C, $562B0A, $251D13, $483A29, $F3C458, $FFFDF6,
     $FFB21A, $90949C, $ED8C57, $F48924, $FFF0BF, $FFC738));
  PRESET_LAYOUT: array[TRankingPreset] of TRankingLayout =
    (rlColumns, rlList, rlList, rlFeatured);
  PRESET_MARK: array[TRankingPreset] of TRankingMark =
    (rmCrown, rmNone, rmMedal, rmCrown);
  PRESET_BACKGROUND: array[TRankingPreset] of TRankingBackground =
    (rbTelevision, rbSolid, rbStage, rbGeometric);
  PRESET_REVEAL: array[TRankingPreset] of TRankingReveal =
    (rrSlide, rrFade, rrSpotlight, rrAll);
  PRESET_MOTION: array[TRankingPreset] of TRankingPageMotion =
    (rpHorizontal, rpFade, rpTurn, rpVertical);

function RankingPreset(Preset: TRankingPreset): TRankingSettings;
begin
  Result := Default(TRankingSettings);
  Result.Memo := DEFAULT_MEMO;
  Result.Rank := 1;
  Result.Order := roBottomFirst;
  Result.Reveal := PRESET_REVEAL[Preset];
  Result.PageMotion := PRESET_MOTION[Preset];
  Result.Appearance.Title := DEFAULT_TITLE;
  Result.Appearance.Typeface := DEFAULT_FONT;
  Result.Appearance.PointUnit := 'pt';
  Result.Appearance.Layout := PRESET_LAYOUT[Preset];
  Result.Appearance.Mark := PRESET_MARK[Preset];
  Result.Appearance.Background := PRESET_BACKGROUND[Preset];
  Result.Appearance.UnitMode := ruEach;
  Result.Appearance.BackgroundOpacity := 100;
  Result.Appearance.PageSize := 10;
  Result.Appearance.Colors := PALETTES[Preset];
  Result.Appearance.Sizes[rtTitle] := 58;
  Result.Appearance.Sizes[rtRank] := 43;
  Result.Appearance.Sizes[rtName] := 36;
  Result.Appearance.Sizes[rtPoints] := 29;
end;

procedure FitRankingOutput(Aspect: TRankingAspect; var Width, Height: Integer);
var
  RatioWidth, RatioHeight: Integer;
begin
  if (Aspect = raScene) or (Width <= 0) or (Height <= 0) then Exit;
  case Aspect of
    raWide:
      begin
        RatioWidth := 16;
        RatioHeight := 9;
      end;
    raPortrait:
      begin
        RatioWidth := 9;
        RatioHeight := 16;
      end;
    else
      begin
        RatioWidth := 1;
        RatioHeight := 1;
      end;
  end;
  if Int64(Width) * RatioHeight > Int64(Height) * RatioWidth then
    Width := Max(1, Round(Height * (RatioWidth / RatioHeight)))
  else
    Height := Max(1, Round(Width * (RatioHeight / RatioWidth)));
end;

function TRankingAppearance.SameBackground(const Other: TRankingAppearance): Boolean;
begin
  Result := (Background = Other.Background) and
    (Colors[rcBackground] = Other.Colors[rcBackground]) and
    (Colors[rcAccent] = Other.Colors[rcAccent]);
end;

function TRankingAppearance.SamePage(const Other: TRankingAppearance): Boolean;
begin
  Result := (Title = Other.Title) and (Typeface = Other.Typeface) and
    (PointUnit = Other.PointUnit) and (Layout = Other.Layout) and (Mark = Other.Mark) and
    (Background = Other.Background) and (UnitMode = Other.UnitMode) and (PageSize = Other.PageSize);
  if not Result then Exit;
  for var Role := Low(TRankingColor) to rcSeal do
    if Colors[Role] <> Other.Colors[Role] then Exit(False);
  for var Role := Low(TRankingText) to High(TRankingText) do
    if Sizes[Role] <> Other.Sizes[Role] then Exit(False);
end;

end.
