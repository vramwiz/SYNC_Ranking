program Ranking_RenderTests;

// 本番 AUF2 を実行し、登録、順位境界、再描画と RGBA を検査する。
{$APPTYPE CONSOLE}

uses
  System.Classes, System.SysUtils, System.Math, System.Hash, System.Generics.Collections,
  Winapi.Windows, Vcl.Imaging.pngimage,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas',
  Ranking_Data in '..\Source\Common\Ranking_Data.pas';

type
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;
  TGetVersion = function: Cardinal; cdecl;
  TUninitialize = procedure; cdecl;
  TPixels = TArray<TPIXEL_RGBA>;
  TItemHead = record
    Kind, Name: PWideChar;
  end;
  PItemHead = ^TItemHead;
  TItemArray = array[0..99] of Pointer;
  PItemArray = ^TItemArray;
  PSelect = ^TFILTER_ITEM_SELECT;
  PData = ^TFILTER_ITEM_DATA;
  TOptions = array[0..19] of TFILTER_ITEM_SELECT_ITEM;
  POptions = ^TOptions;

const
  WIDTH = 1280;
  HEIGHT = 720;

var
  InputItems: TDictionary<string, Pointer>;
  Table: PFILTER_PLUGIN_TABLE;
  Video: TFILTER_PROC_VIDEO;
  LastPixels: TPixels;
  LastWidth, LastHeight: Integer;
  Edit: TEDIT_SECTION;
  Scene: TSCENE_INFO;
  Obj: TOBJECT_INFO;
  SavedItems: TDictionary<string, string>;
  OutputDirectory, Memo: string;
  Json: UTF8String;

procedure Check(Condition: Boolean; const Failure: string);
begin
  if not Condition then raise Exception.Create(Failure);
end;

function Same(const A, B: TPixels): Boolean;
begin
  Result := (Length(A) = Length(B)) and (Length(A) > 0) and
    CompareMem(@A[0], @B[0], Length(A) * SizeOf(TPIXEL_RGBA));
end;

procedure Receive(Buffer: PPIXEL_RGBA; W, H: Integer); cdecl;
begin
  if (Buffer = nil) or (W <= 0) or (H <= 0) then Exit;
  LastWidth := W;
  LastHeight := H;
  SetLength(LastPixels, W * H);
  Move(Buffer^, LastPixels[0], Length(LastPixels) * SizeOf(TPIXEL_RGBA));
end;

function RenderAt(Rank: Double): TPixels;
begin
  PFILTER_ITEM_TRACK(InputItems['順位'])^.Value := Rank;
  LastPixels := nil;
  LastWidth := 0;
  LastHeight := 0;
  Check(Table^.Func_Proc_Video(@Video) = 1, 'Render failed at ' + FloatToStr(Rank));
  Check((LastWidth > 0) and (LastHeight > 0) and
    (Length(LastPixels) = LastWidth * LastHeight), 'Missing plugin pixels');
  Result := LastPixels;
end;

function HashPixels(const Pixels: TPixels): string;
var Hash: THashSHA2;
begin
  Hash := THashSHA2.Create;
  Hash.Update(Pixels[0], Length(Pixels) * SizeOf(TPIXEL_RGBA));
  Result := Hash.HashAsString;
end;

function At(const Pixels: TPixels; X, Y: Integer): TPIXEL_RGBA;
begin
  Result := Pixels[Y * WIDTH + X];
end;

function IsImageFixture(const Pixel: TPIXEL_RGBA): Boolean;
begin
  Result := (Pixel.R = 247) and (Pixel.G = 34) and (Pixel.B = 87) and (Pixel.A = 255);
end;

procedure WritePNG(const Pixels: TPixels; W, H: Integer; const Filename: string);
var Image: TPngImage;
  Row: PByteArray;
  I: Integer;
begin
  Image := TPngImage.CreateBlank(COLOR_RGBALPHA, 8, W, H);
  try
    I := 0;
    for var Y := 0 to H - 1 do
    begin
      Row := Image.Scanline[Y];
      for var X := 0 to W - 1 do
      begin
        Row^[X * 3] := Pixels[I].B;
        Row^[X * 3 + 1] := Pixels[I].G;
        Row^[X * 3 + 2] := Pixels[I].R;
        Image.AlphaScanline[Y]^[X] := Pixels[I].A;
        Inc(I);
      end;
    end;
    Image.SaveToFile(IncludeTrailingPathDelimiter(OutputDirectory) + Filename);
  finally
    Image.Free;
  end;
