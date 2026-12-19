"""Run regression scripts in an isolated copy of the SDK project."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent
FIXTURE = ROOT / "libplateau/data/日本語パステスト"
BUILDINGS = FIXTURE / "udx/bldg/53392642_bldg_6697_op2.gml"
ROADS = FIXTURE / "tile_test/tran"
TESTS = [
    ("partition", "records=402"),
    ("merged_features", "LOD2 buildings=8 features=540 raycast=8", FIXTURE),
    ("mesh_batches", "input=257", FIXTURE),
    ("align_surfaces", "ok=true"),
    ("map_uvs", "ok=true"),
    ("map_tiles", "map tiles ok=true"),
    ("parity", "parity ok=true", FIXTURE),
    ("roads", "ok=true", FIXTURE),
    ("road_save", "ok=true"),
    ("road_edit", "road edit ok=true"),
    ("road_display", "ok=true"),
    ("road_layer", "road layer ok=true", FIXTURE),
    ("tile_release", "tile release ok=true"),
    ("tile_queue", "ok=true"),
    ("write_tiles", "ok=true", ROADS, "res://out/city.tscn", "200"),
    ("runtime_budget", "ok=true"),
    ("write_tiles", "ok=true", ROADS, "res://district/city.tscn", "200", "levels"),
    ("tile_levels", "levels ok=true"),
    ("tile_transitions", "tile transitions ok=true"),
    ("tile_optimizer", "optimized tiles ok=true"),
    ("edit_tile", "rebuild twice ok=true"),
    ("import_scene", "CHECK import_scene ok=true", BUILDINGS),
    ("scene_hierarchy", "CHECK scene_hierarchy ok=true", BUILDINGS),
    ("projected_center", "CHECK axis=3", BUILDINGS),
    ("granularity", "CHECK granularity=3", BUILDINGS),
    ("import_dialog", "CHECK import_dialog ok=true", BUILDINGS),
    ("lod_ranges", "CHECK lod_ranges ok=true"),
    ("async_jobs", "CHECK async_jobs ok=true", BUILDINGS),
    ("type_lifetime", "CHECK type_lifetime ok=true"),
    ("overview_lod", "CHECK overview granularity=2", BUILDINGS),
    ("tile_replan", "CHECK tile_replan", BUILDINGS),
    ("scene_limits", "nodes=131201 changed_names=0"),
]


def run(engine, project, env, name, marker, *args, render_tiles=False):
    cmd = [engine, "--headless", "--path", project, "--quit-after", "1200",
           "--script", f"res://tests/{name}.gd", "--", *args]
    if render_tiles and name in ("map_tiles", "runtime_budget", "tile_levels", "tile_transitions", "tile_replan"):
        cmd[1:2] = ["--audio-driver", "Dummy", "--rendering-method", "gl_compatibility",
                    "--resolution", "600x360"]
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=180, env=env, encoding="utf-8", errors="replace")
    out = result.stdout
    failures = ("ERROR:", "ok=false", "leaked at exit", "instances were leaked")
    if name == "road_detail":
        print(out, flush=True)
    if result.returncode or marker not in out or any(error in out for error in failures):
        print(out, flush=True)
        raise SystemExit(f"{name} failed (exit {result.returncode}, expected {marker!r})")
    print(f"PASS {name}", flush=True)


def run_editor(engine, project, env):
    # Run the real plugin with a second plugin driving its controls in an isolated scene.
    probe = project / "addons/road_probe"
    probe.mkdir()
    shutil.copy2(project / "tests/road_editor.gd", probe / "probe.gd")
    (probe / "plugin.cfg").write_text(
        '[plugin]\nname="Road probe"\ndescription="Test"\nauthor="PLATEAU"\nversion="1"\nscript="probe.gd"\n',
        encoding="utf-8")
    (project / "road_test.tscn").write_text(
        '[gd_scene format=3]\n\n[node name="RoadTest" type="Node3D"]\n', encoding="utf-8")
    (project / "project.godot").write_text(
        'config_version=5\n[editor_plugins]\nenabled=PackedStringArray("res://addons/plateau/plugin.cfg", '
        '"res://addons/road_probe/plugin.cfg")\n', encoding="utf-8")
    result = subprocess.run([engine, "--headless", "--editor", "--path", project,
                             "--quit-after", "1200", "res://road_test.tscn", "--", ROADS],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                            timeout=180, encoding="utf-8", errors="replace")
    if result.returncode or "road editor ok=true" not in result.stdout or "ERROR:" in result.stdout:
        print(result.stdout, flush=True)
        raise SystemExit("road_editor failed")
    print("PASS road_editor", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", help="Path to the Godot console executable")
    parser.add_argument("--binary", type=Path, help="Override the extension with a local build")
    parser.add_argument("--render-tiles", action="store_true",
                        help="Exercise threaded tile loading with the OpenGL renderer")
    parser.add_argument("--road-detail", type=Path, nargs="+", help="Additional LOD2/3 road CityGML fixtures")
    args = parser.parse_args()
    if not BUILDINGS.exists() or not ROADS.is_dir():
        parser.error("Initialize the libplateau submodule first")
    with tempfile.TemporaryDirectory(prefix="plateau-tests-") as temp:
        project = Path(temp)
        addon = project / "addons/plateau"
        shutil.copytree(ROOT / "project/addons/plateau", addon)
        shutil.copytree(ROOT / "project/tests", project / "tests")
        if args.binary:
            platform = args.binary.name.split(".")[1]
            (addon / platform).mkdir(exist_ok=True)
            # The desktop editor selects the debug path even when exercising a release build.
            target = args.binary.name.replace(".template_release.", ".template_debug.")
            shutil.copy2(args.binary, addon / platform / target)
        (project / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        (project / ".godot").mkdir()
        (project / ".godot/extension_list.cfg").write_text(
            "res://addons/plateau/godot-plateau.gdextension\n", encoding="utf-8")
        env = dict(os.environ, APPDATA=temp, XDG_DATA_HOME=temp, HOME=temp)
        for test in TESTS:
            run(args.godot, project, env, *test, render_tiles=args.render_tiles)
        if args.road_detail:
            run(args.godot, project, env, "road_detail", "ok=true", *args.road_detail)
        run_editor(args.godot, project, env)
        # The editor imports CSV dictionaries into Translation resources.
        run(args.godot, project, env, "localization", "localization ok=true")
    print(f"{len(TESTS) + 2 + int(bool(args.road_detail))} regression tests passed")


if __name__ == "__main__":
    main()
