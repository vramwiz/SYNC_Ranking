unit Ranking_DataForm;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 画像付きランキングの行編集を行い、確定時にだけ JSON を返す。

interface

uses Ranking_Data;

// Entries はフォーム内に複製する。空の JSON はメモへ戻す指定。
function EditRankingImages(const Entries: TRankingEntries; out Json: UTF8String): Boolean;

implementation

uses
  System.Classes, System.Generics.Collections, System.Math, System.SysUtils,
  System.Types, Winapi.Windows, Vcl.ComCtrls, Vcl.Controls, Vcl.Dialogs,
  Vcl.Forms, Vcl.StdCtrls;

type
  TRankingDataForm = class(TForm)
  private
    FEntries: TList<TRankingEntry>;
    FList: TListView;
    FName, FPoints, FPath: TEdit;
    FAdd, FRemove, FUp, FDown, FClear, FBrowse, FOK: TButton;
    FLoading: Boolean;
    FJson: UTF8String;
    function AddButton(const ACaption: string; X, Y, W: Integer; Action: TNotifyEvent): TButton;
    function AddEdit(const ACaption: string; X, Y, W: Integer): TEdit;
    function SelectedIndex: Integer;
    procedure Rebuild(Selected: Integer);
    procedure DisplaySelection;
    procedure OnSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure OnEdit(Sender: TObject);
    procedure OnAdd(Sender: TObject);
    procedure OnRemove(Sender: TObject);
    procedure OnMove(Sender: TObject);
    procedure OnBrowse(Sender: TObject);
    procedure OnClear(Sender: TObject);
    procedure OnSave(Sender: TObject);
  public
    constructor CreateEditor(const Entries: TRankingEntries);
    destructor Destroy; override;
  end;

constructor TRankingDataForm.CreateEditor(const Entries: TRankingEntries);
var
  OwnerWindow: HWND;
  Work: TRect;
  Col: TListColumn;
  CancelButton: TButton;
begin
  inherited CreateNew(nil);
  FEntries := TList<TRankingEntry>.Create;
  FEntries.AddRange(Entries);
  Caption := 'ランキング演出 — 画像付きランキング';
  BorderStyle := bsDialog;
  BorderIcons := [biSystemMenu];
  Position := poDesigned;
  ClientWidth := 754;
  ClientHeight := 523;
  Font.Name := 'Yu Gothic UI';
  Font.Size := 10;
  Scaled := True;

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(16, 16, 722, 264);
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  FList.OnSelectItem := OnSelect;
  Col := FList.Columns.Add;
  Col.Caption := '順位';
  Col.Width := 65;
  Col := FList.Columns.Add;
  Col.Caption := '名称';
  Col.Width := 258;
  Col := FList.Columns.Add;
  Col.Caption := 'ポイント';
  Col.Width := 102;
  Col := FList.Columns.Add;
  Col.Caption := '画像ファイル';
  Col.Width := 274;

  FAdd := AddButton('追加(&A)', 16, 292, 105, OnAdd);
  FRemove := AddButton('削除(&D)', 129, 292, 105, OnRemove);
  FUp := AddButton('上へ(&U)', 242, 292, 105, OnMove);
  FDown := AddButton('下へ(&J)', 355, 292, 105, OnMove);
  FName := AddEdit('名称(&N)', 16, 345, 476);
  FPoints := AddEdit('ポイント(&P)', 507, 345, 231);
  FPath := AddEdit('画像ファイル(&I)', 16, 413, 601);
  FBrowse := AddButton('参照(&B)…', 633, 411, 105, OnBrowse);
  FClear := AddButton('文字のみへ戻す(&T)', 16, 475, 154, OnClear);
  FOK := AddButton('保存(&S)', 514, 475, 106, OnSave);
  FOK.Default := True;
  CancelButton := AddButton('キャンセル', 632, 475, 106, nil);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;

  OwnerWindow := GetActiveWindow;
  Work := Screen.MonitorFromWindow(OwnerWindow, mdPrimary).WorkAreaRect;
  Left := Work.Left + Work.Width div 2;
  Top := Work.Top + Work.Height div 2;
  if OwnerWindow <> 0 then RecreateAsPopup(OwnerWindow);
  HandleNeeded;
  ScaleForPPI(Min(CurrentPPI, Min(MulDiv(96, Work.Width, 780),
    MulDiv(96, Work.Height, 560))));
  Left := Work.Left + (Work.Width - Width) div 2;
  Top := Work.Top + (Work.Height - Height) div 2;

  Rebuild(0);
  if FEntries.Count > 0 then ActiveControl := FList else ActiveControl := FAdd;
end;

destructor TRankingDataForm.Destroy;
begin
  FLoading := True;
  FEntries.Free;
  inherited;
end;

