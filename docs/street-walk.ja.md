# 西新宿の歩行デモ

西新宿の歩道を歩くGobotとSophiaを、前方、側面、背後から見ることができます。道路と建物は変換済みです。実行時にCityGMLの読み込みや地図のダウンロードは発生しません。

## 起動する

1. Godot 4.8で `project/project.godot` を開きます。
2. 初回のインポートが終わったら、[street_walk.tscn](../project/samples/street_walk/street_walk.tscn) を開きます。
3. F6を押します。Gobotが歩き始め、顔と全身が見える斜め前からカメラが追従します。

初めからSophiaで歩くには、シーンのルート `StreetWalk` を選び、インスペクターの［Character］を［Sophia］に変更して保存します。

画面下にキーとマウスの操作方法が表示されます。SpaceとPの右側には、次にそのキーを押したときの動作が表示されます。

Godotの起動時の言語が英語なら英語、それ以外なら日本語で表示します。Lキーを押すか、画面下の［English］または［日本語］をクリックすると、建物の案内と操作ガイドが同時に切り替わります。デモ以外の言語設定は変わりません。

| 操作 | 動作 |
| --- | --- |
| Tab | 建物の案内、輪郭、操作ガイドをまとめて非表示にします。もう一度押すと再表示します。非表示中もキー操作は有効です。 |
| S | GobotとSophiaを切り替えます。現在位置、速度の設定、カメラの向き、一時停止状態を維持します。 |
| Space | 押すたびに歩きとダッシュを切り替えます。押し続ける必要はありません。 |
| P | 移動を一時停止します。もう一度押すと、選択中の速度で再開します。 |
| C | 追従位置を側面、背後、斜め前の順に切り替えます。 |
| L | 日本語と英語を切り替えます。移動中も一時停止中も使えます。 |
| 左ドラッグ | カメラを回転します。手を離して約2.5秒で選択中の視点に戻り始めます。 |
| ホイール | カメラの距離を変更します。 |
| R | キャラクターを維持して開始位置と斜め前の視点に戻り、歩きに切り替えます。 |

## 周回経路

京王プラザホテル付近から都道4号沿いを進み、ホテルの脇を曲がって、都庁側から出発地点に戻ります。一周約1kmを、歩きでは毎秒0.96mで約17分21秒、ダッシュでは毎秒2.88mで約5分47秒で回ります。二周目以降も止まらず同じ方向に進みます。

![西新宿の歩行デモの周回経路](street-walk-loop.svg)

[周回経路](../project/samples/street_walk/block_loop.gd)はこの街区に合わせて設定しました。歩道が途切れる4か所にはデモ用の横断歩道を設けています。実際の横断歩道の位置や通行可否は示していません。

[追従カメラ](../project/samples/street_walk/walk.gd)は進行方向の少し先を使って向きを補間します。建物の壁や街路樹、街灯、植え込みなどが人物とカメラの間に入ると、カメラを人物に近づけます。

## 周辺の建物を確認する

右上に案内対象の町名、建物名、用途、地上階数、高さが表示されます。画面内で見えている建物の輪郭を水色で示します。歩行位置やカメラの向きに応じて、パネルと輪郭が一緒に切り替わります。建物が画面外にある場合や手前の物体で隠れている場合も、パネルで付近の建物を確認できます。左ドラッグで視点を回すと、建物を探せます。

初期視点でそのまま歩くと、京王プラザホテル、新宿ＮＳビル、東京都庁第一本庁舎、新宿住友ビルの順に案内し、再び京王プラザホテルに戻ります。表示する値は2023年度のCityGMLの属性です。高さは `bldg:measuredHeight` を使うため、簡略化されたLOD1の屋根の高さと異なる場合があります。町名は建物の住所から取得します。日本語の表示にはOSの日本語フォントを使います。

