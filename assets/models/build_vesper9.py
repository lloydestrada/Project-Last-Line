import math

import bpy
from mathutils import Vector


OUTPUT_DIR = r"C:\Users\jaestrada\Desktop\ProjectLastHouse\assets\models"
MODEL_NAME = "Vesper9_Sentry"


def material(name, color, emission=None):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.28
    shader.inputs["Metallic"].default_value = 0.7
    if emission:
        shader.inputs["Emission Color"].default_value = (*emission, 1.0)
        shader.inputs["Emission Strength"].default_value = 4.0
    return mat


def assign(obj, mat, bevel=0.08):
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new("Edge hardening", "BEVEL")
        modifier.width = bevel
        modifier.segments = 1
        obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return obj


def cube(name, location, scale, mat, rotation=(0, 0, 0), bevel=0.08):
    bpy.ops.mesh.primitive_cube_add(location=location, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return assign(obj, mat, bevel)


def cylinder(name, location, radius, depth, mat, vertices=12, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=depth,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.object
    obj.name = name
    return assign(obj, mat, 0.04)


def beam(name, start, end, width, mat):
    start = Vector(start)
    end = Vector(end)
    midpoint = (start + end) / 2
    obj = cube(name, midpoint, (width / 2, width / 2, (end - start).length / 2), mat)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = (end - start).to_track_quat("Z", "Y")
    return obj


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.materials, bpy.data.meshes):
    for datablock in list(datablocks):
        if datablock.users == 0:
            datablocks.remove(datablock)

obsidian = material("Vesper_Obsidian", (0.018, 0.025, 0.035))
titanium = material("Vesper_Titanium", (0.12, 0.16, 0.20))
edge = material("Vesper_Edge", (0.36, 0.43, 0.48))
cyan = material("Vesper_Cyan", (0.005, 0.7, 0.9), (0.005, 0.75, 1.0))
warning = material("Vesper_Warning", (0.95, 0.22, 0.035))

# Three asymmetric stabilizer fins form a nonstandard landing silhouette.
cylinder("V9_CoreFoot", (0, 0, 0.28), 0.72, 0.34, obsidian, 6)
cylinder("V9_RingLower", (0, 0, 0.52), 0.85, 0.12, edge, 6)
cylinder("V9_RingUpper", (0, 0, 0.69), 0.68, 0.16, titanium, 6)
for index, angle in enumerate((-90, 30, 150)):
    radians = math.radians(angle)
    start = (0.48 * math.cos(radians), 0.48 * math.sin(radians), 0.34)
    end = (1.18 * math.cos(radians), 1.18 * math.sin(radians), 0.02)
    beam(f"V9_Leg_{index + 1}", start, end, 0.26, titanium)
    foot = cube(
        f"V9_Foot_{index + 1}",
        end,
        (0.34, 0.22, 0.11),
        obsidian,
        rotation=(0, 0, radians),
    )
    foot.location.z = 0.05

# Exposed pivot makes the sentry's yaw axis visually readable.
cylinder("V9_YawMotor", (0, 0, 0.92), 0.43, 0.38, obsidian, 10)
cylinder("V9_YawCap", (0, 0, 1.13), 0.57, 0.12, cyan, 10)
cube("V9_Pedestal", (0, 0, 1.38), (0.34, 0.30, 0.38), titanium, bevel=0.06)

# Offset sensor crown and armored head.
cube("V9_HeadShell", (0.05, 0, 1.75), (0.96, 0.54, 0.34), obsidian, bevel=0.12)
cube("V9_LeftCheek", (-0.22, 0.58, 1.72), (0.42, 0.16, 0.22), titanium, rotation=(0.10, 0, 0))
cube("V9_RightCheek", (-0.22, -0.58, 1.72), (0.42, 0.16, 0.22), titanium, rotation=(-0.10, 0, 0))
cube("V9_DorsalArmor", (-0.28, 0, 2.09), (0.48, 0.66, 0.13), edge)
cube("V9_TargetingEye", (0.58, 0, 1.76), (0.08, 0.34, 0.17), cyan, bevel=0.04)
cube("V9_StatusStripe", (-0.72, 0, 1.97), (0.22, 0.30, 0.07), warning, bevel=0.02)

# Twin split rail barrels use a central gap instead of a conventional cannon.
for y in (-0.29, 0.29):
    cube(f"V9_Rail_Base_{y}", (0.68, y, 1.75), (0.42, 0.11, 0.13), titanium)
    cube(f"V9_Rail_Barrel_{y}", (1.23, y, 1.75), (0.76, 0.075, 0.075), edge)
    cube(f"V9_Rail_Conductor_{y}", (1.38, y, 1.84), (0.55, 0.035, 0.035), cyan, bevel=0.015)
    cylinder(
        f"V9_Muzzle_{y}",
        (2.00, y, 1.75),
        0.115,
        0.30,
        obsidian,
        vertices=8,
        rotation=(0, math.radians(90), 0),
    )

# A forked rear antenna breaks the silhouette and provides an asymmetry cue.
beam("V9_AntennaStem", (-0.68, 0.34, 2.06), (-0.94, 0.56, 2.72), 0.08, edge)
beam("V9_AntennaProngA", (-0.94, 0.56, 2.72), (-0.78, 0.67, 2.98), 0.055, titanium)
beam("V9_AntennaProngB", (-0.94, 0.56, 2.72), (-1.13, 0.64, 2.91), 0.055, cyan)

collection = bpy.data.collections.new(MODEL_NAME)
bpy.context.scene.collection.children.link(collection)
bpy.ops.object.select_all(action="SELECT")
for obj in list(bpy.context.selected_objects):
    if obj.name not in collection.objects:
        for parent_collection in list(obj.users_collection):
            parent_collection.objects.unlink(obj)
        collection.objects.link(obj)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

bpy.ops.wm.save_as_mainfile(filepath=f"{OUTPUT_DIR}\\{MODEL_NAME}.blend")
bpy.ops.export_scene.fbx(
    filepath=f"{OUTPUT_DIR}\\{MODEL_NAME}.fbx",
    use_selection=True,
    object_types={"MESH"},
    apply_unit_scale=True,
    apply_scale_options="FBX_SCALE_ALL",
    mesh_smooth_type="FACE",
    add_leaf_bones=False,
    bake_anim=False,
    path_mode="AUTO",
    embed_textures=True,
)
print(f"Created {MODEL_NAME}.blend and {MODEL_NAME}.fbx")
