unit Ranking_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 各オブジェクトの描画キャッシュを保持し、順位状態から合成結果を生成する。

interface

uses
  System.Generics.Collections, Winapi.Windows, Winapi.GDIPAPI, Winapi.GDIPOBJ,
  Ranking_Data, Ranking_Style, Ranking_Graphics, Ranking_Design;

const
  MAX_RENDER_SIDE = 8192;
  MAX_RENDER_PIXELS = 16777216;

type
  TRankingRenderer = class
  private type
    TFileStamp = record
      Present: Boolean;
      Modified: TFileTime;
      SizeHigh, SizeLow: DWORD;
      class function Read(const Path: string): TFileStamp; static;
      function Equals(const Other: TFileStamp): Boolean;
    end;
    TImage = class
      Stamp: TFileStamp;
      Bitmap: TGPBitmap;
      destructor Destroy; override;
    end;
    TCard = record
      Design: TRankingCardDesign;
      Bounds: TGPRectF;
      Stamp: TFileStamp;
      Front, Covered: TGPBitmap;
    end;
    TPage = class
      Index, FirstRank: Integer;
      Heading, PageLayer: TGPBitmap;
      Cards: TArray<TCard>;
      LayerRank: Integer;
      LayerOrder: TRankingOrder;
      LayerReveal: TRankingReveal;
      destructor Destroy; override;
    end;
  private
    FWidth, FHeight: Integer;
    FScale: Single;
    FCanvas: TRankingCanvas;
    FSettings: TRankingSettings;
    FEntries: TRankingEntries;
    FImageMode, FHasSettings, FFrameValid: Boolean;
    FLastFrame: TRankingFrame;
    FBackground, FComposite: TGPBitmap;
    FPixels: TRankingPixels;
    FPages: array[0..1] of TPage;
    FImages: TObjectDictionary<string, TImage>;
    procedure ClearPages;
    procedure Prepare(Width, Height: Integer; const Settings: TRankingSettings);
    procedure DrawBackground(G: TGPGraphics);
    function GetPage(Index, KeepIndex: Integer): TPage;
    function ReadImage(const Path: string; const Stamp: TFileStamp): TGPBitmap;
    procedure CheckPageImages(Page: TPage);
    function GetCard(Page: TPage; Index: Integer; Covered: Boolean): TGPBitmap;
    procedure DrawReveal(G: TGPGraphics; Page: TPage; Index: Integer; Progress: Single);
    procedure DrawPage(G: TGPGraphics; Page: TPage; const State: TRankingFrame);
    function FrozenPage(Page: TPage; const State: TRankingFrame): TGPBitmap;
    procedure DrawTransition(G: TGPGraphics; OldPage, NewPage: TPage;
      const State: TRankingFrame);
  public
    constructor Create;
    destructor Destroy; override;
    // 戻り値は描画器が所有する連続 RGBA。コピーまたはアップロード後に次の描画を行う。
    function Render(Width, Height: Integer; const Settings: TRankingSettings): TRankingPixels;
  end;

implementation

uses System.Math, System.SysUtils;

function Ease(Value: Single): Single;
begin
  Result := Value * Value * (3 - 2 * Value);
end;

function SameFrame(const A, B: TRankingFrame): Boolean;
begin
  Result := (A.Page = B.Page) and (A.IncomingPage = B.IncomingPage) and
    (A.CompletedRank = B.CompletedRank) and (A.TargetRank = B.TargetRank) and
    (A.Reveal = B.Reveal) and (A.Transition = B.Transition);
end;

