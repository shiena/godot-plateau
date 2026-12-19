# CityGMLの取り込み処理を移行する

対象は旧版のアドオンを使用しているプロジェクトです。更新前にシーンと関連リソースをバックアップします。GDExtensionとGDScriptは同じコミットのものを使用します。

## 基準点を設定する

旧版の `get_center_point(zone)` を用途に応じて置き換えます。

| 用途 | 使用するメソッド |
|---|---|
| 元データの座標系で中心を取得 | `model.get_source_center()` |
| メッシュ抽出の基準点を取得 | `model.get_projected_center(zone, axes, scale)` |
| 基準点の緯度、経度、高さを取得 | `geo.unproject(Vector3.ZERO)` |

次の例では、読み込み済みの `model` を使用します。複数のファイルを重ねる場合は、すべてのファイルに同じ基準点を設定します。

```gdscript
var options := PLATEAUMeshExtractOptions.new()
options.coordinate_zone_id = 9
options.reference_point = model.get_projected_center(
    options.coordinate_zone_id, options.coordinate_system, options.unit_scale
)
```

## メッシュの粒度を変更する

旧版の `convert(mesh_array, target)` は廃止しました。読み込み済みのモデルと抽出条件を渡します。元のCityGMLに基づいて再抽出するため、Godotで編集した頂点や材質は引き継ぎません。

```gdscript
var converter := PLATEAUGranularityConverter.new()
converter.grid_count = 1
var levels := converter.convert(
    model, options, PLATEAUGranularityConverter.CONVERT_GRANULARITY_AREA
)
```

戻り値はLODごとの階層です。子ノードは `get_children()` で取得します。粒度を推定する `detect_granularity()` は廃止しました。指定した粒度を呼び出し側で保持します。

| 値 | 粒度 |
|---:|---|
| 0 | 部位単位 |
| 1 | 主要地物単位 |
| 2 | 地域単位 |
| 3 | 主要地物内の材質単位（変換時のみ） |

旧版の画面では0と2の表示が逆になっていました。既存の設定値は意図した粒度と照らし合わせてください。

## 非同期で取り込む

同期処理を実行していた `PLATEAUCityModelScene.import_gml_async()` と `gml_imported` は廃止しました。同期処理には `import_gml()` を使います。非同期処理には次の手順を使います。

```gdscript
func import_city(path: String, target: Node3D) -> void:
    var model := PLATEAUCityModel.new()
    model.load_async(path)
    var loaded: bool = await model.load_completed
    if not loaded:
        return
    var options := PLATEAUMeshExtractOptions.new()
    options.reference_point = model.get_projected_center(options.coordinate_zone_id)
    model.extract_meshes_async(options)
    var levels: Array[PLATEAUMeshData] = await model.extract_completed
    if levels.is_empty() or not is_instance_valid(target):
        return
    var importer := PLATEAUImporter.new()
    var geo := PLATEAUGeoReference.new()
    geo.reference_point = options.reference_point
    var city := importer.import_to_scene(levels, "City", geo, options, path)
    importer.free()
    if city:
        target.add_child(city)
```

## エディターと道路編集の変更を確認する

- ドックとツールメニューは共通の変換画面を開きます。座標設定を確認するには、取り込んだ都市またはその子を選択し、［Edit GeoReference］をクリックします。
- 道路編集APIの7メソッドを再公開しました。旧版で呼び出していた場合は、以下の変更内容を確認します。
- 既存のタイルには[入口シーンの更新手順](tiles.ja.md#既存の区画で読み込み処理を更新する)を使用できます。

### 道路の編集結果を確認する

エディターで操作する手順は[Godotで道路を編集する](road-editor.ja.md)を参照してください。

道路編集パネルはLOD1の道路面やLOD2・3の交通領域から区間を生成します。幅から推定した車線数や進路は、実際の交通規制と異なる場合があります。

| 呼び出し | 結果と注意点 |
|---|---|
| `road.align_lane_borders()` | 各車線の進行方向に対して、始点と終点の境界線を左から右にそろえます。 |
| `lane.split(2)` | 分割した車線の配列を返します。元の道路は変更しません。分割数は2～64です。分割できない場合は空の配列を返します。 |
| `model.split_lanes_by_width(3.0)` | 連続区間の各車線について、最も狭い箇所を基準に分割数を推定します。変更した道路数を返します。環状区間や分割後に64車線を超える区間は対象外です。 |
| `walk.try_merge_neighbor(other)` | 内側と外側の端点が一致すると、`walk`を更新して`true`を返します。`other`は元の一覧に残ります。 |
| `model.merge_road_groups()` | 車線の向き、属性、端点が一致する連続区間を統合します。統合で減った道路数を返します。 |
| `model.convert_road_to_intersection(road)` | 道路を同じIDの交差点に置き換えます。交差点に直接つながる道路や環状の道路は変換できません。 |
| `model.convert_intersection_to_road(junction)` | 変換時に保存した車線と歩道を復元します。元の道路情報がない場合は、車線が対応する2方向の道路を直線でつなぎます。三差路などの分岐は変更しません。 |

相互変換に失敗すると`null`を返します。成功した場合は戻り値を使って編集を続けます。

`split_lanes_by_width()`は、車線の自動分割後に交差点の進路を再生成します。第2引数に`false`を指定すると、影響を受けた交差点の進路を消去します。経路を調べる前に各交差点で`build_tracks()`を呼び出します。

```gdscript
var model := PLATEAURnModel.create_from_mesh_data(road_mesh_data_array)
var split_count := model.split_lanes_by_width(3.0)
var removed_count := model.merge_road_groups()
print(split_count, " roads split, ", removed_count, " roads absorbed")
var saved := var_to_bytes(model.serialize())
var restored := PLATEAURnModel.deserialize(bytes_to_var(saved))
for road in restored.get_roads():
    print(road.id, road.get_gml_ids())
```

統合後の`gml_id`は先頭の地物IDです。元の地物ごとに属性を照会するには、`get_gml_ids()`で取得したIDを元の都市モデルと照合します。この一覧は道路単位です。統合後の三角形ごとに元の地物を特定する情報は含みません。

[道路表示スクリプト](../project/addons/plateau/plateau_road_display.gd)を使う場合は、編集後に`regenerate(model)`を呼び出します。道路の統合後は対象IDを指定せず、削除された道路の表示も更新します。

## 動作を確認する

サブモジュールを取得し、対象環境のGDExtensionを用意します。リポジトリのルートで次のコマンドを実行します。実行ファイルのパスは利用環境に合わせて変更します。

```powershell
python -X utf8 run_godot_tests.py "C:/Godot/Godot_v4.5.1-stable_win64_console.exe"
```

テストは一時プロジェクトで実行します。すべて成功すると `28 regression tests passed` と表示されます。新宿の実データを使う移動試験はこの28件に含まれません。
