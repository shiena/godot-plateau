# Nishi-Shinjuku walk demo

## Gobot and Sophia

The demo includes GDQuest’s [Gobot](https://github.com/gdquest-demos/godot-4-3D-Characters/tree/e825f67326ee3b26fdd10becb04514548755a0fc/src/addons/gdquest_gobot) and [Sophia](https://github.com/gdquest-demos/godot-4-3D-Characters/tree/e825f67326ee3b26fdd10becb04514548755a0fc/src/addons/gdquest_sophia). The PLATEAU add-on package excludes this directory.

- Copyright © 2023–present GDQuest
- [Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-nc-sa/4.0/)
- [Original license notice](GDQuest-LICENSE)

The demo includes the original `gobot.glb` and `sophia.glb` files with embedded textures, plus Gobot’s open and closed eye textures. Godot scales both characters at runtime. The demo adjusts foot contact in Gobot’s walk cycle and animates Sophia’s walk procedurally. Both characters use their built-in run animations with foot contact adjustments. The models, textures, and adapted character animations are for noncommercial use under CC BY-NC-SA 4.0. Keep the attribution and license when sharing them.

## City geometry

[Project PLATEAU](https://www.mlit.go.jp/plateau/open-data/), Ministry of Land, Infrastructure, Transport and Tourism, Japan. [Shinjuku City 3D city model, fiscal year 2023](https://www.geospatial.jp/ckan/dataset/plateau-13104-shinjuku-ku-2023), mesh 53394525.

The demo uses a cropped, rotated, and flattened street scene from LOD2 roads and LOD1 buildings. The demo preserves the horizontal scale and LOD1 geometry heights. The panel uses names, addresses, usage, floor counts, and measured heights from CityGML. The measured height can differ from the simplified roof height. The loop keeps clearance beneath three elevated structures. The four added crossings, facade materials, pavement finishes, street furniture, trees, shops, and traffic are illustrative.

## Surface textures

[Poly Haven](https://polyhaven.com/license) provides the [Asphalt 02](https://polyhaven.com/a/asphalt_02) and [Pavement 02](https://polyhaven.com/a/pavement_02) diffuse and OpenGL normal maps under [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