class function TRankingRenderer.TFileStamp.Read(const Path: string): TFileStamp;
var Attr: TWin32FileAttributeData;
begin
  Result := Default(TFileStamp);
  if (Path = '') or not GetFileAttributesExW(PWideChar(Path), GetFileExInfoStandard, @Attr) or
    ((Attr.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0) then Exit;
  Result.Present := True;
  Result.Modified := Attr.ftLastWriteTime;
  Result.SizeHigh := Attr.nFileSizeHigh;
  Result.SizeLow := Attr.nFileSizeLow;
end;

function TRankingRenderer.TFileStamp.Equals(const Other: TFileStamp): Boolean;
begin
  Result := (Present = Other.Present) and
    (Modified.dwLowDateTime = Other.Modified.dwLowDateTime) and
    (Modified.dwHighDateTime = Other.Modified.dwHighDateTime) and
    (SizeHigh = Other.SizeHigh) and (SizeLow = Other.SizeLow);
end;

destructor TRankingRenderer.TImage.Destroy;
begin
  Bitmap.Free;
  inherited;
end;

destructor TRankingRenderer.TPage.Destroy;
begin
  for var Card in Cards do
  begin
    Card.Front.Free;
    Card.Covered.Free;
  end;
  PageLayer.Free;
  Heading.Free;
  inherited;
end;

constructor TRankingRenderer.Create;
begin
  inherited;
  FImages := TObjectDictionary<string, TImage>.Create([doOwnsValues]);
end;

destructor TRankingRenderer.Destroy;
begin
  ClearPages;
  FImages.Free;
  FComposite.Free;
  FBackground.Free;
  inherited;
end;

procedure TRankingRenderer.ClearPages;
begin
  for var I := Low(FPages) to High(FPages) do
    FreeAndNil(FPages[I]);
end;

procedure TRankingRenderer.Prepare(Width, Height: Integer; const Settings: TRankingSettings);
var
  SizeChanged, DataChanged, NewImageMode: Boolean;
  Entries: TRankingEntries;
begin
  SizeChanged := (Width <> FWidth) or (Height <> FHeight);
  DataChanged := not FHasSettings or (FSettings.Json <> Settings.Json) or
    ((not FImageMode) and (FSettings.Memo <> Settings.Memo));
  if DataChanged then
  begin
    Entries := ReadImageRanking(Settings.Json);
    NewImageMode := Length(Entries) > 0;
    if not NewImageMode then Entries := ReadMemoRanking(Settings.Memo);
    FEntries := Entries;
    FImageMode := NewImageMode;
    if not FImageMode then FImages.Clear;
  end;
  if SizeChanged or not FHasSettings or
    not FSettings.Appearance.SameBackground(Settings.Appearance) then
  begin
    FreeAndNil(FBackground);
    FFrameValid := False;
  end;
  if SizeChanged or DataChanged or not FHasSettings or
    not FSettings.Appearance.SamePage(Settings.Appearance) then
  begin
    ClearPages;
    FFrameValid := False;
  end;
  if (FSettings.Order <> Settings.Order) or (FSettings.Reveal <> Settings.Reveal) or
    (FSettings.PageMotion <> Settings.PageMotion) or
    (FSettings.Appearance.BackgroundOpacity <> Settings.Appearance.BackgroundOpacity) then
    FFrameValid := False;

  if SizeChanged then
  begin
    FreeAndNil(FComposite);
    FWidth := Width;
    FHeight := Height;
    FCanvas := RankingCanvas(Width, Height, FScale);
  end;
  FSettings := Settings;
  FHasSettings := True;
end;

procedure TRankingRenderer.DrawBackground(G: TGPGraphics);
var
  Bitmap: TGPBitmap;
  Painter: TGPGraphics;
begin
  if (FSettings.Appearance.Background = rbNone) or
    (FSettings.Appearance.BackgroundOpacity = 0) then Exit;
  if FBackground = nil then
  begin
    Bitmap := NewBitmap(FWidth, FHeight);
    try
      Painter := BitmapGraphics(Bitmap);
      try
        Painter.ScaleTransform(FScale, FScale);
        PaintBackground(Painter, FCanvas, FSettings.Appearance);
      finally
        Painter.Free;
      end;
      FBackground := Bitmap;
    except
      Bitmap.Free;
      raise;
    end;
  end;
  DrawLayer(G, FBackground, MakeRect(0.0, 0.0, Single(FWidth), Single(FHeight)),
    FSettings.Appearance.BackgroundOpacity / 100);
end;

function TRankingRenderer.GetPage(Index, KeepIndex: Integer): TPage;
var
  Slot, Count, LastRank: Integer;
  HasPoints: Boolean;
  Design: TRankingCardDesign;
  G: TGPGraphics;
begin
  for var Page in FPages do
    if (Page <> nil) and (Page.Index = Index) then Exit(Page);
  Slot := 0;
  if (FPages[0] <> nil) and ((FPages[0].Index = KeepIndex) or (FPages[1] = nil)) then Slot := 1;
  FreeAndNil(FPages[Slot]);
  Result := TPage.Create;
  try
    Result.Index := Index;
    Result.FirstRank := Index * FSettings.Appearance.PageSize + 1;
    Count := Max(0, Min(FSettings.Appearance.PageSize, Length(FEntries) - Result.FirstRank + 1));
    LastRank := Result.FirstRank + Count - 1;
    SetLength(Result.Cards, Count);
    HasPoints := False;
    for var I := 0 to Count - 1 do
    begin
      Design := CardDesign(FCanvas, FSettings.Appearance.Layout, Result.FirstRank, Count, I);
      Result.Cards[I].Design := Design;
      Result.Cards[I].Bounds := MakeRect(Single(Round(Design.Box.X * FScale)),
        Single(Round(Design.Box.Y * FScale)), Single(Max(1, Round(Design.Box.Width * FScale))),
        Single(Max(1, Round(Design.Box.Height * FScale))));
      HasPoints := HasPoints or (FEntries[Result.FirstRank + I - 1].Points <> '');
    end;
    // 見出しの専用キャッシュは本文より背が低い。共通の単位は別領域へ置く。
    if HasPoints and (FSettings.Appearance.UnitMode = ruCommon) and
      (FSettings.Appearance.PointUnit <> '') then
      Result.Heading := NewBitmap(FWidth, FHeight)
    else
      Result.Heading := NewBitmap(FWidth, Max(1, Ceil((FCanvas.BodyTop - 12) * FScale)));
    G := BitmapGraphics(Result.Heading);
    try
      G.ScaleTransform(FScale, FScale);
      PaintHeading(G, FCanvas, FSettings.Appearance, Result.FirstRank, LastRank,
        HasPoints and (FSettings.Appearance.UnitMode = ruCommon) and
        (FSettings.Appearance.PointUnit <> ''));
    finally
      G.Free;
    end;
    FPages[Slot] := Result;
  except
    Result.Free;
    raise;
  end;
end;

function TRankingRenderer.ReadImage(const Path: string; const Stamp: TFileStamp): TGPBitmap;
const
  MAX_THUMB_SIDE = 1600;
  MAX_SOURCE_PIXELS = 67108864;
  MAX_CACHED_IMAGES = 24;
var
  Entry: TImage;
  Source: TGPBitmap;
  G: TGPGraphics;
  Width, Height: Cardinal;
  Scale: Single;
begin
  if not Stamp.Present then Exit(nil);
  if FImages.TryGetValue(Path, Entry) then
  begin
    if Entry.Stamp.Equals(Stamp) then Exit(Entry.Bitmap);
    FImages.Remove(Path);
  end;
  if FImages.Count >= MAX_CACHED_IMAGES then FImages.Clear;
  Entry := TImage.Create;
  try
    Entry.Stamp := Stamp;
    Source := TGPBitmap.Create(Path);
    try
      Width := Source.GetWidth;
      Height := Source.GetHeight;
      if (Source.GetLastStatus = Ok) and (Width > 0) and (Height > 0) and
        (Int64(Width) * Height <= MAX_SOURCE_PIXELS) then
      begin
        Scale := Min(1, MAX_THUMB_SIDE / Max(Width, Height));
        Entry.Bitmap := NewBitmap(Max(1, Round(Width * Scale)), Max(1, Round(Height * Scale)));
        G := BitmapGraphics(Entry.Bitmap);
        try
          if G.DrawImage(Source, 0, 0, Integer(Entry.Bitmap.GetWidth),
            Integer(Entry.Bitmap.GetHeight)) <> Ok then
            FreeAndNil(Entry.Bitmap);
        finally
          G.Free;
        end;
      end;
    finally
      Source.Free;
    end;
    Result := Entry.Bitmap;
    FImages.Add(Path, Entry);
  except
    Entry.Free;
    raise;
  end;
end;

procedure TRankingRenderer.CheckPageImages(Page: TPage);
var
  Path: string;
  Stamp: TFileStamp;
begin
  if not FImageMode or (Page = nil) then Exit;
  for var I := 0 to High(Page.Cards) do
  begin
    Path := FEntries[Page.FirstRank + I - 1].ImagePath;
    if Path = '' then Continue;
    Stamp := TFileStamp.Read(Path);
    if Page.Cards[I].Stamp.Equals(Stamp) then Continue;
    Page.Cards[I].Stamp := Stamp;
    FreeAndNil(Page.Cards[I].Front);
    FreeAndNil(Page.PageLayer);
    FFrameValid := False;
  end;
end;

function TRankingRenderer.GetCard(Page: TPage; Index: Integer; Covered: Boolean): TGPBitmap;
var
  Card: ^TCard;
  Entry: TRankingEntry;
  Slot: ^TGPBitmap;
  Bitmap, Image: TGPBitmap;
  G: TGPGraphics;
begin
  Card := @Page.Cards[Index];
  if Covered then Slot := @Card^.Covered else Slot := @Card^.Front;
  if Slot^ <> nil then Exit(Slot^);
  Entry := FEntries[Page.FirstRank + Index - 1];
  Image := nil;
  if FImageMode and not Covered then Image := ReadImage(Entry.ImagePath, Card^.Stamp);
  Bitmap := NewBitmap(Round(Card^.Bounds.Width), Round(Card^.Bounds.Height));
  try
    G := BitmapGraphics(Bitmap);
    try
      G.ScaleTransform(Card^.Bounds.Width / Card^.Design.Box.Width,
        Card^.Bounds.Height / Card^.Design.Box.Height);
      PaintCard(G, Card^.Design, FSettings.Appearance, Page.FirstRank + Index,
        Entry, FImageMode, Image, Covered);
    finally
      G.Free;
    end;
    Slot^ := Bitmap;
    Result := Bitmap;
  except
    Bitmap.Free;
    raise;
  end;
end;

procedure TRankingRenderer.DrawReveal(G: TGPGraphics; Page: TPage; Index: Integer;
  Progress: Single);
var
  Box, Clip: TGPRectF;
  Front: TGPBitmap;
  State: GraphicsState;
  K, Edge, W, H, Travel: Single;
  Path: TGPGraphicsPath;
begin
  if (Progress <= 0) or (FSettings.Reveal = rrNone) then Exit;
  Box := Page.Cards[Index].Bounds;
  Front := GetCard(Page, Index, False);
  K := Ease(Progress);
  State := G.Save;
  try
    case FSettings.Reveal of
      rrSlide:
        begin
          if Box.X + Box.Width * 0.5 > FWidth * 0.5 then
            Travel := FWidth - Box.X
          else
            Travel := -(Box.X + Box.Width);
          DrawLayer(G, Front, OffsetBox(Box, Travel * (1 - K), 0));
        end;
      rrSeal:
        begin
          Edge := Box.Width * K;
          Clip := MakeRect(Box.X, Box.Y, Edge, Box.Height);
          G.SetClip(Clip, CombineModeIntersect);
          DrawLayer(G, Front, Box);
          G.Restore(State);
          State := G.Save;
          Clip := MakeRect(Box.X + Edge, Box.Y, Box.Width - Edge, Box.Height);
          G.SetClip(Clip, CombineModeIntersect);
          DrawLayer(G, GetCard(Page, Index, True), Box);
          W := Min(25 * FScale, Clip.Width);
          if (W > 1) and (Clip.Height > 2) then
            FillShape(G, [MakePoint(Clip.X, Clip.Y + 1), MakePoint(Clip.X + W, Clip.Y + 1),
              MakePoint(Clip.X + W * 0.56, Clip.Y + Clip.Height * 0.8),
              MakePoint(Clip.X, Clip.Y + Clip.Height - 1)],
              ColorAlpha(FSettings.Appearance.Colors[rcSeal], 200));
          W := Min(14 * FScale, Clip.Width);
          FillGradient(G, MakeRect(Clip.X, Clip.Y + 1, W, Clip.Height - 2),
            ColorAlpha(FSettings.Appearance.Colors[rcAccent], 185),
            ColorAlpha(FSettings.Appearance.Colors[rcSeal], 25), 0);
        end;
      rrFade:
        DrawLayer(G, Front, Box, K);
      rrZoom:
        DrawLayer(G, Front, InsetBox(Box, Box.Width * (1 - K) * 0.24,
          Box.Height * (1 - K) * 0.24), K);
      rrWipe:
        begin
          Clip := MakeRect(Box.X, Box.Y, Box.Width * K, Box.Height);
          G.SetClip(Clip, CombineModeIntersect);
          DrawLayer(G, Front, Box);
        end;
      rrShutter:
        begin
          Clip := InsetBox(Box, 0, Box.Height * (1 - K) / 2);
          G.SetClip(Clip, CombineModeIntersect);
          DrawLayer(G, Front, Box);
        end;
      rrFlip:
        begin
          W := Abs(Cos(Pi * K));
          if K < 0.5 then Front := GetCard(Page, Index, True);
          DrawLayer(G, Front, InsetBox(Box, Box.Width * (1 - W) / 2, 0), Min(1, Progress * 8));
        end;
      rrSpotlight:
        begin
          Path := TGPGraphicsPath.Create;
          try
            W := Box.Width * 1.5 * K;
            H := Box.Height * 1.5 * K;
            Path.AddEllipse(InsetBox(Box, (Box.Width - W) / 2, (Box.Height - H) / 2));
            G.SetClip(Path, CombineModeIntersect);
            DrawLayer(G, Front, Box, Min(1, Progress * 3));
          finally
            Path.Free;
          end;
        end;
    end;
  finally
    G.Restore(State);
  end;
end;

procedure TRankingRenderer.DrawPage(G: TGPGraphics; Page: TPage;
  const State: TRankingFrame);
var
  Rank: Integer;
  Finished, BulkFinished, IsTarget: Boolean;
  Box: TGPRectF;
  Restore: GraphicsState;
begin
  DrawLayer(G, Page.Heading, MakeRect(0.0, 0.0,
    Single(Page.Heading.GetWidth), Single(Page.Heading.GetHeight)));
  BulkFinished := (FSettings.Order = roTopFirst) and (State.CompletedRank >= Page.FirstRank) or
    (FSettings.Order = roBottomFirst) and
    (State.CompletedRank <= Page.FirstRank + High(Page.Cards));
  Restore := G.Save;
  try
    G.SetClip(MakeRect(0.0, (FCanvas.BodyTop - 12) * FScale, Single(FWidth),
      (FCanvas.BodyBottom - FCanvas.BodyTop + 16) * FScale), CombineModeIntersect);
    for var I := 0 to High(Page.Cards) do
    begin
      Rank := Page.FirstRank + I;
      Box := Page.Cards[I].Bounds;
      IsTarget := (Rank = State.TargetRank) and (State.Reveal > 0);
      if FSettings.Reveal = rrAll then
      begin
        if BulkFinished then DrawLayer(G, GetCard(Page, I, False), Box)
        else if State.Reveal > 0 then DrawLayer(G, GetCard(Page, I, False), Box, Ease(State.Reveal));
        Continue;
      end;
      if FSettings.Order = roBottomFirst then Finished := Rank >= State.CompletedRank
      else Finished := Rank <= State.CompletedRank;
      if Finished then DrawLayer(G, GetCard(Page, I, False), Box)
      else if IsTarget then DrawReveal(G, Page, I, State.Reveal)
      else if FSettings.Reveal = rrSeal then DrawLayer(G, GetCard(Page, I, True), Box);
    end;
  finally
    G.Restore(Restore);
  end;
end;

function TRankingRenderer.FrozenPage(Page: TPage; const State: TRankingFrame): TGPBitmap;
var
  G: TGPGraphics;
begin
  if (Page.PageLayer <> nil) and (Page.LayerRank = State.CompletedRank) and
    (Page.LayerOrder = FSettings.Order) and (Page.LayerReveal = FSettings.Reveal) then
    Exit(Page.PageLayer);
  FreeAndNil(Page.PageLayer);
  Result := NewBitmap(FWidth, FHeight);
  try
    G := BitmapGraphics(Result);
    try
      DrawPage(G, Page, State);
    finally
      G.Free;
    end;
    Page.LayerRank := State.CompletedRank;
    Page.LayerOrder := FSettings.Order;
    Page.LayerReveal := FSettings.Reveal;
    Page.PageLayer := Result;
  except
    Result.Free;
    raise;
  end;
end;

procedure TRankingRenderer.DrawTransition(G: TGPGraphics; OldPage, NewPage: TPage;
  const State: TRankingFrame);
var
  Box: TGPRectF;
  Before, After: TGPBitmap;
  K, Direction, Edge, Fold, TopEdge, BottomEdge, FoldTop, FoldBottom: Single;
  Restore: GraphicsState;
  Outline: TGPGraphicsPath;
  Points: array[0..3] of TGPPointF;
begin
  if FSettings.PageMotion = rpCut then
  begin
    DrawPage(G, OldPage, State);
    Exit;
  end;
  Before := FrozenPage(OldPage, State);
  After := FrozenPage(NewPage, State);
  Box := MakeRect(0.0, 0.0, Single(FWidth), Single(FHeight));
  K := Ease(State.Transition);
  Direction := 1;
  if FSettings.Order = roBottomFirst then Direction := -1;
  case FSettings.PageMotion of
    rpHorizontal:
      begin
        DrawLayer(G, Before, OffsetBox(Box, -Direction * Box.Width * K, 0));
        DrawLayer(G, After, OffsetBox(Box, Direction * Box.Width * (1 - K), 0));
      end;
    rpVertical:
      begin
        DrawLayer(G, Before, OffsetBox(Box, 0, -Direction * Box.Height * K));
        DrawLayer(G, After, OffsetBox(Box, 0, Direction * Box.Height * (1 - K)));
      end;
    rpFade:
      begin
        DrawLayer(G, Before, Box, 1 - K);
        DrawLayer(G, After, Box, K);
      end;
    rpTurn:
      begin
        Fold := Min(Min(Box.Width * K, Box.Width * (1 - K)), 65 * FScale);
        Edge := Box.Width * (1 - K);
        if Direction < 0 then Edge := Box.Width - Edge;
        TopEdge := Edge - Direction * Fold * 0.46;
        BottomEdge := Edge + Direction * Fold * 0.46;
        DrawLayer(G, After, Box);
        Restore := G.Save;
        Outline := TGPGraphicsPath.Create;
        try
          if Direction > 0 then
          begin
            Points[0] := MakePoint(0.0, 0.0);
            Points[3] := MakePoint(Single(0), Box.Height);
          end
          else
          begin
            Points[0] := MakePoint(Box.Width, Single(0));
            Points[3] := MakePoint(Box.Width, Box.Height);
          end;
          Points[1] := MakePoint(TopEdge, Single(0));
          Points[2] := MakePoint(BottomEdge, Box.Height);
          Outline.AddPolygon(PGPPointF(@Points[0]), Length(Points));
          G.SetClip(Outline, CombineModeIntersect);
          DrawLayer(G, Before, Box);
        finally
          Outline.Free;
          G.Restore(Restore);
        end;
        TopEdge := TopEdge + Direction * Fold * 0.14;
        BottomEdge := BottomEdge - Direction * Fold * 0.14;
        FoldTop := (FCanvas.BodyTop - 117) * FScale;
        FoldBottom := (FCanvas.BodyBottom + 12) * FScale;
        FillShape(G, [MakePoint(TopEdge, FoldTop), MakePoint(TopEdge + Direction * Fold, FoldTop + 25 * FScale),
          MakePoint(BottomEdge + Direction * Fold * 0.56, FoldBottom - 35 * FScale),
          MakePoint(BottomEdge, FoldBottom)], ColorAlpha(FSettings.Appearance.Colors[rcCard], 215));
        DrawLine(G, TopEdge, FoldTop, BottomEdge, FoldBottom, 2 * FScale,
          ColorAlpha(FSettings.Appearance.Colors[rcAccent], 170));
      end;
  end;
end;

function TRankingRenderer.Render(Width, Height: Integer; const Settings: TRankingSettings): TRankingPixels;
var
  G: TGPGraphics;
  Frame: TRankingFrame;
  Page, Incoming: TPage;
begin
  if (Width <= 0) or (Height <= 0) or (Width > MAX_RENDER_SIDE) or
    (Height > MAX_RENDER_SIDE) or (Int64(Width) * Height > MAX_RENDER_PIXELS) then Exit(nil);
  Prepare(Width, Height, Settings);
  Frame := EvaluateRanking(Settings.Rank, Length(FEntries),
    Settings.Appearance.PageSize, Settings.Order);
  Page := GetPage(Frame.Page, Frame.IncomingPage);
  Incoming := nil;
  if Frame.IncomingPage >= 0 then Incoming := GetPage(Frame.IncomingPage, Frame.Page);
  CheckPageImages(Page);
  CheckPageImages(Incoming);
  if FFrameValid and SameFrame(Frame, FLastFrame) then Exit(FPixels);

  FFrameValid := False;
  if FComposite = nil then FComposite := NewBitmap(FWidth, FHeight);
  G := BitmapGraphics(FComposite);
  try
    G.Clear(0);
    DrawBackground(G);
    if Incoming = nil then DrawPage(G, Page, Frame)
    else DrawTransition(G, Page, Incoming, Frame);
  finally
    G.Free;
  end;
  CopyRGBA(FComposite, FPixels);
  FLastFrame := Frame;
  FFrameValid := True;
  Result := FPixels;
end;

end.
