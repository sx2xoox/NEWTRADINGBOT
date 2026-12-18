"""
Tripo .glb -> Roblox용 .fbx 후처리 (Blender)

실행 (둘 중 하나):
    blender --background --python tools/blender/roblox_postprocess.py
    python tools/blender/roblox_postprocess.py          # pip install bpy 로 설치한 경우

입력: assets/models/<name>.glb
출력: assets/roblox_ready/<name>.fbx (텍스처 내장)
      assets/roblox_ready/textures/<name>_albedo.<ext> (수동 지정용 사본)
      assets/roblox_ready/report.json (삼각형 수 · 크기 · 정렬 결과)

처리 규칙
  1. 폴리곤: 전체 삼각형이 MAX_TRIS 를 넘으면 Decimate(Collapse) 로 줄인다.
  2. 원점/정면/스케일:
       - 원점: 바운딩 박스 밑면 중앙 (휠은 정중앙)
       - 정면: Roblox -Z. Blender 에서 +Y 를 보게 돌린 뒤 FBX 를 forward=-Z, up=Y 로 내보낸다.
       - 크기: 가장 긴 변을 target_studs 로 맞춘다. 1 stud = 0.28 m 로 환산해 미터 단위로 저장.
  3. 차체(split_paint=True)는 텍스처 색으로 면을 분류해 두 오브젝트로 나눈다.
       - Body       : 도색될 차체. 텍스처 없이 흰색 단색 재질 (Roblox 에서 Color 로 칠한다)
       - Trim_Glass : 유리창 · 그릴 · 범퍼 · 라이트. 원본 텍스처 유지
"""

import colorsys
import json
import math
import os
import sys

import bpy  # noqa: I001  bpy 를 먼저 import 해야 bmesh/mathutils 가 잡힌다 (pip bpy 모듈)
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC_DIR = os.path.join(ROOT, "assets", "models")
OUT_DIR = os.path.join(ROOT, "assets", "roblox_ready")
TEX_DIR = os.path.join(OUT_DIR, "textures")

STUD_METERS = 0.28
MAX_TRIS = 8000  # Roblox 권장 상한
DECIMATE_TARGET = 7600  # 상한보다 조금 낮게 잡아 여유를 둔다

# yaw_deg: Blender Z축 회전. 모델의 정면이 Blender +Y(= Roblox -Z)를 보게 만드는 값
# target_studs: 가장 긴 변의 목표 길이 (studs)
ASSETS = {
    "sedan_body": dict(target_studs=16.0, origin="bottom", yaw_deg=180.0, split_paint=True),
    "wheel_basic": dict(target_studs=2.6, origin="center", yaw_deg=0.0, strip_side_parts=True),
    "water_gun": dict(target_studs=2.5, origin="bottom", yaw_deg=0.0, align_long_axis=True, muzzle_forward=True),
    "crusher": dict(target_studs=20.0, origin="bottom", yaw_deg=0.0),
    "dyno_roller": dict(target_studs=22.0, origin="bottom", yaw_deg=0.0),
}


def log(*args):
    print("[roblox_postprocess]", *args, flush=True)


# ---------------------------------------------------------------------------
# 공통 유틸
# ---------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0


