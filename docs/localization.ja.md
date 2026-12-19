# SDKの属性と西新宿の歩行デモを日英で表示する

既存の属性値と地物IDを保ち、表示時に言語を選びます。現在のブランチで以下の順に実装し、各タスクをGodot 4.8で検証します。

- [x] L10N-01 SDKで元のコードとコードリストの参照先を取得します。同期・非同期の読み込みと、結合した地物の保存・復元を確認します。
- [x] L10N-02 建物と道路の標準コードに日英の対訳を用意します。コードリスト名による区別、独自辞書の追加、未登録時の原文表示を検証します。
- [x] L10N-03 西新宿の街区に用途コードを保存します。建物名はGML ID、町名は原文で引き、右上の案内を日英で表示します。
- [x] L10N-04 歩行中に言語を切り替える操作を追加します。操作ガイドも翻訳し、表示幅、選択中の建物、移動状態、拡張なしでの動作を確認します。

## コードとコードリストを取得する

`PLATEAUCityModel.get_city_object_attributes(id)` の従来の属性には、元の説明が入ります。コードがある地物には `plateau:codes` も入ります。メッシュと結合後の地物にも同じ情報を保存します。以前に変換したデータでコードを使うには、元のGMLから再変換します。

```gdscript
const Codes = preload("res://addons/plateau/localization/plateau_codelist.gd")

func describe(model: PLATEAUCityModel, id: String, list_path: String) -> void:
    var fields := model.get_city_object_attributes(id)
    var labels := Codes.read_codelist(list_path)
    for entry in Codes.codes_for(fields, "bldg:usage"):
        print(entry.code_space, " ", entry.code, " ", labels.get(entry.code, entry.code))
```

`list_path` にはデータセット内の `codelists/Building_usage.xml` の絶対パスを指定します。指定したローカルファイルだけを読み込みます。`code_space` はGMLに記載された参照先で、相対パスの基準はGMLのあるフォルダーです。

各要素の `attribute` は、直近の `gml:id` からのXML要素名を `/` でつないだパスです。大文字と小文字を区別します。複数の値があれば、先頭のゼロを保った文字列でXMLの出現順に取得できます。

Godot 4.8で同期・非同期の読み込みと再読み込みを試験しました。LOD1とLOD2の結合シーンを保存・復元し、地物ごとの属性を照合しました。西新宿の京王プラザホテルでは、用途の「宿泊施設」とコード `403` の両方を確認しました。

## 属性の表示言語を選ぶ

[日英の翻訳辞書](../project/addons/plateau/localization/attributes.csv)は、国土交通省の[新宿区の3D都市モデル（2023年度）](https://www.geospatial.jp/ckan/dataset/plateau-13104-shinjuku-ku-2023)のコードリストを基に作成しました。対象は `Building_class`、`Building_usage`、`TransportationComplex_class`、`Road_function`、`Road_usage` の全50コードです。英訳はSDKの表示用です。

GodotでCSVをインポートすると、言語ごとに `Translation` が生成されます。変換済みの属性を使う場合は `addons/plateau/localization/` だけで動作します。初回のインポートはエディターを開くか、プロジェクトのフォルダーで `godot --headless --import` を実行します。

```gdscript
const Localizer = preload("res://addons/plateau/localization/plateau_localization.gd")

func show_usage(fields: Dictionary) -> void:
    var labels := Localizer.new()
    labels.locale = "en"
    print(labels.attribute_label(fields, "bldg:usage"))
    print(labels.code_label("Building_usage.xml", "403", "宿泊施設"))
```

`locale` の初期値は空文字列です。この場合は `TranslationServer.get_locale()` に従います。`ja` や `en` を指定すると、そのインスタンスだけの表示言語が変わります。表示中の文字列は切り替え後に取得し直します。

- 辞書のキーは拡張子を除いたコードリスト名とコード値を `/` でつなぎます。例として `Road_usage/1` と `Road_function/1` は別の項目です。
- `en_GB` に訳がなければ `en` を参照します。訳が存在しない場合は原文を返します。`code_label()` に原文を渡さなかった場合はコードを返します。
- `attribute_label()` はコードが1件の属性に使います。0件または複数件の場合は元の属性値を返します。複数の用途を個別に表示する場合は `codes_for()` で各コードを取得して `code_label()` に渡します。

### 独自の訳を追加する

```gdscript
var custom := Translation.new()
custom.locale = "en"
custom.add_message("Building_usage/403", "Hotel")
labels.add_translation(custom)
```

同じ言語の同じキーは、後から追加した辞書の訳を優先します。別のCSVからインポートした `Translation` も登録できます。

Godot 4.8で上記5種類のXMLと日本語の訳を照合し、全50コードの英訳を取得しました。`res://tests/localization.gd` で、同じ番号の区別、言語切り替え、独自辞書、旧データと未登録コードの扱いを検証しました。

## 西新宿の建物名と町名を表示する

[歩行デモ](street-walk.ja.md)の街区を再変換しました。用途の元コードだけを属性に追加し、実行時に元のGMLやコードリストを読み込まずに表示できるようにしました。建物名8件と町名2件の訳はデモにだけ同梱します。

Godot 4.8で8棟を順に選択し、640×360の画面内で英語の案内を確認しました。案内の切り替え中に言語を変更しても、表示中の建物と輪郭の透明度を維持します。

## 歩行中に言語を切り替える

Godotのロケールが英語の場合は英語で、それ以外は日本語で開始します。Lキーと画面下の言語ボタンで切り替えます。[操作ガイドの辞書](../project/samples/street_walk/controls.csv)はデモ専用です。デモ内だけで言語を切り替え、アプリのロケールを維持します。

Godot 4.8のWindows版で、デバッグ版とリリース版のSDKがそれぞれ回帰試験34件に合格しました。ネイティブ拡張を含めないプロジェクトでも、Forward+とCompatibilityの両方で歩行試験に合格しました。日英それぞれで640×360と1280×720の表示を確認しました。一時停止中に言語ボタンをクリックしても、ダッシュの設定、位置、カメラ、案内中の建物を維持します。
