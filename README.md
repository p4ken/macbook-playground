# DimFloor

M2 MacBook Air / Apple Silicon、macOS 14 以降向けの個人用常駐アプリです。暗所で輝度を最下段にしたとき、画面を消す代わりに半透明の黒いオーバーレイを表示します。Xcode、SwiftPM、外部ライブラリは使わず、Command Line Tools の `swiftc` でビルドします。

## 確認用プログラム

確認用プログラムは輝度キーがシステム定義イベントとして見えるか調べます。

```sh
mkdir -p build
swiftc -swift-version 5 -O tools/probe.swift \
  -framework AppKit -framework IOKit -o build/probe
./build/probe
```

1秒ごとに `lux` と輝度（OSの輝度ゲージ、0〜16）が表示されます。イベントが届けば F1/F2 の `keyCode` / `down` / `repeat` も表示されます（想定キーコードは F1=3、F2=2）。キーコードが表示されない環境では、DimFloor は下記の輝度ポーリング方式を使います。終了は Control-C です。

## ビルドと起動

```sh
./build.sh
```

VS Code の既定の Build タスクは `SIGN_ID="p4" ./build.sh` を実行します。

`SIGN_ID` が未指定の場合は ad-hoc 署名を使います。安定した署名 ID を使うには、以下の自己署名証明書を作成してください。

### 自己署名コード署名証明書

1. 「キーチェーンアクセス」を開き、「証明書アシスタント」→「証明書を作成」を選びます。
2. 名前を入力し、種類で「コード署名」を選択して証明書を作成します。
3. 証明書の正確な名前を `SIGN_ID` に設定してビルドします。

```sh
SIGN_ID="証明書の名前" ./build.sh
```

## アクセシビリティ設定

輝度ポーリング方式の DimFloor はアクセシビリティ許可を必要としません。ステータスメニューには設定画面を開く項目があります。

## 設定と動作

- メニューバーの月アイコンから有効/無効、オーバーレイの強制非表示を操作できます。
- 照度閾値は `UserDefaults` の `threshold`（既定値 10 lux）です。
- 100ms ごとに内蔵ディスプレイの輝度を確認します。暗所で下キーを押すと、OSの輝度ゲージ（0〜16）で `1 → 0.25 + α0.4 → 0.25 + α0.6 → 0.25 + α0.8 → 0` の順に変化します。初段に入るときだけ照度を判定し、以降の段階操作は照度の揺れで解除しません。`0.25` を書いてから 0.5秒以内に読み戻せない場合（下キーを押し続けた場合）は、オーバーレイを消して輝度 0 にします。アプリが輝度を書き込むのは、下キーで `0.25` に引き上げるときだけで、下げる方向には書き込みません。
- 暗所で上キーを押すと輝度はOSが決めた値のままになり、表示中のオーバーレイだけを消します。一瞬画面が暗くなる場合があります。
- 照度が取得できない場合は安全側として明所扱いにし、輝度変更への介入を行いません。
- 「輝度を自動調整」はオフにすることを推奨します。

## 状態機械テスト

AppKit を使わずに状態機械のテストを実行できます。

```sh
mkdir -p build && swiftc -swift-version 5 Sources/DimLogic.swift tools/DimLogicTest/main.swift -o build/dimlogic_test && ./build/dimlogic_test
```

## LaunchAgent

ビルド後に次のコマンドで `~/Applications/DimFloor.app` に配置し、ログイン時に起動する LaunchAgent を登録します。

```sh
./install-launchagent.sh
```

削除する場合:

```sh
./install-launchagent.sh uninstall
```
