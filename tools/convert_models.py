"""Blender headless model converter for HOLLOW FRONT.

Run:  blender -b --python tools/convert_models.py -- <input> <output.usdz> [--tris N] [--lods 3] [--scale 1.0]
      (wrap with `xvfb-run -a` if Blender complains about a display)

Steps: import glTF/FBX/OBJ → apply scale (1 unit = 1 m) → pivot to bottom-centre → join meshes →
decimate to the triangle budget → generate LOD1/LOD2 copies (_lod1/_lod2 files) → export USDZ.
Budgets (A12X): weapon ≤15000, character ≤10000, large prop ≤3000, small prop ≤500.
"""
import os, sys
import bpy  # type: ignore

def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) < 2:
        print(__doc__); sys.exit(2)
    opts = {"tris": 3000, "lods": 3, "scale": 1.0}
    i = 2
    while i < len(argv):
        key = argv[i].lstrip("-"); opts[key] = float(argv[i + 1]) if key == "scale" else int(argv[i + 1]); i += 2
    return argv[0], argv[1], opts

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def import_any(path):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".glb", ".gltf"): bpy.ops.import_scene.gltf(filepath=path)
    elif ext == ".fbx": bpy.ops.import_scene.fbx(filepath=path)
    elif ext == ".obj": bpy.ops.wm.obj_import(filepath=path)
    else: raise SystemExit(f"unsupported input {ext}")

def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]

def join_and_normalize(scale):
    objs = meshes()
    if not objs: raise SystemExit("no meshes imported")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.scale = [s * scale for s in obj.scale]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Pivot: bottom centre.
    xs = [v.co.x for v in obj.data.vertices]; ys = [v.co.y for v in obj.data.vertices]; zs = [v.co.z for v in obj.data.vertices]
    bpy.context.scene.cursor.location = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    obj.location = (0, 0, 0)
    return obj

def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)

def decimate_to(obj, target):
    tris = tri_count(obj)
    if tris <= target: return
    mod = obj.modifiers.new("dec", "DECIMATE"); mod.ratio = max(0.01, target / tris)
    bpy.ops.object.modifier_apply(modifier=mod.name)

def export(path):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    # Blender's USD exporter writes a packaged USDZ when the filename ends in .usdz. USD is Z-up in
    # Blender; RealityKit reads the stage's upAxis metadata, so the model arrives Y-up.
    bpy.ops.wm.usd_export(filepath=path, export_textures=True, generate_preview_surface=True, selected_objects_only=False)

def main():
    src, dst, o = parse_args()
    reset(); import_any(src)
    obj = join_and_normalize(o["scale"])
    decimate_to(obj, o["tris"])
    print(f"LOD0 tris={tri_count(obj)}"); export(dst)
    base, ext = os.path.splitext(dst)
    for lod in range(1, int(o["lods"])):
        decimate_to(obj, max(50, int(o["tris"] / (3 ** lod))))
        print(f"LOD{lod} tris={tri_count(obj)}"); export(f"{base}_lod{lod}{ext}")

main()
