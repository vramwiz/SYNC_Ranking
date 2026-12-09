# SYNC_Ranking 作業ノート

## プロジェクトの前提

- コピー元は `D:\DelphiProg\MyApp\SYNC_WeatherFX`。本番は `SYNC_Ranking.dproj` / `SYNC_Ranking.auf2` の1つ。グループは「SYNC」、登録名は「ランキング演出」。メディアオブジェクトの初期画像として非乗算 RGBA をホストへ渡す。
- 操作は [README.md](README.md)、開発仕様は [docs/SPECIFICATION.md](docs/SPECIFICATION.md) を参照する。
- 共通化した基盤は Delphi のビルド設定、SDK 型定義、設定項目登録処理、リソース、ライセンス。v1.0.1 から書体選択は AviUtl2 2.1.21 以降の標準 `FILTER_ITEM_FONT` を使用する。旧フォームとボタンは削除し、旧版の非表示項目 `フォント名` は互換読み取りのために残す。

## ビルド

Delphi 37.0 / Win64。IDE では `SYNC_Ranking.dproj` を直接開く。プロジェクトルートで `rsvars.bat` を呼び、MSBuild で Debug / Release の両方をビルドする。

```powershell
New-Item -ItemType Directory -Path Win64\BuildLogs -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Ranking.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Debug.log;verbosity=normal;encoding=UTF-8"'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Ranking.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Release.log;verbosity=normal;encoding=UTF-8"'
```

- 出力先は両構成とも `C:\ProgramData\aviutl2\Plugin\SYNC_Ranking\`。ビルド後イベントで DLL を AUF2 へコピーし、成功後に DLL を削除する。Release では RSM も削除する。検査・配置順は Debug、Release とする。
- ビルド後イベントの `copy ... && del ...` と Release の RSM 削除条件は WeatherFX の設定を継承している。デバッガーホストは両構成とも `D:\aviutl2_v2.1.16\aviutl2.exe`。
- DCU は `Win64\Debug\DCU` / `Win64\Release\DCU`。ビルドの警告0・エラー0、AUF2 の更新時刻・サイズ、DLL と Release RSM の削除を確認する。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を両方更新し、必要なら検索パスにフォルダーを追加する。IDE で開いたプロジェクトを外部更新した場合は開き直す。

## コメント・分割・文字コード

- ユニットの先頭に役割を書く。公開処理には入力と出力、重要な副作用を記載する。状態の有効範囲、画像・キャッシュとポインターの所有権は必要な箇所に記載する。
- 日本語を含む `.pas` / `.dpr` / `.ps1` は UTF-8 BOM と CRLF を使う。1ユニットは約1,500行を目安に責務で分割する。UI、描画、データ処理を分け、DFM を使うフォームは PAS と同じフォルダーに置く。
- SDK の定義を追加するときは型・順序・サイズ・配置を公式ヘッダーで照合する。ホスト所有ポインターはコールバックの外へ保持せず、Delphi の例外は DLL 境界で捕捉する。

## データと描画

- メモは最大10,000件。画像付きランキングは SDK の非表示データ項目「画像ランキングJSON」に UTF-8 の JSON を保存する。SDK の1項目あたりの上限は16 KB。画像パスにはファイル選択ダイアログから得た絶対パスを保存する。登録順に順位を付け、空の JSON ではメモを使う。仕様の SDK 定義は [FILTER_ITEM_DATA](https://github.com/aviutl2/aviutl2_sdk_mirror/blob/main/include/aviutl2_sdk/filter2.h) を参照。
- `Ranking_Data.pas` がデータと順位からページ・発表・切り替えを決定する。`Ranking_Renderer.pas` のインスタンスはエフェクトごとに生成される。背景、見出し、カード、切り替え中のページ、読み込んだ画像、同一設定の直近フレームを再利用する。画像はキャッシュ生成時にファイルを閉じ、表示ページにある画像の更新・消失をファイル情報で検出する。
- 画面比率の初期値は「シーンに合わせる」。16:9、1:1、9:16を明示した場合は、その縦横比でシーンに収まる最大寸法の画像をAviUtl2に渡す。プリセットの反映では現在の画面比率を引き継ぐ。
- `Ranking_Design.pas` は出力画像の短辺を720設計単位とし、比率に合わせて見出し・順位帯・余白を再配置する。描画バッファは各辺8,192ピクセル以下かつ総画素数16,777,216以下を受け付ける。

## プリセットの配色

添付されたランキング画像の白い行と濃い文字を基本にした。テレビ番組風はピンク地に黄色・青緑の順位帯、シンプルな情報表示は白と水色の交互行、表彰式風は赤地と金色の順位帯にメダルを重ねる。ゲーム結果発表風は黄色地の左に上位3件を大きく並べ、右に残りの順位を表示する。

横長2列型では装飾色を左列、枠色を右列の順位帯に使う。標準縦一覧型では枠色を交互行の色に混ぜる。王冠とメダルは順位の数字と一体で表示する。

## 検査

`Tests\run_tests.ps1` が本番 AUF2 を読み込み、登録、プリセットの反映、順位境界、両方向の発表、各演出・マーク、RGBA、画像の読み込み・消失、オブジェクト間の分離、画面比率ごとの出力寸法とページ切り替えを検査する。初期表示、各レイアウト、4種のプリセットの画像は既定で `Win64\Verification\Images` に保存する。コマンドライン検査と AviUtl2・IDE 上での操作確認は区別する。

## Setup

`Setup\make_release_zip.bat` で `SYNC_Ranking.zip` を作成し、カタログのXXH3-128を配布する本体に合わせる。初回公開タグは `v1.0.0`。手順と依存ツールは [Setup/README.md](Setup/README.md) を参照する。
