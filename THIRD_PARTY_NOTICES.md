# ライセンスと共通基盤の由来

ランキング演出（SYNC_Ranking） Copyright (c) 2026 VRAMの魔術師

本体は GNU General Public License v3.0 only（GPL-3.0-only）です。配布バイナリに対応するソースコードは、GitHub リリースと同じタグから入手できます。[GPL ライセンス全文](LICENSE) · [GitHub リリース](https://github.com/vramwiz/SYNC_Ranking/releases)

## AviUtl ExEdit2 Plugin SDK

- 著作権 Copyright (c) 2025 Kenkun
- ライセンス MIT
- 対象 `Source/Lib/AviUtl2FilterTypes.pas` の SDK 型定義と編集 API の ABI 宣言
- [MIT ライセンス全文](ThirdParty/LICENSE.AviUtl2-SDK.txt)

## 継承元

- **SYNC_WeatherFX** から Delphi プロジェクト、DLL の公開関数、SDK 定義、フィルターテーブル登録、作業規則と Setup 一式を引き継いでいます。フィルターテーブルの共通基盤は SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine を経由した Syncroh2 / SYNC_Lyrics 由来です。
- **SYNC_Headline** のフォント選択ダイアログをベースにしています。本体は Delphi RTL / VCL と Windows の GDI+ を使用します。