end;

procedure SetChoice(const Name: string; Value: Integer);
begin
  PSelect(InputItems[Name])^.Value := Value;
end;

procedure SetMemo(const Value: string);
begin
  Memo := Value;
  PFILTER_ITEM_STRING(InputItems['ランキング（名称,ポイント）'])^.Value := PWideChar(Memo);
end;

procedure SetJson(const Value: string);
begin
  Json := UTF8String(Value);
  PData(InputItems['画像ランキングJSON'])^.Value := PAnsiChar(Json);
  PData(InputItems['画像ランキングJSON'])^.Size := Length(Json);
end;

procedure CheckState;
var S: TRankingFrame;
  Entries: TRankingEntries;
begin
  S := EvaluateRanking(11, 20, 10, roBottomFirst);
  Check((S.Page = 1) and (S.IncomingPage < 0) and (S.CompletedRank = 11), '11.00 state');
  S := EvaluateRanking(10.75, 20, 10, roBottomFirst);
  Check((S.Page = 1) and (S.IncomingPage = 0) and (S.Transition = 0.5), '10.75 state');
  S := EvaluateRanking(10.5, 20, 10, roBottomFirst);
  Check((S.Page = 0) and (S.Reveal = 0) and (S.TargetRank = 10), '10.50 state');
  S := EvaluateRanking(10.25, 20, 10, roBottomFirst);
  Check((S.Page = 0) and (S.TargetRank = 10) and (S.Reveal = 0.5), '10.25 state');
  S := EvaluateRanking(20.5, 20, 10, roBottomFirst);
  Check((S.Page = 1) and (S.CompletedRank = 21) and (S.Reveal = 0.5), 'Last rank start');
  S := EvaluateRanking(10.25, 20, 10, roTopFirst);
  Check((S.Page = 0) and (S.IncomingPage = 1) and (S.Transition = 0.5), 'Forward transition');
  S := EvaluateRanking(10.5, 20, 10, roTopFirst);
  Check((S.Page = 1) and (S.TargetRank = 11) and (S.Reveal = 0), 'Forward empty page');
  S := EvaluateRanking(10.75, 20, 10, roTopFirst);
  Check((S.Page = 1) and (S.TargetRank = 11) and (S.Reveal = 0.5), 'Forward reveal');
  S := EvaluateRanking(4.75, 17, 4, roBottomFirst);
  Check((S.Page = 1) and (S.IncomingPage = 0) and (S.Transition = 0.5), 'Custom page size');
  S := EvaluateRanking(500, 20, 10, roBottomFirst);
  Check((S.Page = 1) and (S.CompletedRank = 21) and (S.Reveal = 0), 'Out of range');
  Entries := ReadMemoRanking('A,1,000'#10#10'B'#13#10' ,4'#13'C,1,000');
  Check((Length(Entries) = 3) and (Entries[0].Points = '1,000') and
    (Entries[1].Points = '') and (Entries[2].Name = 'C'), 'Memo parsing or ordering');
  Entries[0].ImagePath := 'C:\画像\new.png';
  Entries := ReadImageRanking(WriteImageRanking(Entries));
  Check((Length(Entries) = 3) and (Entries[0].ImagePath = 'C:\画像\new.png'), 'UTF-8 JSON round-trip');
  Check(Length(ReadImageRanking('{invalid')) = 0, 'Invalid JSON fallback');
end;

function GetValue(Handle: OBJECT_HANDLE; Effect, Name: PWideChar): PAnsiChar; cdecl;
begin
  Result := 'old';
end;

function SetValue(Handle: OBJECT_HANDLE; Effect, Name: PWideChar; Value: PAnsiChar): Boolean; cdecl;
begin
  Result := (Handle = @Obj) and (string(Effect) = 'ランキング演出');
  if Result then SavedItems.AddOrSetValue(Name, UTF8ToString(Value));
end;

procedure CheckRegistration;
var
  Items: PItemArray;
  Entry: PItemHead;
  Btn: PFILTER_ITEM_BUTTON;
  Track: PFILTER_ITEM_TRACK;
begin
  Check((string(Table^.Name) = 'ランキング演出') and (string(Table^.Label_) = 'SYNC'), 'Menu registration');
  Check(Table^.Flag = FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA, 'Object flags');
  Check(not Assigned(Table^.Func_Proc_Audio), 'Unexpected audio callback');
  Check(NativeUInt(@@Edit.FindEffect) - NativeUInt(@Edit) = 50 * SizeOf(Pointer), 'FindEffect offset');
  Check(NativeUInt(@@Edit.SetEffectDataValue) - NativeUInt(@Edit) = 71 * SizeOf(Pointer), 'SetEffectDataValue offset');
  Check(SizeOf(TFILTER_ITEM_DATA) = 32, 'Data item size');
  Check(SizeOf(TFILTER_ITEM_FONT) = 3 * SizeOf(Pointer), 'Font item size');
  Items := PItemArray(Table^.Items);
  for var I := 0 to High(Items^) do
  begin
    if Items^[I] = nil then Break;
    Entry := PItemHead(Items^[I]);
    if (Entry^.Name <> nil) and (Entry^.Name^ <> #0) and (string(Entry^.Kind) <> 'hiderule') then
    begin
      var Name: string := Entry^.Name;
      Check(not InputItems.ContainsKey(Name), 'Duplicate item ' + Name);
      InputItems.Add(Name, Items^[I]);
    end;
  end;
  Check(not InputItems.ContainsKey('フォント選択'), 'Legacy font button still registered');
  Check(string(PItemHead(InputItems['フォント'])^.Kind) = 'font', 'Native font item type');
  Check(string(PItemHead(InputItems['フォント名'])^.Kind) = 'string', 'Legacy font storage type');
  Check(PSelect(InputItems['画面比率'])^.Value = 0, 'Default aspect did not follow the scene');
  Track := PFILTER_ITEM_TRACK(InputItems['順位']);
  Check((Track^.Value = 1) and SameValue(Track^.Step, 0.01, 0.00001), 'Rank defaults');
  Check(string(PItemHead(InputItems['ランキング（名称,ポイント）'])^.Kind) = 'text', 'Memo type');
  Check(string(PItemHead(InputItems['画像ランキングJSON'])^.Kind) = 'data', 'JSON type');
  SetChoice('プリセット', 2);
  Btn := PFILTER_ITEM_BUTTON(InputItems['設定を反映']);
  Edit.GetObjectItemValue := GetValue;
  Edit.SetObjectItemValue := SetValue;
  Btn^.Callback2(@Edit, @Obj, 'ランキング演出', Btn^.Name);
  Check((SavedItems.Count = 18) and (SavedItems['レイアウト'] = '標準縦一覧型') and
    (SavedItems['上位3位のマーク'] = 'メダル') and (SavedItems['背景色'] = 'b81420') and
    not SavedItems.ContainsKey('順位') and not SavedItems.ContainsKey('画面比率'), 'Preset collection or alias format');
end;

procedure CheckRendering;
var
  DefaultImage, Empty, Partial, Completed, First, Previous, Boundary, Image, Missing: TPixels;
  Text, Path, FileName: string;
  OldSession, OtherSession: Pointer;
  Pixel, Alternate: TPIXEL_RGBA;
  Entries: TRankingEntries;
  Hashes: TDictionary<string, Boolean>;
begin
  DefaultImage := RenderAt(1);
  Check((LastWidth = WIDTH) and (LastHeight = HEIGHT), 'Initial image did not fill the scene');
  Pixel := At(DefaultImage, 10, 300);
  Check((Pixel.R = $F3) and (Pixel.G = $6A) and (Pixel.B = $9C) and (Pixel.A = 255),
    'Default background is not pink');
  Pixel := At(DefaultImage, 78, 495);
  Alternate := At(DefaultImage, 666, 495);
  Check((Pixel.R > 235) and (Pixel.G > 205) and (Alternate.R < 135) and (Alternate.G > 180),
    'Television columns did not use yellow and turquoise rank bands');
  WritePNG(DefaultImage, WIDTH, HEIGHT, 'default.png');
  Check((At(DefaultImage, 300, 201).A = 255) and (At(DefaultImage, 740, 575).A = 255),
    'Initial sample/background is not visible');
  SetChoice('背景スタイル', 0);
  Empty := RenderAt(11);
  Check(At(Empty, 10, 10).A = 0, 'Background not transparent');
  Check(At(Empty, 612, 44).A = 0, 'Heading retained the previous background style');
  Check(At(Empty, 700, 600).A = 0, 'Rank appeared before reveal');
  Completed := RenderAt(10);
  Check(At(Completed, 700, 600).A = 255, '10th place did not appear at 10.00');
  First := RenderAt(1);
  Check(Same(Completed, RenderAt(10)), 'Seeking changed an earlier frame');
  Check(Same(First, RenderAt(1)), 'Cache changed completed frame');

  SetChoice('背景スタイル', 1);
  var Color := PFILTER_ITEM_COLOR(InputItems['背景色']);
  Color^.R := 210;
  Color^.G := 70;
  Color^.B := 130;
  PFILTER_ITEM_TRACK(InputItems['背景の不透明度'])^.Value := 50;
  Pixel := At(RenderAt(1), 10, 10);
  Check((Abs(Integer(Pixel.A) - 128) <= 1) and (Abs(Integer(Pixel.R) - 210) <= 2) and
    (Abs(Integer(Pixel.G) - 70) <= 2) and (Abs(Integer(Pixel.B) - 130) <= 2),
    Format('RGBA is not straight alpha: %d,%d,%d,%d', [Pixel.R, Pixel.G, Pixel.B, Pixel.A]));
  SetChoice('背景スタイル', 0);

  Text := '';
  for var I := 1 to 20 do Text := Text + Format('第%d候補,%d', [I, 101 - I]) + sLineBreak;
  SetMemo(Text);
  SetChoice('発表演出', 3);
  Previous := RenderAt(11);
  Boundary := RenderAt(10.75);
  Empty := RenderAt(10.5);
  Partial := RenderAt(10.25);
  Completed := RenderAt(10);
  Check(not Same(Previous, Boundary) and not Same(Boundary, Empty), 'Page transition missing');
  Check((At(Empty, 700, 600).A = 0) and (At(Partial, 700, 600).A in [126..129]) and
    (At(Completed, 700, 600).A = 255), 'Second half of boundary did not drive reveal');
  Check(Same(Boundary, RenderAt(10.75)), 'Reverse seek changed page transition');
  SetChoice('発表順序', 1);
  Empty := RenderAt(10.5);
  Partial := RenderAt(10.75);
  Check((At(Empty, 110, 188).A = 0) and (At(Partial, 110, 188).A in [126..129]),
    'Forward boundary reveal failed');
  SetChoice('発表順序', 0);
  SetChoice('発表演出', 9);
  Empty := RenderAt(10.5);
  Completed := RenderAt(10);
  Check((At(Empty, 110, 188).A = 0) and (At(Completed, 110, 188).A = 255) and
    Same(Completed, RenderAt(7.25)), 'Bulk reveal did not hold the complete page');
  SetChoice('発表演出', 1);
  SetChoice('上位3位のマーク', 0);
  Previous := RenderAt(11);
  SetChoice('上位3位のマーク', 1);
  Check(Same(Previous, RenderAt(11)), 'Marks were applied to ranks outside the top three');

  Hashes := TDictionary<string, Boolean>.Create;
  try
    for var Motion := 0 to 9 do
    begin
      SetChoice('発表演出', Motion);
      Partial := RenderAt(10.37);
      Hashes.Add(HashPixels(Partial), True);
      Check(Same(Partial, RenderAt(10.37)), 'Reveal cache differs');
    end;
    Hashes.Clear;
    for var Motion := 0 to 4 do
    begin
      SetChoice('ページ切り替え演出', Motion);
      Hashes.Add(HashPixels(RenderAt(10.71)), True);
    end;
  finally
    Hashes.Free;
  end;
  SetChoice('発表演出', 1);
  SetChoice('ページ切り替え演出', 1);
  SetMemo(DEFAULT_MEMO);
  Hashes := TDictionary<string, Boolean>.Create;
  try
    for var Mark := 0 to 8 do
    begin
      SetChoice('上位3位のマーク', Mark);
      Hashes.Add(HashPixels(RenderAt(1)), True);
    end;
  finally
    Hashes.Free;
  end;
  SetChoice('上位3位のマーク', 1);
  SetChoice('背景スタイル', 3);
  PFILTER_ITEM_TRACK(InputItems['背景の不透明度'])^.Value := 100;
  Color^.R := $F3;
  Color^.G := $6A;
  Color^.B := $9C;
  for var Layout := 0 to 3 do
  begin
    SetChoice('レイアウト', Layout);
    WritePNG(RenderAt(1), WIDTH, HEIGHT, Format('layout_%d.png', [Layout]));
  end;

  SetChoice('レイアウト', 2);
  SetChoice('単位の表示', 2);
  Entries := ReadMemoRanking(DEFAULT_MEMO);
  FileName := '画像-' + TGUID.NewGuid.ToString + '.png';
  Path := IncludeTrailingPathDelimiter(OutputDirectory) + FileName;
  SetLength(Image, 120 * 48);
  for var I := 0 to High(Image) do
  begin
    Image[I].A := 255;
    Image[I].R := 247;
    Image[I].G := 34;
    Image[I].B := 87;
  end;
  WritePNG(Image, 120, 48, FileName);
  Entries[0].Name := '名称がとても長いときも表示枠に収まるか確認するためのランキング名称';
  Entries[0].ImagePath := Path;
  Entries[1].ImagePath := Path + '.missing';
  Entries[2].Points := '';
  SetJson(WriteImageRanking(Entries));
  Image := RenderAt(1);
  Check(IsImageFixture(At(Image, 250, 238)), 'Image path was not drawn');
  Check(not IsImageFixture(At(Image, 220, 184)), 'Image aspect ratio was not contained');
  WritePNG(Image, WIDTH, HEIGHT, 'images.png');

  OldSession := Video.UserData;
  OtherSession := Table^.Func_Create(1002);
  Check(OtherSession <> nil, 'Second session initialization');
  try
    Video.UserData := OtherSession;
    SetJson('');
    SetMemo('別オブジェクト');
    Missing := RenderAt(1);
    Check(not Same(Image, Missing), 'Separate object used image data');
  finally
    Video.UserData := OldSession;
    Table^.Func_Destroy(1002, OtherSession);
  end;
  SetMemo(DEFAULT_MEMO);
  SetJson(WriteImageRanking(Entries));
  Check(Same(Image, RenderAt(1)), 'Object data bled across sessions');
  Check(System.SysUtils.DeleteFile(Path), 'Loaded image file is locked');
  Missing := RenderAt(1);
  Check(not Same(Image, Missing) and (not IsImageFixture(At(Missing, 250, 238))), 'Missing image cache was not invalidated');
  SetJson('');
  Check(not Same(Missing, RenderAt(1)), 'Clear JSON did not restore text-only layout');

  SetChoice('背景スタイル', 0);
  PFILTER_ITEM_TRACK(InputItems['1ページの件数'])^.Value := 2;
  First := RenderAt(1);
  Check((At(First, 110, 200).A = 0) and (At(First, 350, 200).A = 255),
    'Featured rows were not centered on a page with only top ranks');
  First := RenderAt(3);
  Check((At(First, 110, 200).A = 255) and (At(First, 700, 200).A = 255),
    'Featured and regular ranks did not share a page');
  First := RenderAt(5);
  Check((At(First, 110, 200).A = 255) and (At(First, 700, 200).A = 255),
    'A page with lower ranks did not use regular columns');
  PFILTER_ITEM_TRACK(InputItems['1ページの件数'])^.Value := 10;

  WriteLn('Default 1280x720 SHA256 ' + HashPixels(DefaultImage));
end;

procedure ApplySavedPreset;
var
  Head: PItemHead;
  Color: PFILTER_ITEM_COLOR;
  RGBValue: Integer;
  Selector: PSelect;
  Options: POptions;
  I: Integer;
begin
  for var Setting in SavedItems do
  begin
    Head := InputItems[Setting.Key];
    if string(Head^.Kind) = 'select' then
    begin
      Selector := PSelect(Head);
      Options := POptions(Selector^.List);
      I := 0;
      while (Options^[I].Name <> nil) and (string(Options^[I].Name) <> Setting.Value) do Inc(I);
      Check(Options^[I].Name <> nil, 'Unknown preset option ' + Setting.Value);
      Selector^.Value := Options^[I].Value;
    end
    else if string(Head^.Kind) = 'color' then
    begin
      Check(TryStrToInt('$' + Setting.Value, RGBValue), 'Invalid preset color ' + Setting.Value);
      Color := PFILTER_ITEM_COLOR(Head);
      Color^.R := (RGBValue shr 16) and $FF;
      Color^.G := (RGBValue shr 8) and $FF;
      Color^.B := RGBValue and $FF;
    end
    else if string(Head^.Kind) = 'track' then
      PFILTER_ITEM_TRACK(Head)^.Value := StrToFloat(Setting.Value, TFormatSettings.Invariant)
    else
      raise EInvalidOp.Create('Unexpected preset item ' + Setting.Key);
  end;
end;

procedure WritePresetPreviews;
const
  FILENAMES: array[0..3] of string = ('television.png', 'simple.png', 'ceremony.png', 'game.png');
var
  Btn: PFILTER_ITEM_BUTTON;
  Fingerprints: TDictionary<string, Boolean>;
  Pixels: TPixels;
begin
  Btn := PFILTER_ITEM_BUTTON(InputItems['設定を反映']);
  SetMemo(DEFAULT_MEMO);
  SetChoice('単位の表示', 1);
  Fingerprints := TDictionary<string, Boolean>.Create;
  try
    for var I := 0 to High(FILENAMES) do
    begin
      SavedItems.Clear;
      SetChoice('プリセット', I);
      Btn^.Callback2(@Edit, @Obj, 'ランキング演出', Btn^.Name);
      Check(SavedItems.Count = 18, 'Preset could not be applied: ' + FILENAMES[I]);
      ApplySavedPreset;
      Pixels := RenderAt(1);
      if I = 1 then
      begin
        Check((At(Pixels, 600, 178).R = 255) and (At(Pixels, 600, 225).R < 210) and
          (At(Pixels, 600, 225).B > At(Pixels, 600, 225).R),
          'Simple information preset did not alternate white and blue rows');
      end;
      Fingerprints.Add(HashPixels(Pixels), True);
      WritePNG(Pixels, WIDTH, HEIGHT, FILENAMES[I]);
    end;
  finally
    Fingerprints.Free;
  end;
end;

procedure CheckAspectRendering;
var
  Btn: PFILTER_ITEM_BUTTON;
  Pixels, Portrait, Partial: TPixels;
  Cell: TPIXEL_RGBA;
  Text: string;
begin
  Scene.Width := WIDTH;
  Scene.Height := HEIGHT;
  SetChoice('画面比率', 3);
  SetChoice('プリセット', 0);
  SavedItems.Clear;
  Btn := PFILTER_ITEM_BUTTON(InputItems['設定を反映']);
  Btn^.Callback2(@Edit, @Obj, 'ランキング演出', Btn^.Name);
  Check(SavedItems.Count = 18, 'Portrait preset could not be applied');
  ApplySavedPreset;
  Portrait := RenderAt(1);
  Check((LastWidth = 405) and (LastHeight = 720), 'Explicit portrait output in landscape scene');
  Cell := Portrait[LastWidth * 662 + 210];
  Check((Cell.R > 245) and (Cell.G > 245) and (Cell.B > 245), 'Portrait list stopped above last row');
  WritePNG(Portrait, LastWidth, LastHeight, 'portrait-object.png');

  SetChoice('画面比率', 2);
  Pixels := RenderAt(1);
  Check((LastWidth = 720) and (LastHeight = 720), 'Explicit square output in landscape scene');
  WritePNG(Pixels, LastWidth, LastHeight, 'square-object.png');
  SetChoice('画面比率', 3);
  Check(Same(Portrait, RenderAt(1)), 'Aspect change corrupted the restored portrait render');

  SetChoice('画面比率', 0);
  Scene.Width := 720;
  Scene.Height := 1280;
  for var I := 0 to 3 do
  begin
    SavedItems.Clear;
    SetChoice('プリセット', I);
    Btn^.Callback2(@Edit, @Obj, 'ランキング演出', Btn^.Name);
    ApplySavedPreset;
    Pixels := RenderAt(1);
    Check((LastWidth = 720) and (LastHeight = 1280), 'Auto aspect did not follow portrait scene');
    WritePNG(Pixels, LastWidth, LastHeight, Format('portrait-preset-%d.png', [I]));
    if I = 2 then
    begin
      Scene.Height := 720;
      Pixels := RenderAt(1);
      Check((LastWidth = 720) and (LastHeight = 720), 'Auto aspect did not follow square scene');
      WritePNG(Pixels, LastWidth, LastHeight, 'square-ceremony.png');
      Scene.Height := 1280;
    end;
  end;
  SetChoice('レイアウト', 3);
  Scene.Height := 720;
  Pixels := RenderAt(1);
  Check((LastWidth = 720) and (LastHeight = 720), 'Auto aspect did not follow square scene');
  WritePNG(Pixels, LastWidth, LastHeight, 'square-podium.png');

  SetChoice('画面比率', 1);
  Scene.Height := 1280;
  Pixels := RenderAt(1);
  Check((LastWidth = 720) and (LastHeight = 405), 'Explicit landscape output in portrait scene');

  SetChoice('画面比率', 3);
  SetChoice('レイアウト', 1);
  SetChoice('発表演出', 3);
  SetChoice('ページ切り替え演出', 2);
  SetChoice('背景スタイル', 0);
  Text := '';
  for var I := 1 to 20 do
    Text := Text + Format('第%d候補,%d', [I, 101 - I]) + sLineBreak;
  SetMemo(Text);
  Portrait := RenderAt(11);
  Partial := RenderAt(10.75);
  Check(not Same(Partial, Portrait), 'Portrait page transition missing');
  Check(not Same(Partial, RenderAt(10.5)), 'Portrait transition did not reach the next page');
  Check(Same(Partial, RenderAt(10.75)), 'Portrait transition changed after seeking');
end;

procedure CheckFontSelection;
var
  Native: PFILTER_ITEM_FONT;
  Legacy: PFILTER_ITEM_STRING;
  Baseline, Alternate: TPixels;
begin
  Native := PFILTER_ITEM_FONT(InputItems['フォント']);
  Legacy := PFILTER_ITEM_STRING(InputItems['フォント名']);
  Baseline := RenderAt(1);
  try
    Legacy^.Value := 'MS Mincho';
    Alternate := RenderAt(1);
    Check(not Same(Baseline, Alternate), 'Empty native selection ignored the legacy font');
    Native^.Value := 'Yu Gothic UI';
    Check(Same(Baseline, RenderAt(1)), 'Native selection did not override the legacy font');
  finally
    Native^.Value := '';
    Legacy^.Value := 'Yu Gothic UI';
  end;
end;

procedure Run;
var
  Module: HMODULE;
  GetTable: TGetTable;
  GetVersion: TGetVersion;
  Initialize: TInitialize;
  Uninitialize: TUninitialize;
begin
  Check(ParamCount = 2, 'Usage: Ranking_RenderTests <AUF2> <image directory>');
  CheckState;
  OutputDirectory := ExpandFileName(ParamStr(2));
  ForceDirectories(OutputDirectory);
  Module := LoadLibraryW(PWideChar(ExpandFileName(ParamStr(1))));
  Check(Module <> 0, 'LoadLibrary failed: ' + SysErrorMessage(GetLastError));
  try
    Initialize := GetProcAddress(Module, 'InitializePlugin');
    Uninitialize := GetProcAddress(Module, 'UninitializePlugin');
    GetTable := GetProcAddress(Module, 'GetFilterPluginTable');
    GetVersion := GetProcAddress(Module, 'RequiredVersion');
    Check(Assigned(Initialize) and Assigned(Uninitialize) and Assigned(GetTable) and
      Assigned(GetVersion), 'Missing exports');
    Check((GetVersion = 2012100) and (Initialize(2012000) = 0) and
      (Initialize(2012100) = 1), 'Version or initialization check failed');
    try
      Table := GetTable;
      Check(Table <> nil, 'No filter table');
      InputItems := TDictionary<string, Pointer>.Create;
      SavedItems := TDictionary<string, string>.Create;
      try
        CheckRegistration;
        Scene.Width := WIDTH;
        Scene.Height := HEIGHT;
        Video.Scene := @Scene;
        Video.Object_ := @Obj;
        Video.SetImageData := Receive;
        Video.UserData := Table^.Func_Create(1001);
        Check(Video.UserData <> nil, 'Session initialization');
        try
          CheckFontSelection;
          CheckRendering;
          WritePresetPreviews;
          CheckAspectRendering;
        finally
          Table^.Func_Destroy(1001, Video.UserData);
        end;
      finally
        SavedItems.Free;
        InputItems.Free;
      end;
    finally
      Uninitialize;
    end;
  finally
    FreeLibrary(Module);
  end;
  WriteLn('SYNC_Ranking checks passed');
end;

begin
  try
    Run;
  except
    on E: Exception do
    begin
      Writeln(ErrOutput, E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
