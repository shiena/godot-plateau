# SDKの属性と西新宿の歩行デモを日英で表示する

既存の属性値と地物IDを保ち、表示時に言語を選びます。現在のブランチで以下の順に実装し、各タスクをGodot 4.8で検証します。

- [x] L10N-01 SDKで元のコードとコードリストの参照先を取得します。同期・非同期の読み込みと、結合した地物の保存・復元を確認します。
- [ ] L10N-02 建物と道路の標準コードに日英の対訳を用意します。コードリスト名による区別、独自辞書の追加、未登録時の原文表示を検証します。
- [ ] L10N-03 西新宿の街区に用途コードを保存します。建物名はGML ID、町名は原文で引き、右上の案内を日英で表示します。
- [ ] L10N-04 歩行中に言語を切り替える操作を追加します。操作ガイドも翻訳し、表示幅、選択中の建物、移動状態、拡張なしでの動作を確認します。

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
