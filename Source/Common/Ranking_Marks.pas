unit Ranking_Marks;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 上位3位の装飾を正規化したベクター図形で描く。

interface

uses Winapi.GDIPAPI, Winapi.GDIPOBJ, Ranking_Style;

// 1..3 位に限り、Box 内に指定したマークを描画する。
procedure DrawRankingMark(G: TGPGraphics; Mark: TRankingMark; Rank: Integer;
  const Box: TGPRectF; BaseColor: Cardinal);

implementation

uses System.Math, Ranking_Graphics;

procedure DrawRankingMark(G: TGPGraphics; Mark: TRankingMark; Rank: Integer;
  const Box: TGPRectF; BaseColor: Cardinal);
var
  State: GraphicsState;
  Points: array[0..9] of TGPPointF;
  Base, Light, Dark, Edge: TGPColor;
  Angle, Radius: Single;

  function P(X, Y: Single): TGPPointF;
  begin
    Result := MakePoint(X, Y);
  end;

  procedure Disc(X, Y, R: Single; Color: TGPColor);
  begin
    FillOval(G, MakeRect(X - R, Y - R, R * 2, R * 2), Color);
  end;

begin
  if (Mark = rmNone) or (Rank < 1) or (Rank > 3) then Exit;
  Base := ColorAlpha(BaseColor);
  Light := ColorAlpha(MixColor(BaseColor, $FFFFFF, 0.44));
  Dark := ColorAlpha(MixColor(BaseColor, $171B31, 0.55));
  Edge := ColorAlpha(MixColor(BaseColor, $171B31, 0.78));
  State := G.Save;
  try
    G.TranslateTransform(Box.X, Box.Y);
    G.ScaleTransform(Box.Width / 48, Box.Height / 48);
    case Mark of
      rmCrown:
        begin
          // 中央に順位を重ねられるよう、王冠の面を平らに描く。
          FillShape(G, [P(4, 13), P(15, 21), P(24, 6), P(33, 21), P(44, 13),
            P(39, 37), P(9, 37)], Base);
          FillBox(G, MakeRect(9.0, 39.0, 30.0, 3.0), Base);
          Disc(4, 12, 3.1, Base);
          Disc(24, 6, 3.3, Base);
          Disc(44, 12, 3.1, Base);
        end;
      rmMedal:
        begin
          Disc(24, 24, 22, Base);
          Disc(24, 24, 19.5, ColorAlpha(MixColor(BaseColor, $FFFFFF, 0.17)));
        end;
      rmTrophy:
        begin
          FillRoundBox(G, MakeRect(4.0, 10.0, 40.0, 16.0), 7, Dark);
          FillShape(G, [P(11, 7), P(37, 7), P(34, 21), P(29, 28), P(19, 28), P(14, 21)], Base);
          FillShape(G, [P(11, 7), P(24, 7), P(24, 28), P(19, 28), P(14, 21)], Light);
          FillBox(G, MakeRect(21.0, 27.0, 6.0, 9.0), Base);
          FillRoundBox(G, MakeRect(12.0, 35.0, 24.0, 7.0), 2, Dark);
        end;
      rmStar:
        begin
          for var I := 0 to High(Points) do
          begin
            Angle := I * Pi / 5 - Pi / 2;
            Radius := 22;
            if Odd(I) then Radius := 10;
            Points[I] := P(24 + Cos(Angle) * Radius, 25 + Sin(Angle) * Radius);
          end;
          FillShape(G, Points, Base);
          FillShape(G, [Points[0], Points[1], P(24, 25), Points[7], Points[8], Points[9]], Light);
          FillShape(G, [P(24, 25), Points[3], Points[4], Points[5], Points[6]], Dark);
        end;
      rmLaurel:
        begin
          for var Side := -1 to 1 do
          begin
            if Side = 0 then Continue;
            DrawLine(G, 24, 42, 24 + Side * 14, 32, 1.8, Dark);
            DrawLine(G, 24 + Side * 14, 32, 24 + Side * 17, 9, 1.8, Base);
            for var I := 0 to 4 do
            begin
              var X := 24 + Side * (17 - I * I * 0.69);
              var Y := 12 + I * 6;
              FillShape(G, [P(X, Y + 5), P(X + Side * 5, Y + 1),
                P(X + Side * 5, Y - 6), P(X - Side * 1, Y - 2)], Base);
              FillShape(G, [P(X, Y + 5), P(X - Side * 5, Y + 1),
                P(X - Side * 7, Y - 5), P(X - Side * 2, Y - 2)], Light);
            end;
          end;
          if Rank = 1 then Disc(24, 29, 4, Base);
        end;
      rmRibbon:
        begin
          FillShape(G, [P(11, 23), P(23, 28), P(18, 46), P(12, 40), P(5, 41)], Dark);
          FillShape(G, [P(37, 23), P(25, 28), P(30, 46), P(36, 40), P(43, 41)], Dark);
          Disc(24, 19, 16, Base);
          Disc(24, 19, 11, Light);
          Disc(24, 19, 8, Base);
          FillShape(G, [P(24, 13), P(30, 19), P(24, 25), P(18, 19)], Edge);
        end;
      rmEmblem:
        begin
          FillShape(G, [P(24, 3), P(42, 9), P(40, 29), P(34, 38), P(24, 45),
            P(14, 38), P(8, 29), P(6, 9)], Base);
          FillShape(G, [P(24, 8), P(36, 13), P(34, 28), P(30, 34), P(24, 39),
            P(18, 34), P(14, 28), P(12, 13)], Dark);
          FillShape(G, [P(24, 14), P(28, 22), P(34, 23), P(29, 28),
            P(27, 32), P(24, 29), P(19, 32), P(19, 27), P(14, 22), P(21, 22)], Light);
        end;
      rmGem:
        begin
          FillShape(G, [P(12, 8), P(36, 8), P(46, 20), P(24, 44), P(2, 20)], Base);
          FillShape(G, [P(12, 8), P(36, 8), P(46, 20), P(2, 20)], Light);
          FillShape(G, [P(15, 20), P(24, 44), P(33, 20), P(24, 12)], Dark);
          FillShape(G, [P(15, 20), P(33, 20), P(24, 12)], Base);
        end;
    end;
  finally
    G.Restore(State);
  end;
end;

end.
