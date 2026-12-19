# 地物の属性と西新宿の案内表示

現在の作業ブランチで次の順に進め、各タスクでGodot 4.8の動作を確認する。

- [x] LM-01 SDKで地物の名称と住所を取得する。直接検索、メッシュ抽出、結合後の属性が一致することを確かめる。
- [x] LM-02 結合メッシュでもGML IDで選べる汎用ハイライトを追加する。選択した地物の見える輪郭だけを描き、選択解除や遮蔽を試験する。
- [ ] LM-03 西新宿の変換処理で地物と三角形の対応、名称、町名、用途、階数、高さを保存し、実データを再変換する。
- [ ] LM-04 歩行経路とカメラから案内対象を決める。往復時の切り替わりと視点変更時の安定性を確認する。
- [ ] LM-05 右上の情報パネルと水色の輪郭を同期させる。距離は表示しない。両キャラクターで表示を確認し、使い方を更新する。

検証には新宿区の2023年度データの地域メッシュ `53394525` を使う。実行時は変換済みデータを利用し、地物数に比例してシーンのノードを増やさない。

## LM-01 名称と住所

`get_city_object_attributes(id)`、`PLATEAUMeshData.attributes`、結合地物の属性に共通のキーを追加した。`gml:name` は地物直下の空でない最初の名称を使う。住所は `xAL:LocalityName` など元データにある項目だけを返す。現行のlibcitygmlが直接の名称を落とすため、読み込み時にXMLを一度追加で走査する。変換済みの街区を表示する際には走査しない。

Godot 4.8で新宿の建物1,578件のうち名称9件、町名1,398件を取得した。道路は「都道4号」を確認した。非同期読み込みと再読み込み、結合したLOD1・LOD2の保存と復元を試験した。

## LM-02 地物を強調する

`project/addons/plateau/highlight/` はGDScriptとシェーダーだけで動く。カメラと同じビューポート内にハイライトを1個追加し、対象のメッシュを `source` に渡す。

```gdscript
const Highlight = preload("res://addons/plateau/highlight/plateau_highlight.gd")
var highlight := Highlight.new()

func _ready() -> void:
    add_child(highlight)

func select(source: MeshInstance3D, gml_id: String) -> bool:
    return highlight.select_feature(source, gml_id)
```

結合した静的メッシュでは、UV2とノードの `city_objects` から地物または部位の三角形を抽出する。対応表がない単独地物ではノードの `gml_id` を使う。該当する面がなければ選択を解除し、falseを返す。手動で解除するときは `highlight.clear()` を呼ぶ。色、線幅、透明度は `color`、`width`、`opacity` で指定する。

選択時に対象メッシュを走査する。選択中は対象の形状だけを別のビューポートに描き、元のシーンの深度テストを使って輪郭を重ねる。元のマテリアルには手を加えない。頂点シェーダーによる変形や透過部分の切り抜きは再現しない。

Godot 4.8のForward+とCompatibilityで `godot --script res://tests/highlight.gd` を実行し、選択、遮蔽、切り替え、カメラ投影の変更、解放を確認した。