建物名と町名の英訳は[デモ専用の辞書](../project/samples/street_walk/places.csv)に収録しています。建物名はGML ID、町名は住所の原文で検索します。都庁の英語表記は[東京都の庁舎案内](https://www.english.metro.tokyo.lg.jp/w/000-101-000543)、新宿住友ビルは[住友不動産の英語案内](https://www.sumitomo-rd.co.jp/en/service/retail_facilities.html)を参照しました。用途には[SDKのコード別の翻訳辞書](localization.ja.md)を使います。訳がない場合は元の表記を表示します。

[SDKの属性とハイライトの使い方](landmarks.ja.md)には、結合したメッシュをGML IDで選択する例があります。

## 同梱素材と利用条件

**両キャラクターのモデルと画像は非商用向けです。** [GDQuestのGobotとSophia](https://github.com/gdquest-demos/godot-4-3D-Characters/tree/e825f67326ee3b26fdd10becb04514548755a0fc/src/addons)と[ライセンス](../project/samples/street_walk/GDQuest-LICENSE)をデモ内の `samples/street_walk/` に同梱しています。アドオンの `addons/plateau/` と配布用ZIPには含まれません。モデルと画像には[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.ja)が適用されます。デモの素材を別のプロジェクトに持ち込む前に、[出典と利用条件](../project/samples/street_walk/CREDITS.md)を確認してください。

別のGodot 4.8プロジェクトでデモを試すには、以下の3つのフォルダーをコピーします。ネイティブ拡張やCityGMLは不要です。

| コピー元 | コピー先 |
| --- | --- |
| `project/samples/street_walk/` | `res://samples/street_walk/` |
| `project/addons/plateau/highlight/` | `res://addons/plateau/highlight/` |
| `project/addons/plateau/localization/` | `res://addons/plateau/localization/` |

## 街区と歩行の設定

- [新宿区の3D都市モデル（2023年度）](https://www.geospatial.jp/ckan/dataset/plateau-13104-shinjuku-ku-2023)の地域メッシュ `53394525` を使用しました。出発地点にある都道4号のGML IDは `tran_59a02779-1467-4782-b9b9-420572c4604b` です。
- [変換スクリプト](../project/tests/bake_street.gd)で道路LOD2と建物LOD1を取り込み、歩道の長手方向をX軸に合わせました。水平距離と建物の高さを保ち、道路を平面に、歩道を車道より12cm高く設定しました。都庁付近で歩道に重なる3つの構造物には、元の標高から求めた約6.61mの高低差を残しています。
- 1単位を1mとし、両モデルの高さを約1.65mに合わせました。[Gobot](../project/samples/street_walk/gobot.gd)は付属の歩行アニメーションを移動距離に合わせて再生し、靴の接地を補正します。[Sophia](../project/samples/street_walk/gait.gd)は移動距離から足の位置を求め、膝や腕を動かします。ダッシュ時は両モデルに付属する `Run` を移動距離に合わせて再生し、[靴の接地](../project/samples/street_walk/foot_contact.gd)を補正します。
- 車道にはPoly Havenの[Asphalt 02](https://polyhaven.com/a/asphalt_02)、歩道には[Pavement 02](https://polyhaven.com/a/pavement_02)のカラー画像と法線マップを使用しました。建物の外観は[デモ用のシェーダー](../project/samples/street_walk/facade.gdshader)で描画します。窓や外壁、植栽、店舗、車両はデモ用の演出です。現地の店舗や交通状況は再現していません。

## 再変換と動作試験

以下のコマンドは `project/` で実行します。再変換する場合はSDKを有効にし、元データの `udx` フォルダーを指定します。この処理はデモの `shinjuku.res` を上書きします。

```sh
godot --headless --script res://tests/bake_street.gd -- /path/to/13104_shinjuku-ku_pref_2023_citygml_2_op/udx
```

動作試験では描画を有効にします。日英の案内と操作ガイド、キーとボタンによる言語切り替えを確認します。一周分の案内順と、実画面の描画結果に基づいて4棟の輪郭を試験します。25cm間隔で歩道または横断歩道を通ることと頭上の空間を確認します。両モデルの身長と接地、歩きとダッシュの切り替え、一時停止と再開、キャラクター変更、周回のつなぎ目、カメラの回転と視点変更を確認します。成功時は `street walk ok=true` と表示されます。

```sh
godot --resolution 1280x720 --script res://tests/street_walk.gd
```
