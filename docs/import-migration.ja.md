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
- 旧版の道路編集APIのうち、処理が未実装だった7メソッドを公開対象から外しました。対象は `split`、`try_merge_neighbor`、`align_lane_borders`、`convert_road_to_intersection`、`convert_intersection_to_road`、`merge_road_groups`、`split_lanes_by_width` です。
- 既存のタイルには[入口シーンの更新手順](tiles.ja.md#既存の区画で読み込み処理を更新する)を使用できます。

## 動作を確認する

サブモジュールを取得し、対象環境のGDExtensionを用意します。リポジトリのルートで次のコマンドを実行します。実行ファイルのパスは利用環境に合わせて変更します。

```powershell
python -X utf8 run_godot_tests.py "C:/Godot/Godot_v4.5.1-stable_win64_console.exe"
```

テストは一時プロジェクトで実行します。すべて成功すると `25 regression tests passed` と表示されます。新宿の実データを使う移動試験はこの25件に含まれません。