function TRankingDataForm.AddButton(const ACaption: string; X, Y, W: Integer;
  Action: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.SetBounds(X, Y, W, 32);
  Result.OnClick := Action;
end;

function TRankingDataForm.AddEdit(const ACaption: string; X, Y, W: Integer): TEdit;
var LabelControl: TLabel;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(X, Y, W, 30);
  Result.OnChange := OnEdit;
  LabelControl := TLabel.Create(Self);
  LabelControl.Parent := Self;
  LabelControl.SetBounds(X, Y - 21, W, 18);
  LabelControl.Caption := ACaption;
  LabelControl.FocusControl := Result;
end;

function TRankingDataForm.SelectedIndex: Integer;
begin
  if FList.Selected = nil then Exit(-1);
  Result := FList.Selected.Index;
end;

procedure TRankingDataForm.Rebuild(Selected: Integer);
var
  Row: TListItem;
  Entry: TRankingEntry;
begin
  FLoading := True;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for var I := 0 to FEntries.Count - 1 do
    begin
      Entry := FEntries[I];
      Row := FList.Items.Add;
      Row.Caption := IntToStr(I + 1);
      Row.SubItems.Add(Entry.Name);
      Row.SubItems.Add(Entry.Points);
      Row.SubItems.Add(ExtractFileName(Entry.ImagePath));
    end;
    if (Selected >= 0) and (Selected < FList.Items.Count) then
    begin
      FList.Selected := FList.Items[Selected];
      FList.ItemFocused := FList.Selected;
      FList.Selected.MakeVisible(False);
    end;
  finally
    FList.Items.EndUpdate;
    FLoading := False;
  end;
  DisplaySelection;
end;

procedure TRankingDataForm.DisplaySelection;
var
  Index: Integer;
  Entry: TRankingEntry;
begin
  Index := SelectedIndex;
  Entry := Default(TRankingEntry);
  if Index >= 0 then Entry := FEntries[Index];
  FLoading := True;
  try
    FName.Text := Entry.Name;
    FPoints.Text := Entry.Points;
    FPath.Text := Entry.ImagePath;
    FName.Enabled := Index >= 0;
    FPoints.Enabled := Index >= 0;
    FPath.Enabled := Index >= 0;
    FBrowse.Enabled := Index >= 0;
    FRemove.Enabled := Index >= 0;
    FUp.Enabled := Index > 0;
    FDown.Enabled := (Index >= 0) and (Index < FEntries.Count - 1);
    FAdd.Enabled := FEntries.Count < MAX_RANKING_ENTRIES;
  finally
    FLoading := False;
  end;
end;

procedure TRankingDataForm.OnSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not FLoading then DisplaySelection;
end;

procedure TRankingDataForm.OnEdit(Sender: TObject);
var
  Entry: TRankingEntry;
  Row: TListItem;
begin
  if FLoading then Exit;
  Row := FList.Selected;
  if Row = nil then Exit;
  Entry.Name := Trim(FName.Text);
  Entry.Points := Trim(FPoints.Text);
  Entry.ImagePath := Trim(FPath.Text);
  FEntries[Row.Index] := Entry;
  Row.SubItems[0] := Entry.Name;
  Row.SubItems[1] := Entry.Points;
  Row.SubItems[2] := ExtractFileName(Entry.ImagePath);
end;

procedure TRankingDataForm.OnAdd(Sender: TObject);
begin
  if FEntries.Count >= MAX_RANKING_ENTRIES then Exit;
  Rebuild(FEntries.Add(Default(TRankingEntry)));
  FName.SetFocus;
end;

procedure TRankingDataForm.OnRemove(Sender: TObject);
var Index: Integer;
begin
  Index := SelectedIndex;
  if Index < 0 then Exit;
  FEntries.Delete(Index);
  Rebuild(Min(Index, FEntries.Count - 1));
end;

procedure TRankingDataForm.OnMove(Sender: TObject);
var Index, NewIndex: Integer;
begin
  Index := SelectedIndex;
  if Index < 0 then Exit;
  if Sender = FUp then NewIndex := Index - 1 else NewIndex := Index + 1;
  if not InRange(NewIndex, 0, FEntries.Count - 1) then Exit;
  FEntries.Exchange(Index, NewIndex);
  Rebuild(NewIndex);
end;

procedure TRankingDataForm.OnBrowse(Sender: TObject);
var Picker: TOpenDialog;
begin
  Picker := TOpenDialog.Create(Self);
  try
    Picker.Title := 'ランキングで表示する画像を選択';
    Picker.Filter := '画像ファイル|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.tif;*.tiff;*.ico|すべてのファイル|*.*';
    Picker.Options := [ofFileMustExist, ofPathMustExist, ofNoChangeDir, ofEnableSizing];
    Picker.FileName := FPath.Text;
    if Picker.Execute(Handle) then FPath.Text := Picker.FileName;
  finally
    Picker.Free;
  end;
end;

procedure TRankingDataForm.OnClear(Sender: TObject);
begin
  if MessageBoxW(Handle, '画像付きランキングの設定をクリアし、メモの内容で表示しますか？',
    'ランキング演出', MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) = IDYES then
  begin
    FJson := '';
    ModalResult := mrOk;
  end;
end;

procedure TRankingDataForm.OnSave(Sender: TObject);
begin
  for var I := 0 to FEntries.Count - 1 do
    if FEntries[I].Name = '' then
    begin
      Rebuild(I);
      MessageBoxW(Handle, '名称を入力してください。', 'ランキング演出', MB_OK or MB_ICONWARNING);
      FName.SetFocus;
      Exit;
    end;
  FJson := UTF8String(WriteImageRanking(FEntries.ToArray));
  if Length(FJson) > MAX_IMAGE_JSON_BYTES then
  begin
    MessageBoxW(Handle, '画像付きランキングの設定が保存上限（16 KB）を超えています。行数や入力の長さを減らしてください。',
      'ランキング演出', MB_OK or MB_ICONWARNING);
    Exit;
  end;
  ModalResult := mrOk;
end;

function EditRankingImages(const Entries: TRankingEntries; out Json: UTF8String): Boolean;
var Dialog: TRankingDataForm;
begin
  Dialog := TRankingDataForm.CreateEditor(Entries);
  try
    Result := Dialog.ShowModal = mrOk;
    if Result then Json := Dialog.FJson;
  finally
    Dialog.Free;
  end;
end;

end.
