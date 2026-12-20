<p align="center">
  <img src="project/addons/plateau/icon.svg" alt="PLATEAU SDK for Godot ロゴ" width="128" height="128">
</p>

<h1 align="center">PLATEAU SDK for Godot</h1>

<p align="center">
  Godot Engine 4.x 向けの PLATEAU SDK GDExtension です。<br>
  国土交通省が提供する3D都市モデル（CityGML）をGodotで利用できます。
</p>

[![PLATEAU SDK for Godotで西新宿の歩道を歩く様子](https://i.ytimg.com/vi/HjHKdD_XMuk/maxresdefault.jpg)](https://youtu.be/HjHKdD_XMuk)

[▶ YouTubeで西新宿の歩行デモを見る（30秒）](https://youtu.be/HjHKdD_XMuk)

## リリース版を使う

[GitHub Releases](https://github.com/shiena/godot-plateau/releases)で、用途に合わせてZIPを1つ選びます。

| ZIP | 使い方 |
| --- | --- |
| `godot-plateau-vX.Y.Z.zip` | アドオン単体です。展開した `godot-plateau/addons/plateau/` を既存のプロジェクトの `res://addons/plateau/` にコピーし、［プロジェクト設定］の［プラグイン］でPLATEAU SDKを有効にします。 |
| `godot-plateau-demo-vX.Y.Z.zip` | 同じアドオンと全サンプルを含む編集用プロジェクトです。展開したフォルダーの `project.godot` をGodot 4.8で開き、初回インポート後にF5を押すと西新宿の歩行デモが始まります。 |

キャラクターとその画像はデモ版だけに含まれます。[素材の利用条件](project/samples/street_walk/CREDITS.md)を確認してください。

## 機能

- CityGMLファイルの読み込み
- 3Dメッシュの生成と表示
- LOD（Level of Detail）の選択
- 座標変換（地理座標 ↔ ローカル座標）
- テクスチャの読み込み（キャッシュ対応）
- PBRマテリアル対応（Metallic/Roughness/Emission）
- スムーズシェーディング（法線自動生成）
- 属性情報アクセス（GML ID、CityObjectType、属性）
- [建物と道路の属性コードを日英で表示](docs/localization.ja.md)（独自辞書も追加できます）
- UV座標によるRaycastベースのCityObject識別
- カメラ距離に基づく動的タイル読み込み
- 道路ネットワークデータ構造（車線、交差点、歩道）
- [道路・信号の編集とGeoJSON出力](docs/road-editor.ja.md)
- [サーバー取り込み、属性別マテリアル、地形変換、FBX出力](docs/parity.ja.md)
- 日本語表示名付きCityObjectType階層
- GMLファイルメタデータアクセス（グリッドコード、EPSG、地物タイプ）
- PLATEAUInstancedCityModelによる構造化された都市モデルインポート

## 主要クラス

### PLATEAUImporter (Node3D)
CityGMLファイルをインポートしてシーンに配置するノード。

```gdscript
var importer = PLATEAUImporter.new()
importer.gml_path = "path/to/your.gml"
importer.import_gml()
add_child(importer)
```

### PLATEAUCityModel (RefCounted)
CityGMLファイルの読み込みとメッシュ抽出を行うクラス。

```gdscript
var city_model = PLATEAUCityModel.new()
city_model.load("path/to/your.gml")

var options = PLATEAUMeshExtractOptions.new()
options.min_lod = 1
options.max_lod = 2

var mesh_data_array = city_model.extract_meshes(options)
```

### PLATEAUGeoReference (RefCounted)
座標変換を行うクラス。

```gdscript
var geo_ref = PLATEAUGeoReference.new()
geo_ref.zone_id = 9  # 東京
var local_pos = geo_ref.project(Vector3(35.6762, 139.6503, 0))  # 緯度, 経度, 高さ
```

### PLATEAUMeshExtractOptions (RefCounted)
メッシュ抽出オプション。

```gdscript
var options = PLATEAUMeshExtractOptions.new()
options.min_lod = 0
options.max_lod = 3
options.mesh_granularity = 1  # 0=最小地物, 1=主要地物, 2=地域単位
options.export_appearance = true
```

### PLATEAUMeshData (RefCounted)
抽出されたメッシュデータと属性情報を保持するクラス。

```gdscript
# メッシュとトランスフォームへのアクセス
var mesh: ArrayMesh = mesh_data.get_mesh()
var transform: Transform3D = mesh_data.get_transform()

# CityObject属性へのアクセス
var gml_id: String = mesh_data.get_gml_id()
var type: int = mesh_data.get_city_object_type()
var type_name: String = mesh_data.get_city_object_type_name()
var attributes: Dictionary = mesh_data.get_attributes()

# 特定の属性を取得（"/"区切りでネスト対応）
var building_id = mesh_data.get_attribute("bldg:buildingID")
var height = mesh_data.get_attribute("bldg:measuredHeight")

# RaycastヒットのUV座標からGML IDを取得（CityObject識別用）
var gml_id_from_hit = mesh_data.get_gml_id_from_uv(hit_uv)
```

### PLATEAUCityModelScene (Node3D)
PLATEAUシティモデルのルートノード。GeoReferenceとインポートしたGMLトランスフォームを管理。

```gdscript
var scene = PLATEAUCityModelScene.new()
scene.geo_reference = geo_ref
add_child(scene)
scene.import_gml("path/to/file.gml", import_options)

# 原点の緯度経度を取得
print("Origin: ", scene.latitude, ", ", scene.longitude)

# 全GMLトランスフォームを取得
for gml_transform in scene.get_gml_transforms():
    print(gml_transform.name)
```

### PLATEAUFilterCondition (Resource)
タイプ、LOD、パッケージによるCityObjectのフィルター条件。

```gdscript
var filter = PLATEAUFilterCondition.new()
filter.city_object_types = COT_Building | COT_Road
filter.min_lod = 1
filter.max_lod = 2

if filter.matches(mesh_data):
    # このメッシュを処理
    pass
```

### PLATEAUCityObjectTypeHierarchy (RefCounted)
日本語表示名付きのCityObjectType階層。

```gdscript
var hierarchy = PLATEAUCityObjectTypeHierarchy.new()

# 日本語の表示名を取得
var name = PLATEAUCityObjectTypeHierarchy.get_type_display_name(COT_Building)
# "建築物" を返す

# タイプからパッケージへ変換
var package = PLATEAUCityObjectTypeHierarchy.type_to_package(COT_RoofSurface)
# PACKAGE_BUILDING を返す
```

### PLATEAUDynamicTileManager (Node3D)
カメラ距離に基づく動的タイルローディングマネージャー。タイルを自動的にロード/アンロード。

```gdscript
var manager = PLATEAUDynamicTileManager.new()
add_child(manager)

# ズームレベルごとのロード距離を設定 (min_distance, max_distance)
manager.set_load_distance(11, Vector2(-10000, 500))   # 高詳細、近距離
manager.set_load_distance(10, Vector2(500, 1500))    # 中詳細
manager.set_load_distance(9, Vector2(1500, 10000))   # 低詳細、遠距離

# メタデータストアで初期化
manager.initialize(meta_store)
manager.tile_base_path = "res://tiles/"
manager.camera = $Camera3D
manager.auto_update = true

# シグナル
manager.tile_loaded.connect(_on_tile_loaded)
manager.tile_unloaded.connect(_on_tile_unloaded)
```

### PLATEAUGmlFile (RefCounted)
GMLファイルのメタデータにアクセスするためのクラス。

```gdscript
var gml = PLATEAUGmlFile.create("C:/path/to/udx/bldg/53394601_bldg_6697_op.gml")
if gml.is_valid():
    print("グリッドコード: ", gml.get_grid_code())        # 53394601
    print("地物タイプ: ", gml.get_feature_type())  # bldg
    print("EPSG: ", gml.get_epsg())                  # 6697
    print("データセットルート: ", gml.get_dataset_root_path())
    print("最大LOD: ", gml.get_max_lod())

    # GMLで参照されているテクスチャパスを取得
    var textures = gml.search_image_paths()
    for tex_path in textures:
        print("テクスチャ: ", tex_path)

    # グリッドコードの地理的範囲を取得
    var extent = gml.get_grid_extent()
    print("緯度: ", extent.min_lat, " - ", extent.max_lat)
```

### PLATEAUInstancedCityModel (Node3D)
インポートされたPLATEAU都市モデルのルートノード。メタデータを保持し、子ノードへのアクセスを提供。

```gdscript
# PLATEAUImporter.import_to_scene()で作成
var city_model: PLATEAUInstancedCityModel = importer.import_to_scene(
    mesh_data_array, "MyCity", geo_reference, options, gml_path
)
add_child(city_model)

# メタデータへのアクセス
print("Zone ID: ", city_model.zone_id)
print("緯度: ", city_model.get_latitude())
print("経度: ", city_model.get_longitude())
print("GMLパス: ", city_model.gml_path)

# 座標変換用のGeoReferenceを取得
var geo_ref = city_model.get_geo_reference()

# 子トランスフォームへのアクセス
for gml_transform in city_model.get_gml_transforms():
    print("GML: ", gml_transform.name)
    var lods = city_model.get_lods(gml_transform)
    print("利用可能なLOD: ", lods)
```

### PLATEAURnModel (RefCounted)
道路ネットワークデータのルートコンテナ。道路、交差点、歩道を含む。

```gdscript
var model := PLATEAURnModel.create_from_mesh_data(road_mesh_data_array)
model.split_lanes_by_width(3.0)
model.merge_road_groups()
for road in model.get_roads():
    print(road.get_gml_ids())
var mesh := model.generate_mesh()
```

3Dビューでの操作は[Godotで道路を編集する](docs/road-editor.ja.md)を参照してください。

[道路編集APIの使い方と制約](docs/import-migration.ja.md#道路の編集結果を確認する)を参照してください。

## サンプル

`project/samples/` ディレクトリにSDKの機能を示すサンプルシーンがあります。

### 西新宿の歩行デモ

[GobotとSophiaの歩行とダッシュを動画で見る（YouTube）](https://youtu.be/HjHKdD_XMuk)

Godot 4.8で [street_walk.tscn](project/samples/street_walk/street_walk.tscn) を開き、F6を押します。Gobotが[西新宿の約1kmの経路](docs/street-walk.ja.md#周回経路)を自動で周回し、カメラは顔と全身が見える斜め前から追従します。**S** でGobotとSophiaを切り替えられます。**Tab** で建物の案内、輪郭、操作ガイドの表示と非表示を切り替えます。**Space** で歩きとダッシュを切り替え、Pで一時停止と再開、Cで視点変更ができます。**L** または画面下の言語ボタンで、建物の案内と操作ガイドを日本語と英語で切り替えられます。右上に建物の名称や町名などを表示し、対象の建物を水色の輪郭で示します。[地物のハイライト](docs/landmarks.ja.md)はSDKからも利用できます。街区は変換済みで、追加のダウンロードは不要です。

GDQuestのGobotとSophiaはデモ専用の `project/samples/street_walk/` に同梱しています。配布用アドオンには含まれません。モデルと画像には **CC BY-NC-SA 4.0（非商用）** が適用されます。[操作方法とデータの出典](docs/street-walk.ja.md)、[素材の利用条件](project/samples/street_walk/CREDITS.md)を確認してください。

### 属性表示サンプル (`attributes_display_sample.tscn`)
建物クリック時に属性情報を表示する方法を示します。
- CityGMLファイルを読み込んでメッシュを抽出
- 建物を左クリックで属性を表示
- GML ID、CityObjectType、全属性を表示

### 属性色分けサンプル (`attributes_color_sample.tscn`)
属性に基づいて建物を色分けする方法を示します。
- 建物用途（`bldg:usage`）で色分け
- CityObjectTypeで色分け
- 浸水リスク（データに含まれる場合）で色分け

### APIサンプル (`api_sample.tscn`)
PLATEAU SDKの主要APIを示します（データセットフォルダ選択版）。
- **データセット選択**: PLATEAUデータセットフォルダを選択、パッケージとメッシュコードを選択
- **インポート**: 各種オプション（LOD、粒度、テクスチャ）で複数GMLを読み込み
- **エクスポート**: glTF/GLB/OBJ形式でメッシュを保存
- **粒度変換**: 最小地物/主要地物/地域単位の変換

### APIサンプルシンプル版 (`api_sample_simple.tscn`)
単一GMLファイルインポート用のシンプル版APIサンプル。
- **単一ファイルインポート**: 1つのCityGMLファイルを選択して読み込み
- **エクスポート**: glTF/GLB/OBJ形式でメッシュを保存
- **粒度変換**: メッシュ粒度レベルの変換
- シーン構成にPLATEAUInstancedCityModelを使用

### 地形サンプル (`terrain_sample.tscn`)
地形関連の機能を示します。
- 地形GML（DEM/TINデータ）の読み込み
- 地形メッシュからハイトマップを生成
- 建物を地形高さに合わせる
- ハイトマップをPNG画像で保存

### ベースマップサンプル (`basemap_sample.tscn`)
地図タイルダウンロード機能を示します。
- 国土地理院の地図タイルをダウンロード
- OpenStreetMapからタイルをダウンロード
- 複数タイルを結合してテクスチャを作成
- 地面メッシュにテクスチャを適用

### サンプルの使い方

1. Godotでサンプルプロジェクトを開く
2. サンプルシーンを実行
3. 「Import GML...」や「Load...」ボタンでCityGMLファイルを選択
4. UIで各機能をテスト

**注意**: PLATEAUのCityGMLデータは別途ご用意ください。[G空間情報センター](https://www.geospatial.jp/ckan/dataset/plateau)からダウンロードできます。

## エディタプラグイン

大規模な地域を取り込むには[区画ごとの変換、表示、配布の手順](docs/tiles.ja.md)を参照してください。

### PLATEAU Converter

CityGMLをプロジェクトにインポートしたり、外部フォーマットにエクスポートするためのエディタツールです。

**ツールを開く**: ツールメニュー → PLATEAU Converter...

#### Import to Project（プロジェクトへインポート）

1. PLATEAUドックで［Import CityGML...］をクリックします。
2. CityGMLファイルを選択します。
3. PLATEAU Converterで座標系、粒度、LOD範囲を指定します。
4. ［開いているシーンに追加］をクリックします。別のシーンとして保存する場合は、出力フォルダを選択して［Import to Project］をクリックします。

単一シーンでは、ルートに `PLATEAUInstancedCityModel` を使用します。メッシュとテクスチャは `meshes_*` フォルダ内の `.res` に保存します。変換ごとにフォルダを分けます。保存結果を読み直して検証した後に `.tscn` を差し替えます。

地物のIDと属性はシーン内に保存します。旧版で保存済みのシーンに属性がない場合は、元のCityGMLから再変換します。[APIの移行手順](docs/import-migration.ja.md)も参照してください。

#### Export to File（ファイルへエクスポート）

読み込んだメッシュを外部3Dフォーマットにエクスポートして、他のアプリケーションで使用できます。

- **対応フォーマット**: glTF (.gltf)、GLB (.glb)、OBJ (.obj)
- **用途**: 外部3Dソフトウェア、モバイルアプリ、Webビューア

使い方:
1. 「Import GML...」でCityGMLファイルを読み込み
2. エクスポートフォーマット（glTF/GLB/OBJ）を選択
3. 「Export to File」をクリックして保存先を選択

## ビルド方法

[godot-cpp 10.0.1-stable](https://github.com/godotengine/godot-cpp/releases/tag/10.0.1-stable) を使用します。既存の作業環境で更新した場合は `git submodule update --init godot-cpp` を実行します。アドオンの最低対応バージョンに合わせ、SConsとCMakeは既定でGodot 4.5のAPIを使います。

### 必要条件

- Python 3.8以上
- SCons 4.0以上
- CMake 3.25以上
- Visual Studio 2022 (Windows) / Ninja + Xcode (macOS)
- Git

#### Linux 追加要件

以下のパッケージをインストールしてください：

```bash
# Ubuntu/Debian
sudo apt-get install libgl1-mesa-dev libglu1-mesa-dev
```

#### macOS 追加要件

以下のHomebrewパッケージをインストールしてください：

```bash
brew install mesa-glu xz libdeflate ninja
```

### SConsでビルド（推奨）

SConsはlibplateauとgodot-plateauを自動的にビルドします。

#### 1. リポジトリのクローン

```bash
git clone --recursive https://github.com/shiena/godot-plateau.git
cd godot-plateau
```

#### 2. ビルド

```bash
# Windows (template_debug)
scons platform=windows target=template_debug

# Windows (template_release)
scons platform=windows target=template_release

# macOS
scons platform=macos target=template_release

# Linux
scons platform=linux target=template_release

# Android（ANDROID_HOMEまたはANDROID_SDK_ROOT環境変数が必要）
scons platform=android arch=arm64 target=template_release

# iOS（macOSとXcodeが必要）
scons platform=ios arch=arm64 target=template_release
```

ビルドされたライブラリは `bin/<platform>/` と `project/addons/plateau/<platform>/` にコピーされます。

#### ビルドオプション

```bash
# libplateauのビルドをスキップ（ビルド済みの場合）
scons platform=windows target=template_release skip_libplateau_build=yes

# macOS: Homebrewのカスタムプレフィックス（デフォルト: /opt/homebrew）
scons platform=macos target=template_release homebrew_prefix=/usr/local

# Linux: GCCの代わりにClangを使用（GCC 15+環境向け）
scons platform=linux target=template_release use_clang=yes
```

#### Androidビルド要件

- `ANDROID_HOME`または`ANDROID_SDK_ROOT`環境変数にAndroid SDKパスを設定
- Android NDKがインストール済み（デフォルトバージョン: 28.1.13356709）
- Ninjaビルドツール

```bash
# カスタムNDKバージョンの例
scons platform=android arch=arm64 target=template_release ndk_version=23.1.7779620
```

#### iOSビルド要件

- macOSとXcode、Command Line Toolsがインストール済み
- Ninjaビルドツール（`brew install ninja`）

### CMakeでビルド（代替方法）

#### 1. リポジトリのクローン

```bash
git clone --recursive https://github.com/shiena/godot-plateau.git
cd godot-plateau
```

#### 2. libplateauのビルド（初回のみ）

```bash
cmake -S libplateau -B build/windows/libplateau -G "Visual Studio 17 2022" -DPLATEAU_USE_FBX=OFF -DPLATEAU_USE_HTTP=OFF -DCMAKE_BUILD_TYPE:STRING="RelWithDebInfo" -DBUILD_LIB_TYPE=static -DRUNTIME_LIB_TYPE=MT
cmake --build build/windows/libplateau --config RelWithDebInfo --target plateau_combined
```

#### 3. godot-plateauのビルド

```bash
cmake -S . -B build -G "Visual Studio 17 2022" -DGODOTCPP_TARGET=template_debug
cmake --build build --config Release
```

ビルドされたDLLは `build/bin/windows/` と `project/addons/plateau/windows/` にコピーされます。

## プロジェクト構造

```
godot-plateau/
├── src/
│   ├── register_types.cpp/h
│   └── plateau/
│       ├── plateau_city_model.cpp/h           # CityModel, MeshDataクラス
│       ├── plateau_geo_reference.cpp/h        # 座標変換
│       ├── plateau_importer.cpp/h             # シーン構築
│       ├── plateau_mesh_extract_options.cpp/h
│       ├── plateau_gml_file.cpp/h             # GMLファイルメタデータ
│       ├── plateau_instanced_city_model.cpp/h # インポートした都市モデルルート
│       ├── plateau_city_model_scene.cpp/h     # CityModelScene, FilterCondition
│       ├── plateau_city_object_type.cpp/h     # タイプ階層
│       ├── plateau_dynamic_tile.cpp/h         # 動的タイル読み込み
│       └── plateau_road_network.cpp/h         # 道路ネットワークデータ
├── doc_classes/        # APIドキュメントXMLファイル
├── project/
│   ├── bin/
│   │   └── godot-plateau.gdextension
│   └── samples/
│       └── plateau_utils.gd    # サンプル用ユーティリティ関数
├── libplateau/         # サブモジュール
├── godot-cpp/          # サブモジュール
├── SConstruct          # SConsビルドスクリプト（推奨）
├── CMakeLists.txt      # CMakeビルドスクリプト（代替）
└── methods.py          # SConsヘルパー関数
```

## 既知の制限事項

### OBJエクスポート

OBJ形式でエクスポートする場合、libplateauはCityObject（建物）ごとに1つのグループを作成します。建物が多数（例：1990棟）ある場合、エクスポートされたOBJファイルには同数のグループが含まれます。このようなOBJファイルをGodotに再インポートすると、Godotのメッシュは256サーフェスまでに制限されているため、`MAX_MESH_SURFACES`エラーが発生する可能性があります。

**回避策**: エクスポート前にAREA粒度（`mesh_granularity = 2`）を使用して建物をより少ないメッシュに結合してください。

### モバイルプラットフォーム (iOS/Android)

以下のクラスはモバイルプラットフォームでは**利用できません**（ハイトマップ生成のlibpng依存のため）：

- `PLATEAUTerrain` - 地形メッシュからのハイトマップ生成
- `PLATEAUHeightMapData` - ハイトマップデータコンテナ
- `PLATEAUHeightMapAligner` - 建物の地形高さ合わせ
- `PLATEAUVectorTileDownloader` - 地図タイルダウンロード
- `PLATEAUTileCoordinate` - タイル座標ユーティリティ
- `PLATEAUVectorTile` - ダウンロードしたタイル情報

コア機能（CityGML読み込み、メッシュ抽出、座標変換）は全プラットフォームで動作します。

## 免責事項

このプロジェクトは [Godot Foundation](https://godot.foundation/) および [国土交通省](https://www.mlit.go.jp/) とは関係がなく、公式に承認またはスポンサーされているものではありません。

- 「Godot」およびGodotロゴはGodot Foundationの登録商標です。
- 「PLATEAU」は国土交通省のプロジェクトです。

## 使用方法

1. `project/bin/` フォルダを Godot プロジェクトの `addons/` にコピー
2. プロジェクト設定でプラグインを有効化
3. シーンに `PLATEAUImporter` ノードを追加
4. Inspector で GML ファイルパスを設定
5. `import_gml()` を呼び出してインポート

## ライセンス

- godot-plateau: MIT License
- libplateau: libplateau/LICENSE を参照

## 参考

- [Project PLATEAU](https://www.mlit.go.jp/plateau/)
- [PLATEAU SDK for Unity](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unity)
- [PLATEAU SDK for Unreal](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unreal)
- [3D-Tiles-For-Godot](https://github.com/Battle-Road-Labs/3D-Tiles-For-Godot)
- [Godot GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/index.html)
