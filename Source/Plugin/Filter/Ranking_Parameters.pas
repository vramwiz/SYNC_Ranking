unit Ranking_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 標準項目と編集ボタンを登録する。各ボタンは対象オブジェクトにだけ書き込む。

interface

uses Ranking_Style;

procedure RegisterRankingParameters;
// ホスト所有の現在値を複製する。描画中の書き込みは行わない。
function ReadRankingSettings: TRankingSettings;

implementation

uses System.Math, System.SysUtils, Winapi.Windows, AviUtl2FilterTypes, PluginFilterTable,
  Ranking_Data, Ranking_DataForm, Ranking_FontForm;

type
  TChoice = (chPreset, chLayout, chOrder, chReveal, chPageMotion, chUnit, chBackground, chMark, chAspect);
  TGroup = (grData, grMotion, grStyle, grType, grColors);

const
  FONT_ITEM_NAME = 'フォント名';
  JSON_ITEM_NAME = '画像ランキングJSON';
  PRESET_NAMES: array[TRankingPreset] of PWideChar =
    ('テレビ番組風', 'シンプルな情報表示', '表彰式風', 'ゲーム結果発表風');
  ASPECT_NAMES: array[TRankingAspect] of PWideChar =
    ('シーンに合わせる', '横長 (16:9)', '正方形 (1:1)', '縦長 (9:16)');
  LAYOUT_NAMES: array[TRankingLayout] of PWideChar =
    ('標準縦一覧型', '横長2列型', '上位3位強調型', '表彰台型');
  ORDER_NAMES: array[TRankingOrder] of PWideChar = ('下位から上位へ発表', '上位から下位へ発表');
  REVEAL_NAMES: array[TRankingReveal] of PWideChar =
    ('演出なし', 'スライドイン', 'シール剥がし', 'フェードイン', 'ズームイン',
     'ワイプ', 'シャッター', 'カード反転', 'スポットライト', '一括発表');
  PAGE_NAMES: array[TRankingPageMotion] of PWideChar =
    ('瞬間切り替え', '横方向スライド', '縦方向スライド', 'クロスフェード', 'ページめくり');
  UNIT_NAMES: array[TRankingUnitMode] of PWideChar = ('表示なし', '各ポイントに付加', '共通の単位として表示');
  BACKGROUND_NAMES: array[TRankingBackground] of PWideChar =
    ('なし', '単色', 'グラデーション', 'テレビ番組風', 'ステージ・表彰式風',
     '幾何学模様', '放射線・光の模様');
  MARK_NAMES: array[TRankingMark] of PWideChar =
    ('なし', '王冠', 'メダル', 'トロフィー', '星', '月桂冠', 'リボン', 'エンブレム', '宝石');
  COLOR_NAMES: array[TRankingColor] of PWideChar =
    ('タイトル文字色', '順位文字色', '名称文字色', 'ポイント文字色', '表示枠の色',
     '表示枠の背景色', '1位の強調色', '2位の強調色', '3位の強調色', '装飾色',
     '伏せシールの色', '背景色');
  SIZE_NAMES: array[TRankingText] of PWideChar =
    ('タイトル文字サイズ', '順位文字サイズ', '名称文字サイズ', 'ポイント文字サイズ');

