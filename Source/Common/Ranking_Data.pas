unit Ranking_Data;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// ランキングの入出力と、現在の順位だけで決まる発表進行を管理する。

interface

const
  MAX_RANKING_ENTRIES = 10000;
  MAX_PAGE_ENTRIES = 10;
  MAX_IMAGE_JSON_BYTES = 16 * 1024; // SDK の汎用データ1項目の上限。
  DEFAULT_MEMO =
    '商品A,1000'#13#10'商品B,920'#13#10'商品C,850'#13#10'商品D,780'#13#10 +
    '商品E,720'#13#10'商品F,650'#13#10'商品G,580'#13#10'商品H,490'#13#10 +
    '商品I,420'#13#10'商品J,350';

type
  TRankingEntry = record
    Name, Points, ImagePath: string;
  end;
  TRankingEntries = TArray<TRankingEntry>;
  TRankingOrder = (roBottomFirst, roTopFirst);

  TRankingFrame = record
    Page, IncomingPage: Integer; // 0始まり。切り替え中以外の IncomingPage は -1。
    CompletedRank, TargetRank: Integer;
    Reveal, Transition: Single; // 0..1
  end;

// 空行と名称の無い行を除き、見つけた順に返す。ポイントは最初のカンマの後ろ。
function ReadMemoRanking(const Memo: string): TRankingEntries;
// 不正または空の JSON は空配列として返す。空配列はメモへの切り替えを表す。
function ReadImageRanking(const Json: string): TRankingEntries;
function WriteImageRanking(const Entries: TRankingEntries): string;
// 順位トラックを 0.01 単位に正規化し、シークや逆再生でも同一の状態を返す。
function EvaluateRanking(Rank: Double; Count, PageSize: Integer;
  Order: TRankingOrder): TRankingFrame;

implementation

uses
  System.Classes, System.Generics.Collections, System.JSON, System.Math, System.SysUtils;

function ReadMemoRanking(const Memo: string): TRankingEntries;
var
  Lines: TStringList;
  Entries: TList<TRankingEntry>;
  Entry: TRankingEntry;
  Line: string;
  Comma: Integer;
begin
  Lines := TStringList.Create;
  try
    Entries := TList<TRankingEntry>.Create;
    try
      Lines.Text := Memo;
      for Line in Lines do
      begin
        Entry := Default(TRankingEntry);
        Comma := Pos(',', Line);
        if Comma = 0 then
          Entry.Name := Trim(Line)
        else
        begin
          Entry.Name := Trim(Copy(Line, 1, Comma - 1));
          Entry.Points := Trim(Copy(Line, Comma + 1, MaxInt));
        end;
        if Entry.Name = '' then Continue;
        Entries.Add(Entry);
        if Entries.Count = MAX_RANKING_ENTRIES then Break;
      end;
      Result := Entries.ToArray;
    finally
      Entries.Free;
    end;
  finally
    Lines.Free;
  end;
end;

function JsonString(Value: TJSONObject; const Key: string): string;
var
  Child: TJSONValue;
begin
  Result := '';
  Child := Value.GetValue(Key);
  if Child is TJSONString then Result := Child.Value;
end;

function ReadImageRanking(const Json: string): TRankingEntries;
var
  Root, Value: TJSONValue;
  List: TJSONArray;
  Entry: TRankingEntry;
  Count, I: Integer;
begin
  Result := nil;
  if Json = '' then Exit;
  Root := TJSONObject.ParseJSONValue(Json);
  try
    if not (Root is TJSONArray) then Exit;
    List := TJSONArray(Root);
    SetLength(Result, Min(List.Count, MAX_RANKING_ENTRIES));
    Count := 0;
    for I := 0 to High(Result) do
    begin
      Value := List.Items[I];
      if not (Value is TJSONObject) then Continue;
      Entry.Name := Trim(JsonString(TJSONObject(Value), 'name'));
      if Entry.Name = '' then Continue;
      Entry.Points := Trim(JsonString(TJSONObject(Value), 'points'));
      Entry.ImagePath := Trim(JsonString(TJSONObject(Value), 'image'));
      Result[Count] := Entry;
      Inc(Count);
    end;
    SetLength(Result, Count);
  finally
    Root.Free;
  end;
end;

function WriteImageRanking(const Entries: TRankingEntries): string;
var
  List: TJSONArray;
  Item: TJSONObject;
  Entry: TRankingEntry;
begin
  if Length(Entries) = 0 then Exit('');
  List := TJSONArray.Create;
  try
    for Entry in Entries do
    begin
      Item := TJSONObject.Create;
      try
        Item.AddPair('name', Entry.Name);
        Item.AddPair('points', Entry.Points);
        Item.AddPair('image', Entry.ImagePath);
        List.AddElement(Item);
      except
        Item.Free;
        raise;
      end;
    end;
    Result := List.ToJSON;
  finally
    List.Free;
  end;
end;

function EvaluateRanking(Rank: Double; Count, PageSize: Integer;
  Order: TRankingOrder): TRankingFrame;
var
  Tick, Step, Destination: Integer;
begin
  Result := Default(TRankingFrame);
  Result.IncomingPage := -1;
  if Count <= 0 then Exit;
  PageSize := EnsureRange(PageSize, 1, MAX_PAGE_ENTRIES);
  if IsNan(Rank) then
    if Order = roBottomFirst then Rank := 1 else Rank := Count;

  if Order = roBottomFirst then
  begin
    Tick := Round(100 * EnsureRange(Rank, 1, Count + 1));
    Result.CompletedRank := (Tick + 99) div 100;
    Step := 100 * Result.CompletedRank - Tick;
    Result.TargetRank := Result.CompletedRank - 1;
  end
  else
  begin
    Tick := Round(100 * EnsureRange(Rank, 0, Count));
    Result.CompletedRank := Tick div 100;
    Step := Tick mod 100;
    Result.TargetRank := Result.CompletedRank + 1;
  end;
  Result.Page := (EnsureRange(Result.CompletedRank, 1, Count) - 1) div PageSize;
  if Step = 0 then Exit;

  Destination := (Result.TargetRank - 1) div PageSize;
  if Destination = Result.Page then
    Result.Reveal := Step / 100
  else if Step < 50 then
  begin
    Result.IncomingPage := Destination;
    Result.Transition := Step / 50;
  end
  else
  begin
    Result.Page := Destination;
    Result.Reveal := (Step - 50) / 50;
  end;
end;

end.
