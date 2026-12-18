# PLATEAU SDKの更新に追従する

Unity版の更新に追従するための作業を、Godot版で確認できる動作ごとに分けました。優先順位は、既存機能の修正（P0）、動的タイルの出力と描画の改善（P1）、道路編集（P2）の順です。

**最初の作業はSDK-01です。** 高さ合わせの前後で同じ地物を選択できるかを確認します。動的タイルの作業はSDK-03から並行して進められます。新宿区全域を使ったノード数の上限対策と負荷試験は[高密度地域の対応タスク](large-city-tasks.ja.md)で扱います。

## 比較の基準

| 対象 | 比較した範囲と判断 |
|---|---|
| Godot版 | 初期実装の`bef042f`（2025年12月14日）から、作業ブランチの`8be8c02`まで。メタデータを保存する機能を含みます。 |
| Unity版の公開分 | 移植時の参照コミットは未確定です。初期実装直前の[Synesthesiasの`8e9cabb`](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/commit/8e9cabbdede5e0252dee799edebd5069307c722c)を仮の起点にしました。[v4.1.0-beta](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unity/releases/tag/v4.1.0-beta)、[v4.2.0](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unity/releases/tag/v4.2.0)、[v4.3.0](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unity/releases/tag/v4.3.0)を照合しました。v4.3.0の`Editor`、`Runtime`、`Tests`はSynesthesiasの`c732305`と一致します。 |
| Unity版の開発分 | [Synesthesiasのdev/v4の差分](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/compare/c732305d8b832cb01c83406fa147709660387a6a..bae6de019c6d6e3c735049ce9aa8e469137d56f0)を`bae6de0`（2026年11月10日）まで確認しました。以下では公開後の変更に「開発版」と記載します。 |
| Unreal Engine版 | [公開版v3.2.2](https://github.com/Project-PLATEAU/PLATEAU-SDK-for-Unreal/releases/tag/v3.2.2)と[Synesthesiasの`4ce3ef0`](https://github.com/Synesthesias/PLATEAU-SDK-for-Unreal/tree/4ce3ef086ab956afc98d947f89d6bfde6541c55a/Source)の`Source`は同一です。道路処理のC++実装を参照します。 |
| libplateau | [Godot版の固定先](https://github.com/shiena/libplateau/tree/101ea5be11e8a0ffcd9a4a5e1fc74fe41e48abba)には[地域単位のグループ分割修正](https://github.com/Synesthesias/libplateau/pull/285)が入っています。共通祖先`b7c9a1b`から[上流の`21416cd`](https://github.com/Synesthesias/libplateau/tree/21416cdeb1759d123640d82ab740f73b173cf9fd)までの`src`と`include`の変更は`map_attacher.cpp`だけです。 |

## P0　既存のデータと動作を保つ

- [ ] **SDK-01　高さ合わせの前後で地物の識別とマテリアルを維持する**（[Unity #578](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/578)、開発版[Unity #595](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/595)）
  - [高さ合わせ処理](../src/plateau/plateau_height_map_aligner.cpp)はUV1をlibplateauのUV4にも渡し、出力を先頭のマテリアルで1サーフェスにまとめています。地物の識別に使うGodotのUV2とlibplateauのUV4を相互に変換し、面とマテリアルの対応を保ちます。
  - **完了条件**　同名の子を持つ別グループと、2種類のマテリアルを持つメッシュで高さ合わせを2回実行します。辺を分割した後も各地物のGML ID、属性、マテリアルが一致し、グループの階層も残ります。[ポータブルシーン](../project/addons/plateau/plateau_portable.gd)を読み直して同じ場所を選択しても、同じIDを取得できます。

- [ ] **SDK-02　隣接する地形で航空写真の位置を合わせる**（開発版[Unity #599](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/599)、[libplateau #290](https://github.com/Synesthesias/libplateau/pull/290)）
  - Godot向けフォークのビルド変更を維持し、上流の頂点単位のUV計算を取り込みます。[データセットサンプル](../project/samples/dataset_sample.gd)の`_remap_mesh_uvs_to_geographic`にもウェブメルカトル投影を適用します。Godot側のV軸反転は1回にします。
  - **完了条件**　既知の緯度経度を持つ合成画像で四隅と中間点を検証します。隣接メッシュの共有頂点が同じ地図上の画素を指し、南北の反転がありません。デスクトップ版とモバイル版の既存のビルド設定を維持できます。

- [ ] **SDK-03　タイルの読み込みを中止した後や再初期化した後に古い処理を残さない**（[Unity #574](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/574)）
  - [タイル管理処理](../src/plateau/plateau_dynamic_tile.cpp)の`cancel_load()`は読み込み待ちだけを消去します。再初期化の前に`cleanup()`で読み込みと解放のキューを空にし、親子間の循環参照を解消します。カメラ移動で同じタイルの要求が重なった場合は、最新の要求を優先します。
  - **完了条件**　読み込み途中の中止、別のカタログでの再初期化、解放を繰り返します。旧タイルの再出現や二重生成がなく、外部参照を外すと親子のタイルとインスタンスが解放されます。

- [ ] **SDK-04　タイルの一括読み込みが完了したらGDScriptに通知する**（SDK-03の後、[Unity #553](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/553)、[#582](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/582)）
  - 既存の`tile_loaded`、`tile_unloading`、`tile_unloaded`を維持し、複数フレームにわたる生成の完了をシグナルで通知します。カメラ追従の停止と、手動で要求した処理の進行を分けます。
  - **完了条件**　自動更新を停止し、カメラを指定せずに2枚を手動で読み込みます。各タイルの生成通知後に完了通知を1回受け取れます。空の更新、中止、ファイル欠落を成功として通知しません。

## P1　動的タイルを作成し、別の環境で利用できるようにする

[Unity版の動的タイル](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Documentation~/manual/dynamicTile.md)を参照します。Godot版には読み込み用の`PLATEAUDynamicTileManager`とJSON変換用の`PLATEAUDynamicTileMetaStore`があります。[既存のサンプル](../project/samples/streaming_sample.gd)は実行中にGMLを読み込みます。SDK-05では生成済みタイルを読み込む例を追加します。

- [ ] **SDK-05　Converterからタイルとカタログを出力する**（[Unity #555](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/555)、[TileImporter](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Runtime/CityImport/Import/TileImporter.cs)）
  - [Converter](../project/addons/plateau/plateau_converter_dialog.gd)に動的タイル出力を追加します。まずズームレベル10で地域単位の`PackedScene`を保存します。JSONには共通原点、相対アドレス、範囲、地物群、ズームレベル、LODを記録します。[Importer](../src/plateau/plateau_importer.cpp)と地物情報の保存処理を共用します。
  - **完了条件**　同梱の`libplateau/data/日本語パステスト/tile_test/tran/`の2ファイルを変換します。元のGMLにアクセスできない状態で、カタログから両方を読み込み、境界の位置と地物IDを確認できます。既存の単一シーン出力も選べます。

- [ ] **SDK-06　距離に応じた3段階のタイルを生成する**（SDK-05の後、[Unity #570](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/570)、[解像度設定](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Runtime/CityImport/Config/DynamicTileImportConfig.cs)）
  - 3次メッシュを基準に、近距離のレベル11では2×2に分割し、中距離の10では維持します。遠距離の9では隣接する最大4区画を結合します。2次メッシュ単位の大型パッケージは結合対象から外します。テクスチャの各辺の既定倍率は11で等倍、10で1/4です。
  - **完了条件**　隣接区画の一部が欠けた入力で、近距離から遠距離までカメラを往復させます。切替完了後に同じ地物の重複や欠落がありません。高解像度に固定した区画と別の地物群も正しく表示されます。

- [ ] **SDK-07　出力先を移動してもタイルを読み込めるようにする**（SDK-05の後、[Unity #554](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/554)、[#573](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/573)、[#579](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/579)、[#591](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/591)）
  - Addressablesが担う参照解決を、カタログの配置先とGodotの`ResourceLoader`で実装します。シーンから参照するメッシュと画像も対象です。外部配布にはリソースパック（PCK）の利用を検証します。
  - **完了条件**　元の出力先を参照できない別のパスで、エディターとエクスポートしたアプリから同じタイルを表示できます。タイルを使わないプロジェクトのエクスポート設定は変わりません。

- [ ] **SDK-08　選択したタイルだけを編集して再生成する**（SDK-01、SDK-05の後、[Unity #552](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/552)、[#566](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/566)、[#567](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/567)）
  - エディターで選択したタイルに高さ合わせやマテリアル変更を適用します。生成したテクスチャとマテリアルは、再生成で置き換えるシーンから分けて保存します。
  - **完了条件**　2枚のうち1枚だけを2回再生成します。編集結果とLOD3道路のマテリアルが残り、参照切れがありません。対象外のタイルと共有画像は変化しません。

- [ ] **SDK-09　遠景のLOD1建物にLOD2の外観を投影する**（SDK-06、SDK-08の後、[Unity #590](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/590)）
  - HDRPの撮影処理に相当する機能を、独立した`World3D`と`SubViewport`で試作します。撮影画像をローカル座標で3方向から投影し、LOD2の外観がない場合は既存のマテリアルを使います。
  - **完了条件**　レベル9で屋根と側面の向きが合い、タイルの移動や再生成で投影がずれません。撮影前後で編集中のシーンの照明や環境設定が変わりません。

- [ ] **SDK-10　実行時に読み込むテクスチャのメモリ使用量を減らす**（独立、開発版[Unity #601](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/601)）
  - [画像の読み込み処理](../src/plateau/plateau_city_model.cpp)にはキャッシュがあります。同一データでCPUとGPUのメモリ使用量を測り、不透明画像の圧縮と一時画像の解放を検証します。透過画像を扱う場合や端末が圧縮形式に対応しない場合は、従来の処理を使います。
  - **完了条件**　同じ端末、GML、視点で変更前後のピーク使用量と読み込み時間を記録します。メモリ削減を確認でき、透明部分の表示とテクスチャ付きの再出力に問題がありません。

## P2　道路の編集結果を実行中に反映する

開発版の[Unity #603](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/603)を取り込む前提として、[Godot版の道路処理](../src/plateau/plateau_road_network.cpp)に残る未実装部分を分けました。SDK-11とSDK-12は移植時からの不足分です。

- [ ] **SDK-11　道路メッシュから道路ネットワークを構築する**（[Unity版の生成処理](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Runtime/RoadNetwork/Factory/RoadNetworkFactory.cs)、[UE版の生成処理](https://github.com/Synesthesias/PLATEAU-SDK-for-Unreal/blob/4ce3ef086ab956afc98d947f89d6bfde6541c55a/Source/PLATEAURuntime/Private/RoadNetwork/Factory/RoadNetworkFactory.cpp)）
  - 現在の`create_from_mesh_data()`は空のモデルを返します。まずLOD1の道路面から境界と接続関係を抽出し、既存の`PLATEAURnModel`に道路、車線、交差点、元のGML IDを格納します。
  - **完了条件**　直線と三差路のテストデータで、道路数と車線の接続先が期待値に一致します。SDK-05で使う隣接道路の入力でも空のモデルになりません。

- [ ] **SDK-12　道路の接続関係と編集内容を保存する**（SDK-11の後、[Unity版の保存処理](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Runtime/RoadNetwork/Data/RoadNetworkSerializer.cs)、[点の追加に関する修正 #568](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/568)）
  - 現在の`serialize()`と`deserialize()`は`factory_version`だけを扱います。道路、車線、歩道、交差点の参照をIDで保存し、復元時に接続し直します。点を追加する際は無効な境界線を検出します。
  - **完了条件**　幅員の変更と点の追加後に保存し、読み直しても位置、接続先、GML IDが一致します。旧形式と不正な参照を含む入力もクラッシュせずに処理できます。

- [ ] **SDK-13　編集した道路と交差点の路面・道路標示を再生成する**（SDK-11の後、[Unity #585](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/585)、開発版の[RuntimeRoadReproducer](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/blob/bae6de019c6d6e3c735049ce9aa8e469137d56f0/Runtime/RoadAdjust/RuntimeRoadReproducer.cs)）
  - GDScriptから編集対象を指定し、対象と隣接部分の`ArrayMesh`を更新します。路面と交差点で共通のマテリアルを使い、横断歩道は全配置、既存位置のみ、削除から選べるようにします。
  - **完了条件**　幅員を変えて2回再生成しても道路標示が重複しません。横断歩道の3設定を切り替えられ、対象外の道路と元のGML IDが維持されます。

## 次回の差分確認

各リポジトリで`git log --first-parent <前回のコミット>..origin/dev/v4`を確認します。Synesthesiasを`origin`とした場合の起点は、Unity版が`bae6de0`、UE版が`4ce3ef0`、libplateauが`21416cd`です。公開タグとの対応とGodot側の該当箇所を更新します。完了した項目には検証結果とコミットを記録します。

Unityのパッケージ更新、HDRP専用の設定、UEのBlueprint用ラッパーは各エンジンに固有です。Godot版では画面表示、保存結果、GDScriptからの操作を比較します。開発版の[Unity #596](https://github.com/Synesthesias/PLATEAU-SDK-for-Unity/pull/596)に含まれるDLL名の変更とMessagePackの生データ取得は、現行の属性辞書を使う範囲では保留します。