var
  Choices: array[TChoice] of TFILTER_ITEM_SELECT;
  Options: array[TChoice, 0..Ord(High(TRankingReveal)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  Groups, GroupEnds: array[TGroup] of TFILTER_ITEM_GROUP;
  MemoItem: TFILTER_ITEM_TEXT;
  JsonItem: TFILTER_ITEM_DATA;
  TitleItem, FontItem, UnitItem: TFILTER_ITEM_STRING;
  HideFontItem: TFILTER_ITEM_HIDE_RULE;
  PresetButton, FontButton, ImageButton: TFILTER_ITEM_BUTTON;
  RankItem, PageSizeItem, BackgroundOpacityItem: TFILTER_ITEM_TRACK;
  Sizes: array[TRankingText] of TFILTER_ITEM_TRACK;
  Colors: array[TRankingColor] of TFILTER_ITEM_COLOR;

function TextValue(Value: PWideChar): string;
begin
  if Value = nil then Exit('');
  Result := Value;
end;

function ReadJson(Value: Pointer; Size: Integer): string;
var Text: UTF8String;
begin
  if (Value = nil) or not InRange(Size, 1, MAX_IMAGE_JSON_BYTES) then Exit('');
  SetString(Text, PAnsiChar(Value), Size);
  Result := UTF8ToString(Text);
end;

function TrackValue(Value, Minimum, Maximum, Fallback: Double): Double;
begin
  if IsNan(Value) then Exit(Fallback);
  Result := EnsureRange(Value, Minimum, Maximum);
end;

function ReadRankingSettings: TRankingSettings;
begin
  Result := Default(TRankingSettings);
  Result.Memo := TextValue(MemoItem.Value);
  Result.Json := ReadJson(JsonItem.Value, JsonItem.Size);
  Result.Rank := RankItem.Value;
  Result.Order := TRankingOrder(EnsureRange(Choices[chOrder].Value, 0, Ord(High(TRankingOrder))));
  Result.Reveal := TRankingReveal(EnsureRange(Choices[chReveal].Value, 0, Ord(High(TRankingReveal))));
  Result.PageMotion := TRankingPageMotion(EnsureRange(Choices[chPageMotion].Value, 0,
    Ord(High(TRankingPageMotion))));
  Result.Appearance.Title := TextValue(TitleItem.Value);
  Result.Appearance.Typeface := TextValue(FontItem.Value);
  if Result.Appearance.Typeface = '' then Result.Appearance.Typeface := DEFAULT_FONT;
  Result.Appearance.PointUnit := Trim(TextValue(UnitItem.Value));
  Result.Appearance.Aspect := TRankingAspect(EnsureRange(Choices[chAspect].Value, 0,
    Ord(High(TRankingAspect))));
  Result.Appearance.Layout := TRankingLayout(EnsureRange(Choices[chLayout].Value, 0, Ord(High(TRankingLayout))));
  Result.Appearance.Mark := TRankingMark(EnsureRange(Choices[chMark].Value, 0, Ord(High(TRankingMark))));
  Result.Appearance.Background := TRankingBackground(EnsureRange(Choices[chBackground].Value, 0,
    Ord(High(TRankingBackground))));
  Result.Appearance.UnitMode := TRankingUnitMode(EnsureRange(Choices[chUnit].Value, 0, Ord(High(TRankingUnitMode))));
  Result.Appearance.BackgroundOpacity := Round(TrackValue(BackgroundOpacityItem.Value, 0, 100, 100));
  Result.Appearance.PageSize := Round(TrackValue(PageSizeItem.Value, 1, MAX_PAGE_ENTRIES, MAX_PAGE_ENTRIES));
  for var Role := Low(TRankingText) to High(TRankingText) do
    Result.Appearance.Sizes[Role] := Round(TrackValue(Sizes[Role].Value, 8, 180, 32));
  for var Role := Low(TRankingColor) to High(TRankingColor) do
    Result.Appearance.Colors[Role] := (Cardinal(Colors[Role].R) shl 16) or
      (Cardinal(Colors[Role].G) shl 8) or Colors[Role].B;
end;

procedure EditError(const Text: string);
begin
  MessageBoxW(GetActiveWindow, PWideChar(Text), 'ランキング演出', MB_OK or MB_ICONWARNING);
end;

procedure ChooseFont(Edit: PEDIT_SECTION; Obj: OBJECT_HANDLE; Effect, Item: PWideChar); cdecl;
var
  Target, Family, Original: string;
  Text: UTF8String;
begin
  if (Edit = nil) or (Obj = nil) or (Effect = nil) or
    not Assigned(Edit^.SetObjectItemValue) then Exit;
  try
    Target := Effect;
    Original := TextValue(FontItem.Value);
    if Original = '' then Original := DEFAULT_FONT;
    Family := Original;
    if not SelectRankingFont(Family) or (Family = Original) then Exit;
    Text := UTF8String(Family);
    if not Edit^.SetObjectItemValue(Obj, PWideChar(Target), FONT_ITEM_NAME, PAnsiChar(Text)) then
      EditError('選択したフォントを保存できませんでした。');
  except
    on E: Exception do EditError('フォントを選択できませんでした。' + sLineBreak + E.Message);
  end;
end;

procedure EditImages(Edit: PEDIT_SECTION; Obj: OBJECT_HANDLE; Effect, Item: PWideChar); cdecl;
var
  Target: string;
  Handle: EFFECT_HANDLE;
  Entries: TRankingEntries;
  Data: TBytes;
  Size, ReadSize: Integer;
  Json: UTF8String;
  Saved: Boolean;
begin
  if (Edit = nil) or (Obj = nil) or (Effect = nil) or not Assigned(Edit^.FindEffect) or
    not Assigned(Edit^.GetEffectDataValue) or not Assigned(Edit^.SetEffectDataValue) then Exit;
  try
    Target := Effect;
    Handle := Edit^.FindEffect(Obj, PWideChar(Target));
    if Handle = nil then
      raise EInvalidOp.Create('編集対象が見つかりません。');
    Size := Edit^.GetEffectDataValue(Handle, JSON_ITEM_NAME, nil, 0);
    if InRange(Size, 1, MAX_IMAGE_JSON_BYTES) then
    begin
      SetLength(Data, Size);
      ReadSize := Edit^.GetEffectDataValue(Handle, JSON_ITEM_NAME, @Data[0], Size);
      if ReadSize = Size then Entries := ReadImageRanking(ReadJson(@Data[0], Size));
    end;
    if Length(Entries) = 0 then Entries := ReadMemoRanking(TextValue(MemoItem.Value));
    if not EditRankingImages(Entries, Json) then Exit;
    if Json = '' then
    begin
      Saved := Edit^.SetEffectDataValue(Handle, JSON_ITEM_NAME, nil, 0);
      if not Saved then
      begin
        Json := '[]';
        Saved := Edit^.SetEffectDataValue(Handle, JSON_ITEM_NAME, PAnsiChar(Json), Length(Json));
      end;
    end
    else
      Saved := Edit^.SetEffectDataValue(Handle, JSON_ITEM_NAME, PAnsiChar(Json), Length(Json));
    if not Saved then EditError('画像付きランキングを保存できませんでした。');
  except
    on E: Exception do EditError('画像付きランキングを編集できませんでした。' + sLineBreak + E.Message);
  end;
end;

procedure ApplyPreset(Edit: PEDIT_SECTION; Obj: OBJECT_HANDLE; Effect, Item: PWideChar); cdecl;
type
  TChange = record
    Name: PWideChar;
    Previous, Value: UTF8String;
  end;
var
  Changes: array[0..17] of TChange;
  Count: Integer;
  Target: string;
  Settings: TRankingSettings;

  procedure Stage(Name: PWideChar; const Value: string);
  var Prior: PAnsiChar;
  begin
    Prior := Edit^.GetObjectItemValue(Obj, PWideChar(Target), Name);
    if Prior = nil then raise EInvalidOp.CreateFmt('設定項目「%s」が見つかりません。', [string(Name)]);
    Changes[Count].Name := Name;
    Changes[Count].Previous := UTF8String(Prior);
    Changes[Count].Value := UTF8String(Value);
    Inc(Count);
  end;

begin
  if (Edit = nil) or (Obj = nil) or (Effect = nil) or not Assigned(Edit^.GetObjectItemValue) or
    not Assigned(Edit^.SetObjectItemValue) then Exit;
  try
    Target := Effect;
    Count := 0;
    Settings := RankingPreset(TRankingPreset(EnsureRange(Choices[chPreset].Value, 0, Ord(High(TRankingPreset)))));
    Stage(Choices[chLayout].Name, LAYOUT_NAMES[Settings.Appearance.Layout]);
    Stage(Choices[chMark].Name, MARK_NAMES[Settings.Appearance.Mark]);
    Stage(Choices[chBackground].Name, BACKGROUND_NAMES[Settings.Appearance.Background]);
    Stage(Choices[chReveal].Name, REVEAL_NAMES[Settings.Reveal]);
    Stage(Choices[chPageMotion].Name, PAGE_NAMES[Settings.PageMotion]);
    Stage(BackgroundOpacityItem.Name, IntToStr(Settings.Appearance.BackgroundOpacity));
    for var Role := Low(TRankingColor) to High(TRankingColor) do
      Stage(Colors[Role].Name, LowerCase(IntToHex(Settings.Appearance.Colors[Role], 6)));

    for var I := 0 to Count - 1 do
      if not Edit^.SetObjectItemValue(Obj, PWideChar(Target), Changes[I].Name,
        PAnsiChar(Changes[I].Value)) then
      begin
        for var J := I - 1 downto 0 do
          Edit^.SetObjectItemValue(Obj, PWideChar(Target), Changes[J].Name, PAnsiChar(Changes[J].Previous));
        raise EInvalidOp.CreateFmt('設定項目「%s」に反映できませんでした。', [string(Changes[I].Name)]);
      end;
  except
    on E: Exception do EditError('プリセットを反映できませんでした。' + sLineBreak + E.Message);
  end;
end;

procedure RegisterChoice(Kind: TChoice; Name: PWideChar; Value: Integer; const Names: array of PWideChar);
begin
  for var I := 0 to High(Names) do
  begin
    Options[Kind, I].Name := Names[I];
    Options[Kind, I].Value := I;
  end;
  AddSelect(Choices[Kind], Name, Value, @Options[Kind, 0]);
end;

procedure RegisterRankingParameters;
var Settings: TRankingSettings;
  Color: Cardinal;
begin
  Settings := RankingPreset(rsTelevision);
  AddTrack(RankItem, '順位', Settings.Rank, 0, MAX_RANKING_ENTRIES + 1, 0.01);
  RegisterChoice(chPreset, 'プリセット', Ord(rsTelevision), PRESET_NAMES);
  AddButton(PresetButton, '設定を反映', ApplyPreset);
  RegisterChoice(chAspect, '画面比率', Ord(Settings.Appearance.Aspect), ASPECT_NAMES);

  AddGroup(Groups[grData], 'ランキング内容', 1);
  AddString(TitleItem, 'ランキングタイトル', DEFAULT_TITLE);
  AddText(MemoItem, 'ランキング（名称,ポイント）', DEFAULT_MEMO);
  AddButton(ImageButton, '画像付きランキングを編集', EditImages);
  AddData(JsonItem, JSON_ITEM_NAME);
  AddString(UnitItem, 'ポイント単位', 'pt');
  RegisterChoice(chUnit, '単位の表示', Ord(Settings.Appearance.UnitMode), UNIT_NAMES);
  AddGroup(GroupEnds[grData], '', 0);

  AddGroup(Groups[grMotion], '発表・ページ', 1);
  RegisterChoice(chOrder, '発表順序', Ord(Settings.Order), ORDER_NAMES);
  RegisterChoice(chReveal, '発表演出', Ord(Settings.Reveal), REVEAL_NAMES);
  RegisterChoice(chPageMotion, 'ページ切り替え演出', Ord(Settings.PageMotion), PAGE_NAMES);
  AddTrack(PageSizeItem, '1ページの件数', Settings.Appearance.PageSize, 1, MAX_PAGE_ENTRIES, 1);
  AddGroup(GroupEnds[grMotion], '', 0);

  AddGroup(Groups[grStyle], 'レイアウト・背景', 0);
  RegisterChoice(chLayout, 'レイアウト', Ord(Settings.Appearance.Layout), LAYOUT_NAMES);
  RegisterChoice(chMark, '上位3位のマーク', Ord(Settings.Appearance.Mark), MARK_NAMES);
  RegisterChoice(chBackground, '背景スタイル', Ord(Settings.Appearance.Background), BACKGROUND_NAMES);
  AddTrack(BackgroundOpacityItem, '背景の不透明度', Settings.Appearance.BackgroundOpacity, 0, 100, 1);
  AddGroup(GroupEnds[grStyle], '', 0);

  AddGroup(Groups[grType], 'フォント・文字サイズ', 0);
  AddButton(FontButton, 'フォント選択', ChooseFont);
  AddString(FontItem, FONT_ITEM_NAME, DEFAULT_FONT);
  AddAlwaysHideRule(HideFontItem, FONT_ITEM_NAME);
  for var Role := Low(TRankingText) to High(TRankingText) do
    AddTrack(Sizes[Role], SIZE_NAMES[Role], Settings.Appearance.Sizes[Role], 8, 180, 1);
  AddGroup(GroupEnds[grType], '', 0);

  AddGroup(Groups[grColors], '配色', 0);
  for var Role := Low(TRankingColor) to High(TRankingColor) do
  begin
    Color := Settings.Appearance.Colors[Role];
    AddColor(Colors[Role], COLOR_NAMES[Role], Byte(Color and $FF),
      Byte((Color shr 8) and $FF), Byte(Color shr 16));
  end;
  AddGroup(GroupEnds[grColors], '', 0);
end;

end.
