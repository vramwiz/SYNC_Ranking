# ライセンスと共通基盤の由来

ランキング演出（SYNC_Ranking） Copyright (c) 2026 VRAMの魔術師

本体は GNU General Public License v3.0 only（GPL-3.0-only）です。配布バイナリに対応するソースコードは、GitHub リリースと同じタグから入手できます。[GPL ライセンス全文](LICENSE) · [GitHub リリース](https://github.com/vramwiz/SYNC_Ranking/releases)

AviUtl2との接続には、VRAMの魔術師が作成したDelphi用SDKを使用しています。

## 継承元

- **SYNC_WeatherFX** から Delphi プロジェクト、DLL の公開関数、SDK 定義、フィルターテーブル登録、作業規則と Setup 一式を引き継いでいます。フィルターテーブルの共通基盤は SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine を経由した Syncroh2 / SYNC_Lyrics 由来です。
- v1.0.0 に含まれたフォント選択ダイアログは **SYNC_Headline** 由来で、v1.0.1 から AviUtl2 標準のフォント設定に置き換えています。本体は Delphi RTL / VCL と Windows の GDI+ を使用します。