def import_glb(path):
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"메시가 없음: {path}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    # 부모(빈 노드) 해제 후 변환 적용
    if obj.parent:
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
    for o in list(bpy.context.scene.objects):
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def bbox(obj):
    vs = [v.co for v in obj.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return mn, mx


def merge_by_distance(obj, dist=1e-4):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    before = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return before - len(obj.data.vertices)


def face_islands(bm):
    bm.faces.ensure_lookup_table()
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, comp = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            comp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        islands.append(comp)
    islands.sort(key=len, reverse=True)
    return islands


def base_color_image(obj):
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                link = node.inputs["Base Color"].links
                if link and link[0].from_node.type == "TEX_IMAGE":
                    return link[0].from_node.image
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE":
                return node.image
    return None


# ---------------------------------------------------------------------------
# 단계별 처리
# ---------------------------------------------------------------------------
def strip_side_parts(obj):
    """휠 옆면에 붙어 나온 브래킷 조각 제거: 타이어(가장 큰 덩어리)의 X 두께 밖으로 나간 덩어리를 지운다."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    islands = face_islands(bm)
    tire = islands[0]
    xs = [v.co.x for f in tire for v in f.verts]
    lo, hi = min(xs), max(xs)
    margin = (hi - lo) * 0.08
    tys = [v.co.y for f in tire for v in f.verts]
    tzs = [v.co.z for f in tire for v in f.verts]
    center_y, center_z = (min(tys) + max(tys)) / 2, (min(tzs) + max(tzs)) / 2
    radius = max(max(tys) - min(tys), max(tzs) - min(tzs)) / 2
    removed = 0
    to_delete = []
    for isl in islands[1:]:
        verts = [v.co for f in isl for v in f.verts]
        ixs = [c.x for c in verts]
        outside_side = min(ixs) < lo - margin or max(ixs) > hi + margin
        # 휠 원 바깥으로 나간 조각 (옆에서 봤을 때)
        far = max(math.hypot(c.y - center_y, c.z - center_z) for c in verts)
        outside_circle = far > radius * 1.02
        if outside_side or outside_circle:
            to_delete.extend(isl)
            removed += 1
    bmesh.ops.delete(bm, geom=to_delete, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return removed


def align_long_axis(obj):
    """수평면(XY)에서 가장 긴 주축을 +Y 로 돌린다 (대각선으로 생성된 모델 보정)."""
    import numpy as np

    co = np.array([v.co[:2] for v in obj.data.vertices], dtype=np.float64)
    co -= co.mean(axis=0)
    vals, vecs = np.linalg.eigh(co.T @ co)
    major = vecs[:, int(np.argmax(vals))]
    angle = math.atan2(major[0], major[1])
    obj.data.transform(Matrix.Rotation(angle, 4, "Z"))
    return math.degrees(angle)


def point_muzzle_forward(obj):
    """총 손잡이(가장 낮은 부분)가 뒤(-Y)에 오게 해서 총구가 +Y(= Roblox -Z)를 보게 한다."""
    mn, mx = bbox(obj)
    cutoff = mn.z + (mx.z - mn.z) * 0.15
    low = [v.co.y for v in obj.data.vertices if v.co.z < cutoff]
    center_y = (mn.y + mx.y) / 2
    if low and sum(low) / len(low) > center_y:
        obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
        return True
    return False


def decimate(obj):
    before = tri_count(obj)
    if before <= MAX_TRIS:
        return before, before
    for _ in range(4):
        current = tri_count(obj)
        if current <= MAX_TRIS:
            break
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = DECIMATE_TARGET / current
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return before, tri_count(obj)


def orient_and_scale(obj, yaw_deg, target_studs, origin_mode):
    # 1) 정면 정렬
    obj.data.transform(Matrix.Rotation(math.radians(yaw_deg), 4, "Z"))
    # 2) 크기
    mn, mx = bbox(obj)
    longest = max(mx - mn)
    target_m = target_studs * STUD_METERS
    s = target_m / longest
    obj.data.transform(Matrix.Scale(s, 4))
    # 3) 원점
    mn, mx = bbox(obj)
    center = (mn + mx) / 2
    pivot = Vector((center.x, center.y, mn.z)) if origin_mode == "bottom" else center
    obj.data.transform(Matrix.Translation(-pivot))
    obj.location = (0, 0, 0)
    obj.data.update()


def smooth_shading(obj, angle_deg=35.0):
    mesh = obj.data
    if mesh.has_custom_normals:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for p in mesh.polygons:
        p.use_smooth = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle_deg))
    except Exception:  # 구버전 Blender
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle_deg))


def make_material(name, image=None, color=(1, 1, 1, 1)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = 0.6
    bsdf.inputs["Metallic"].default_value = 0.0
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def simplify_materials(obj, name):
    """Roblox 는 FBX 에서 색상(albedo) 텍스처만 쓰므로 재질을 '이미지 1장 + Principled' 로 단순화."""
    image = base_color_image(obj)
    mat = make_material(f"{name}_mat", image)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.material_index = 0
    return image


def classify_paint_faces(obj, image):
    """
    '도색될 차체(Body)' 면과 '유리 · 그릴 · 범퍼 · 라이트(Trim_Glass)' 면을 나눈다.
    Tripo 텍스처는 유리창까지 차체와 같은 색이라 색만으로는 유리를 못 고른다. 그래서 형태 기준을 함께 쓴다.
      - 유리: 차 폭이 좁아지는 벨트라인 위, 위를 보지 않는 면 (옆 유리 · 앞뒤 유리)
      - 범퍼: 밑에서 42% 높이 아래이면서 차 길이 앞뒤 끝 7% 구간
      - 그릴 · 라이트 · 휠하우스: 텍스처가 아주 어두운 면
      - 실내 조각: 본체 껍데기가 아닌 덩어리 중 차 안쪽에 있는 것
    (호출 시점의 좌표: Blender Z 위, 차 길이 = Y, 폭 = X, 원점 = 밑면 중앙)
    """
    mesh = obj.data
    mn, mx = bbox(obj)
    height = mx.z - mn.z
    length = mx.y - mn.y
    width = mx.x - mn.x

    # 벨트라인: 높이 구간별 최대 반폭이 차체 최대 반폭의 86% 아래로 떨어지는 첫 높이
    slices = 40
    half_w = [0.0] * slices
    for v in mesh.vertices:
        k = min(slices - 1, int((v.co.z - mn.z) / height * slices))
        half_w[k] = max(half_w[k], abs(v.co.x))
    body_w = max(half_w[: int(slices * 0.6)])
    belt_k = next((k for k in range(slices // 3, slices) if half_w[k] < 0.86 * body_w), int(slices * 0.55))
    belt_z = mn.z + belt_k / slices * height

    # 텍스처 밝기
    w, h = image.size
    px = image.pixels[:]
    uv = mesh.uv_layers.active.data

    def face_value(p):
        us = [uv[li].uv for li in p.loop_indices]
        cu = sum(t.x for t in us) / len(us)
        cv = sum(t.y for t in us) / len(us)
        total = 0.0
        pts = [(cu, cv)] + [((t.x + cu) / 2, (t.y + cv) / 2) for t in us]
        for uu, vv in pts:
            x = min(w - 1, max(0, int((uu % 1.0) * w)))
            y = min(h - 1, max(0, int((vv % 1.0) * h)))
            i = (y * w + x) * 4
            total += colorsys.rgb_to_hsv(px[i], px[i + 1], px[i + 2])[2]
        return total / len(pts)

    # 본체 껍데기(가장 큰 덩어리)가 아닌, 차 안쪽 덩어리 = 실내
    bm = bmesh.new()
    bm.from_mesh(mesh)
    islands = face_islands(bm)
    interior = set()
    for isl in islands[1:]:
        cx = sum(f.calc_center_median().x for f in isl) / len(isl)
        if abs(cx) < width * 0.35:
            interior.update(f.index for f in isl)
    bm.faces.ensure_lookup_table()
    neighbors = [[g.index for e in f.edges for g in e.link_faces if g.index != f.index] for f in bm.faces]
    bm.free()

    is_body = []
    reasons = {"glass": 0, "bumper": 0, "dark": 0, "interior": 0, "body": 0}
    for p in mesh.polygons:
        c, n = p.center, p.normal
        if p.index in interior:
            reasons["interior"] += 1
            is_body.append(False)
        elif c.z > belt_z + 0.02 * height and n.z < 0.88:
            reasons["glass"] += 1
            is_body.append(False)
        elif c.z < mn.z + 0.42 * height and abs(c.y) > 0.43 * length:
            reasons["bumper"] += 1
            is_body.append(False)
        elif face_value(p) < 0.18:
            reasons["dark"] += 1
            is_body.append(False)
        else:
            reasons["body"] += 1
            is_body.append(True)

    # 얼룩 제거: 이웃 면 다수결 2회
    for _ in range(2):
        nxt = list(is_body)
        for i, nb in enumerate(neighbors):
            if not nb:
                continue
            votes = sum(1 for j in nb if is_body[j])
            if votes * 2 > len(nb) + 1:
                nxt[i] = True
            elif votes * 2 < len(nb) - 1:
                nxt[i] = False
        is_body = nxt
    info = {"beltline_ratio": round((belt_z - mn.z) / height, 2), "faces": reasons}
    return is_body, info


def make_trim_image(image, path):
    """Trim_Glass 용 텍스처: 원본을 흑백으로 바꿔 어둡게 → 유리는 짙은 회색, 라이트는 밝은 회색."""
    import numpy as np

    w, h = image.size
    src = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(src)
    rgba = src.reshape(-1, 4)
    lum = rgba[:, 0] * 0.3 + rgba[:, 1] * 0.59 + rgba[:, 2] * 0.11
    out = np.empty_like(rgba)
    tone = 0.06 + lum * 0.55
    out[:, 0] = tone
    out[:, 1] = tone * 1.02
    out[:, 2] = tone * 1.08
    out[:, 3] = 1.0
    img = bpy.data.images.new(os.path.splitext(os.path.basename(path))[0], w, h, alpha=False)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def split_paint(obj, name, image):
    is_body, info = classify_paint_faces(obj, image)
    os.makedirs(TEX_DIR, exist_ok=True)
    trim_image = make_trim_image(image, os.path.join(TEX_DIR, f"{name}_trim_albedo.png"))
    body_mat = make_material("Body_Paint", None, (1, 1, 1, 1))
    trim_mat = make_material("Trim_Glass_mat", trim_image)
    obj.data.materials.clear()
    obj.data.materials.append(body_mat)
    obj.data.materials.append(trim_mat)
    for p, body in zip(obj.data.polygons, is_body):
        p.material_index = 0 if body else 1

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in obj.data.polygons:
        p.select = p.material_index == 1
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")

    parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    body = obj
    trim = next(o for o in parts if o is not obj)
    body.name = body.data.name = "Body"
    trim.name = trim.data.name = "Trim_Glass"
    for o, keep in ((body, body_mat), (trim, trim_mat)):
        o.data.materials.clear()
        o.data.materials.append(keep)
        for p in o.data.polygons:
            p.material_index = 0
        o.location = (0, 0, 0)  # 원점은 두 파츠 모두 차 전체의 밑면 중앙
    info["trim_texture"] = os.path.relpath(trim_image.filepath_raw, ROOT)
    return [body, trim], info


def save_texture(image, name):
    if image is None:
        return None
    os.makedirs(TEX_DIR, exist_ok=True)
    ext = ".png"
    data = None
    if image.packed_file:
        data = image.packed_file.data
        ext = ".jpg" if data[:3] == b"\xff\xd8\xff" else ".png"
    path = os.path.join(TEX_DIR, f"{name}_albedo{ext}")
    if data is not None:
        with open(path, "wb") as f:
            f.write(data)
    else:
        image.save(filepath=path)
    # FBX 안의 텍스처 이름에 확장자가 없으면 Roblox/three.js 가 형식을 못 알아본다
    image.filepath_raw = path
    image.name = os.path.basename(path)
    return os.path.relpath(path, ROOT)


def export_fbx(objs, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, f"{name}.fbx")
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=True,
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        use_triangles=True,
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="COPY",
        embed_textures=True,
    )
    return os.path.relpath(path, ROOT)


# ---------------------------------------------------------------------------
def process(name, opts):
    reset_scene()
    src = os.path.join(SRC_DIR, f"{name}.glb")
    obj = import_glb(src)
    info = {"source": os.path.relpath(src, ROOT), "tris_source": tri_count(obj)}

    info["merged_verts"] = merge_by_distance(obj)
    if opts.get("strip_side_parts"):
        info["removed_side_parts"] = strip_side_parts(obj)

    if opts.get("align_long_axis"):
        info["aligned_deg"] = round(align_long_axis(obj), 1)
    if opts.get("muzzle_forward"):
        info["flipped_180"] = point_muzzle_forward(obj)

    before, after = decimate(obj)
    info["tris_before_decimate"] = before
    orient_and_scale(obj, opts["yaw_deg"], opts["target_studs"], opts["origin"])
    image = simplify_materials(obj, name)
    info["texture"] = save_texture(image, name)
    smooth_shading(obj)

    if opts.get("split_paint"):
        objs, info["paint_split"] = split_paint(obj, name, image)
    else:
        obj.name = obj.data.name = name
        objs = [obj]

    info["objects"] = {}
    for o in objs:
        mn, mx = bbox(o)
        info["objects"][o.name] = {"tris": tri_count(o)}
    total_mn = Vector((min(bbox(o)[0].x for o in objs), min(bbox(o)[0].y for o in objs), min(bbox(o)[0].z for o in objs)))
    total_mx = Vector((max(bbox(o)[1].x for o in objs), max(bbox(o)[1].y for o in objs), max(bbox(o)[1].z for o in objs)))
    size_m = total_mx - total_mn
    # Roblox 축: X=좌우, Y=높이, Z=앞뒤  (Blender X, Z, Y)
    info["size_studs_xyz"] = [round(size_m.x / STUD_METERS, 2), round(size_m.z / STUD_METERS, 2), round(size_m.y / STUD_METERS, 2)]
    info["size_meters_xyz"] = [round(size_m.x, 3), round(size_m.z, 3), round(size_m.y, 3)]
    info["origin"] = opts["origin"]
    info["tris_total"] = sum(v["tris"] for v in info["objects"].values())
    info["fbx"] = export_fbx(objs, name)
    assert info["tris_total"] <= MAX_TRIS, f"{name}: 삼각형 {info['tris_total']} > {MAX_TRIS}"
    log(name, json.dumps(info, ensure_ascii=False))
    return info


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    names = argv or list(ASSETS)
    report = {"stud_meters": STUD_METERS, "max_tris": MAX_TRIS, "forward": "-Z", "up": "+Y", "assets": {}}
    for name in names:
        report["assets"][name] = process(name, ASSETS[name])
    with open(os.path.join(OUT_DIR, "report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    log("완료:", ", ".join(names))


if __name__ == "__main__":
    main()
