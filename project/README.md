# PLATEAU SDK for Godot — Demo

## 日本語

1. Godot 4.8でこのフォルダーの `project.godot` をインポートします。
2. 初回のアセットのインポートが終わったら、`samples/street_walk/street_walk.tscn` を開いてF6を押します。デモ版ZIPではF5でも西新宿の歩行デモを起動できます。
3. 他のサンプルを試すには、`samples/` 内のシーンを開いてF6を押します。一部のサンプルには、別途CityGMLデータやネットワーク接続が必要です。

歩行デモはオフラインで動作します。Sでキャラクター、Spaceで歩きとダッシュ、Pで一時停止と再開、TabでUIの表示と非表示、Lで日本語と英語を切り替えます。

既存のプロジェクトには `addons/plateau/` だけをコピーします。デモのキャラクターと画像には非商用の利用条件があります。[素材の出典とライセンス](samples/street_walk/CREDITS.md)を確認してください。

## English

1. Import the `project.godot` in this folder with Godot 4.8.
2. Wait for the first asset import, open `samples/street_walk/street_walk.tscn`, and press F6. In the demo ZIP, F5 also starts the offline Nishi-Shinjuku walk.
3. Open other scenes in `samples/` and press F6 to run them. Some samples require CityGML data or a network connection.

Press S to switch characters, Space to walk or run, P to pause or resume, Tab to toggle the interface and L to switch between Japanese and English.

For an existing project, copy only `addons/plateau/`. The demo characters and their textures are for noncommercial use. See the [asset credits and licenses](samples/street_walk/CREDITS.md). Both release ZIPs include the SDK license in `addons/plateau/LICENSE.md`.
