unit SYNC_Ranking_MediaPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクトと描画コールバックを登録し、ホストへ非乗算 RGBA を渡す。

interface

uses AviUtl2FilterTypes;

const
  RANKING_REQUIRED_VERSION = 2012100;

function GetRankingMediaTable: PFILTER_PLUGIN_TABLE;

implementation

uses System.SyncObjs, System.SysUtils, Winapi.Windows,
  PluginFilterTable, Ranking_Graphics, Ranking_Parameters, Ranking_Renderer, Ranking_Style;

type
  TRankingSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TRankingRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    function Run(Video: PFILTER_PROC_VIDEO): Byte;
  end;

var
  Registered: Boolean;

constructor TRankingSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TRankingRenderer.Create;
end;

destructor TRankingSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function TRankingSession.Run(Video: PFILTER_PROC_VIDEO): Byte;
var
  Pixels: TRankingPixels;
  Settings: TRankingSettings;
  Width, Height: Integer;
begin
  Width := Video^.Scene^.Width;
  Height := Video^.Scene^.Height;
  FLock.Acquire;
  try
    Settings := ReadRankingSettings;
    FitRankingOutput(Settings.Appearance.Aspect, Width, Height);
    Pixels := FRenderer.Render(Width, Height, Settings);
    if Length(Pixels) = 0 then Exit(0);
    Video^.SetImageData(@Pixels[0], Width, Height);
    Result := 1;
  finally
    FLock.Release;
  end;
end;

function ProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
begin
  Result := 0;
  if (Video = nil) or (Video^.Scene = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  try
    Result := TRankingSession(Video^.UserData).Run(Video);
  except
    on E: Exception do OutputDebugStringW(PWideChar('SYNC_Ranking render: ' + E.Message));
  end;
end;

function CreateSession(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TRankingSession.Create;
  except
    on E: Exception do OutputDebugStringW(PWideChar('SYNC_Ranking create: ' + E.Message));
  end;
end;

procedure DestroySession(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TRankingSession(UserData).Free;
  except
    on E: Exception do OutputDebugStringW(PWideChar('SYNC_Ranking destroy: ' + E.Message));
  end;
end;

function GetRankingMediaTable: PFILTER_PLUGIN_TABLE;
begin
  if not Registered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      'ランキング演出', 'SYNC', 'ランキング演出 / SYNC_Ranking v1.0.1', ProcVideo, nil);
    RegisterRankingParameters;
    GetPluginTable^.Func_Create := CreateSession;
    GetPluginTable^.Func_Destroy := DestroySession;
    Registered := True;
  end;
  Result := GetPluginTable;
end;

end.
