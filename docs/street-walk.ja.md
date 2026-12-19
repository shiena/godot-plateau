# 西新宿の歩行デモ

西新宿の歩道を歩くGobotとSophiaを、前方、側面、背後から見ることができます。道路と建物は変換済みです。実行時にCityGMLの読み込みや地図のダウンロードは発生しません。

## 起動する

1. Godot 4.8で `project/project.godot` を開きます。
2. 初回のインポートが終わったら、[street_walk.tscn](../project/samples/street_walk/street_walk.tscn) を開きます。
3. F6を押します。Gobotが歩き始め、約7秒かけてカメラが前方から背後に回り込みます。

初めからSophiaで歩くには、シーンのルート `StreetWalk` を選び、インスペクターの［Character］を［Sophia］に変更して保存します。

| 操作 | 動作 |
| --- | --- |
| Tab | GobotとSophiaを切り替えます。歩行位置、カメラの向き、一時停止状態を維持します。 |
| Space | 歩行を一時停止、再開します。 |
| C | 追従位置を側面、前方、背後の順に切り替えます。 |
| 左ドラッグ | カメラを回転します。手を離して約2.5秒で選択中の視点に戻り始めます。 |
| ホイール | カメラの距離を変更します。 |
| R | 選択中のキャラクターで、開始位置とカメラをリセットして歩行を再開します。 |

歩行は自動です。歩道上の約300mの直線を往復し、両端で半円を描いて折り返します。[追従カメラ](../project/samples/street_walk/walk.gd)は進行方向の少し先を使って向きを補間します。街路樹の幹や街灯の支柱が人物との間に入ると、カメラを人物に近づけます。

## 同梱素材と利用条件

**両キャラクターのモデルと画像は非商用向けです。** [GDQuestのGobotとSophia](https://github.com/gdquest-demos/godot-4-3D-Characters/tree/e825f67326ee3b26fdd10becb04514548755a0fc/src/addons)と[ライセンス](../project/samples/street_walk/GDQuest-LICENSE)をデモ内の `samples/street_walk/` に同梱しています。アドオンの `addons/plateau/` と配布用ZIPには含まれません。モデルと画像には[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.ja)が適用されます。デモの素材を別のプロジェクトに持ち込む前に、[出典と利用条件](../project/samples/street_walk/CREDITS.md)を確認してください。

別のGodot 4.8プロジェクトでデモを試すには、`project/samples/street_walk/` 一式を `res://samples/street_walk/` にコピーします。SDKは不要です。

## 街区と歩行の設定

- [新宿区の3D都市モデル（2023年度）](https://www.geospatial.jp/ckan/dataset/plateau-13104-shinjuku-ku-2023)の地域メッシュ `53394525` を使用しました。対象道路のGML IDは `tran_59a02779-1467-4782-b9b9-420572c4604b` です。
- [変換スクリプト](../project/tests/bake_street.gd)で道路LOD2と建物LOD1を取り込み、歩道の長手方向をX軸に合わせました。水平距離と建物の高さを保ち、道路を平面に、歩道を車道より12cm高く設定しました。
- 1単位を1mとし、両モデルの高さを約1.65mに合わせました。[Gobot](../project/samples/street_walk/gobot.gd)は付属の歩行アニメーションを移動距離に合わせて再生し、靴の接地を補正します。[Sophia](../project/samples/street_walk/gait.gd)は移動距離から足の位置を求め、膝や腕を動かします。
- 舗装にはPoly Havenのカラー画像と法線マップを使用しました。窓や外壁、植栽、店舗、車両はデモ用の演出です。現地の店舗や交通状況は再現していません。

## 再変換と動作試験

以下のコマンドは `project/` で実行します。再変換する場合はSDKを有効にし、元データの `udx` フォルダーを指定します。この処理はデモの `shinjuku.res` を上書きします。

```sh
godot --headless --script res://tests/bake_street.gd -- /path/to/13104_shinjuku-ku_pref_2023_citygml_2_op/udx
```

動作試験では描画を有効にします。歩道の三角形と経路の照合、両モデルの身長と接地、歩行中と一時停止中の切り替え、折り返し、カメラの回転と視点変更を確認します。成功時は `street walk ok=true` と表示されます。

```sh
godot --resolution 1280x720 --script res://tests/street_walk.gd
```
