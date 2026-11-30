# SYNC_Ranking のZIP配布

`Setup\make_release_zip.bat` は、配置済みの `SYNC_Ranking.auf2` から `Setup\SYNC_Ranking.zip` を作成し、同じバイト列の XXH3-128 を `SYNC_Ranking.catalog.json` に記録します。

既定の本体の参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_Ranking\` です。ハッシュ計算には [xxHash公式のWindows版](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4) の `xxhsum.exe` を使用します。実行ファイルを `Win64\Dependencies\xxHash-0.8.4\` に置くか、PATHへ登録します。

```bat
Setup\make_release_zip.bat
```

本体やハッシュ計算ツールの場所を指定する場合は、次のように実行します。

```bat
Setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_Ranking" -XxhsumPath "D:\Tools\xxhsum.exe"
```

ZIPには本体、操作説明、GPLとAviUtl2 SDKのMITライセンス、第三者ライセンスの案内が入ります。同梱READMEの画像は、そのバージョンのGitHubタグを参照します。
