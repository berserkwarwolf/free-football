"""Builds the footballers from the CC0 MakeHuman base mesh (MPFB add-on, Blender 4+).
blender -b --python arte/jugadores.py -- OUTPUT_DIR
Writes raw arrays that arte/empaquetar.gd turns into models/*.res."""
import bpy, bmesh, importlib, json, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from mathutils import noise

OUT = sys.argv[sys.argv.index('--') + 1]
os.makedirs(OUT, exist_ok=True)
P = 'bl_ext.user_default.mpfb.services.'
HS = importlib.import_module(P + 'humanservice').HumanService
TS = importlib.import_module(P + 'targetservice').TargetService
rng = np.random.default_rng(7)
SKIN, SHIRT, SHORTS, SOCKS, BOOTS, HAIR, TRIM, EYE = range(8)
HIPS, SPINE, HEAD, TH_L, SH_L, FT_L, TH_R, SH_R, FT_R, AR_L, FA_L, AR_R, FA_R = range(13)
SCALE = .955

# Six invented faces. race = (asian, caucasian, african)
FACES = [
    dict(race=(0, 1, 0), hair='crop', t={'head-rectangular': .5, 'chin-width-incr': .4, 'chin-prominent-incr': .4, 'nose-hump-incr': .3}),
    dict(race=(0, 0, 1), hair='curls', t={'head-oval': .5, 'chin-bones-incr': .5, 'cheek-bones-incr': .5}),
    dict(race=(0, .8, .2), hair='back', t={'head-square': .5, 'chin-cleft-incr': .4, 'cheek-bones-incr': .7, 'nose-scale-vert-incr': .3}),
    dict(race=(0, .1, .9), hair='fade', t={'head-rectangular': .4, 'chin-width-incr': .5, 'chin-prominent-incr': .3, 'cheek-bones-incr': .4}),
    dict(race=(.45, .55, 0), hair='side', t={'head-diamond': .4, 'cheek-bones-incr': .5, 'chin-prominent-incr': .3}),
    dict(race=(0, .4, .6), hair='afro', t={'head-oval': .4, 'chin-width-incr': .3, 'cheek-bones-incr': .3}),
]
COMMON = {'chin-jaw-drop-decr': .15, 'eyebrows-trans-forward': .35, 'eye-bag-decr': .5, 'eye-scale-incr': .35, 'neck-scale-horiz-incr': .45,
          'torso-vshape-incr': .45, 'mouth-scale-horiz-decr': .1, 'head-fat-decr': .35, 'nose-width2-decr': .15}

def wipe():
    bpy.ops.wm.read_homefile(use_empty=True)

def human(face):
    m = TS.get_default_macro_info_dict()
    m.update(gender=1.0, age=.52, muscle=.80, weight=.42, height=.62, proportions=1.0)
    m['race'] = dict(zip(('asian', 'caucasian', 'african'), face['race']))
    o = HS.create_human(mask_helpers=False, macro_detail_dict=m)
    for name, v in {**COMMON, **face['t']}.items():
        names = [name]
        if name.startswith(('cheek-', 'eye-')):
            names = ['l-' + name, 'r-' + name]
        for n in names:
            path = TS.target_full_path(n)
            assert path and os.path.exists(path), n
            TS.load_target(o, path, weight=v, name=n)
    TS.bake_targets(o)
    rig = HS.add_builtin_rig(o, 'game_engine')
    bpy.context.view_layer.update()
    pb = rig.pose.bones
    def aim(name, child, d):
        b = pb[name]
        head = b.matrix.translation.copy()
        now = (pb[child].matrix.translation - head).normalized()
        q = now.rotation_difference(Vector(d).normalized()).to_matrix().to_4x4()
        b.matrix = Matrix.Translation(head) @ q @ Matrix.Translation(-head) @ b.matrix
        bpy.context.view_layer.update()
    for s, x in (('l', 1), ('r', -1)):
        aim('upperarm_' + s, 'lowerarm_' + s, (.17 * x, .02, -1))
        aim('lowerarm_' + s, 'hand_' + s, (.07 * x, -.10, -1))
        aim('hand_' + s, 'middle_01_' + s, (.00 * x, -.06, -1))
        # Thumb forwards, half from the forearm and half from the wrist; fingers relaxed.
        for name, share in (('lowerarm_', .5), ('hand_', 1.0)):
            h = pb['hand_' + s].matrix.translation.copy()
            axis = (pb['middle_01_' + s].matrix.translation - h).normalized()
            th = pb['thumb_02_' + s].matrix.translation - h
            th -= axis * th.dot(axis)
            goal = Vector((-.25 * x, -1, 0)); goal -= axis * goal.dot(axis)
            ang = math.atan2(axis.dot(th.cross(goal)), th.dot(goal)) * share
            b = pb[name + s]; c = b.matrix.translation.copy()
            b.matrix = Matrix.Translation(c) @ Matrix.Rotation(ang, 4, axis) @ Matrix.Translation(-c) @ b.matrix
            bpy.context.view_layer.update()
        for k, fan in (('index', -.10), ('middle', -.03), ('ring', .03), ('pinky', .09)):
            aim('%s_01_%s' % (k, s), '%s_02_%s' % (k, s), (-.30 * x, fan - .05, -1))
            aim('%s_02_%s' % (k, s), '%s_03_%s' % (k, s), (-.85 * x, fan - .05, -1))
        aim('thumb_01_' + s, 'thumb_02_' + s, (-.25 * x, -.62, -1))
        aim('thumb_02_' + s, 'thumb_03_' + s, (-.35 * x, -.30, -1))
        foot = pb['foot_' + s].matrix.copy()
        aim('thigh_' + s, 'calf_' + s, (.035 * x, .0, -1))
        aim('calf_' + s, 'foot_' + s, (.015 * x, .03, -1))
        now = pb['foot_' + s].matrix.copy()
        foot.translation = now.translation
        pb['foot_' + s].matrix = foot
        bpy.context.view_layer.update()
    joints = {b.name: b.matrix.translation.copy() for b in pb}
    for mod in o.modifiers:
        if mod.type == 'ARMATURE':
            mod.use_deform_preserve_volume = True
        else:
            mod.show_viewport = False
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    co = np.array([v.co[:] for v in me.vertices]) 
    assert len(co) == len(o.data.vertices)
    names = {g.index: g.name for g in o.vertex_groups}
    groups = {}
    for v in o.data.vertices:
        for g in v.groups:
            groups.setdefault(names[g.group], {})[v.index] = g.weight
    faces = [tuple(p.vertices) for p in o.data.polygons]
    w = weights(groups, len(co), co)
    base = joints['thigh_l'].y
    floor = min(co[i][2] for i in groups['body'])
    def put(p):
        return np.array([p[0] * SCALE, (p[1] - base) * SCALE, (p[2] - floor) * SCALE])
    return np.array([put(c) for c in co]), faces, groups, w, {k: put(v) for k, v in joints.items()}

def weights(groups, n, co):
    """Collapse the 50-bone rig to the 13 bones the game animates."""
    w = np.zeros((n, 13))
    left, right = 'l', 'r'
    m = {'pelvis': HIPS, 'Root': HIPS, 'spine_02': SPINE, 'spine_03': SPINE, 'clavicle_l': SPINE, 'clavicle_r': SPINE, 'head': HEAD}
    for s, (t, c, f, a, e) in (('l', (TH_L, SH_L, FT_L, AR_L, FA_L)), ('r', (TH_R, SH_R, FT_R, AR_R, FA_R))):
        m.update({'thigh_' + s: t, 'calf_' + s: c, 'foot_' + s: f, 'ball_' + s: f, 'upperarm_' + s: a, 'lowerarm_' + s: e, 'hand_' + s: e})
        for k in ('index', 'middle', 'ring', 'pinky', 'thumb'):
            for j in '123':
                m['%s_0%s_%s' % (k, j, s)] = e
    for g, vs in groups.items():
        if g in m:
            for i, x in vs.items():
                w[i, m[g]] += x
        elif g == 'spine_01':
            for i, x in vs.items():
                w[i, HIPS] += x * .5; w[i, SPINE] += x * .5
        elif g == 'neck_01':
            for i, x in vs.items():
                w[i, HEAD] += x * .55; w[i, SPINE] += x * .45
    total = w.sum(1, keepdims=True)
    w[total[:, 0] < 1e-4, HEAD] = 1
    return w / w.sum(1, keepdims=True)

def to_mesh(name, co, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(c) for c in co], [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o

def sub(co, faces, keep):
    """Faces whose vertices all satisfy the mask."""
    f = [t for t in faces if all(keep[i] for i in t)]
    used = sorted({i for t in f for i in t})
    at = {i: k for k, i in enumerate(used)}
    return co[used], [tuple(at[i] for i in t) for t in f], np.array(used)

def cut(o, point, normal, where=None):
    """Clean hem: slice faces that satisfy `where` and drop the outer side."""
    bm = bmesh.new(); bm.from_mesh(o.data)
    fs = [f for f in bm.faces if where is None or where(f.calc_center_median())]
    geom = list({v for f in fs for v in f.verts}) + list({e for f in fs for e in f.edges}) + fs
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=point, plane_no=normal)
    n = Vector(normal); p = Vector(point)
    kill = [f for f in bm.faces if (where is None or where(f.calc_center_median())) and (f.calc_center_median() - p).dot(n) > 0]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(o.data); bm.free()

def modifier(o, kind, **kw):
    m = o.modifiers.new(kind, kind)
    for k, v in kw.items():
        setattr(m, k, v)
    return m

def bake(o):
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = bpy.data.meshes.new_from_object(ev)
    o.modifiers.clear()
    o.data = me

def push(o, amount):
    """Offset along normals; amount may depend on position."""
    me = o.data
    ns = [v.normal.copy() for v in me.vertices]
    for v, n in zip(me.vertices, ns):
        v.co += n * (amount(v.co) if callable(amount) else amount)
    me.update()

def drape(o, body, pin, frames=45, shrink=0.0):
    """Cloth simulation against the body gives real folds."""
    g = o.vertex_groups.new(name='pin')
    for v in o.data.vertices:
        x = pin(v.co)
        if x > 0:
            g.add([v.index], x, 'REPLACE')
    if not any(m.type == 'COLLISION' for m in body.modifiers):
        body.modifiers.new('c', 'COLLISION')
        body.collision.thickness_outer = .006
        body.collision.cloth_friction = 12
    c = o.modifiers.new('cloth', 'CLOTH')
    s = c.settings
    s.quality = 8; s.mass = .22
    s.tension_stiffness = s.compression_stiffness = 14; s.shear_stiffness = 5; s.bending_stiffness = .35
    s.vertex_group_mass = 'pin'; s.shrink_min = shrink
    c.collision_settings.distance_min = .006
    c.collision_settings.use_self_collision = False
    sc = bpy.context.scene
    sc.frame_start = 1; sc.frame_end = frames
    c.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    bake(o)

def finish(o, tris, thick=0.0):
    """Hem thickness, smooth shading and a triangle budget."""
    if thick:
        modifier(o, 'SOLIDIFY', thickness=thick, offset=-1, use_rim=True, use_rim_only=True)
        bake(o)
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > tris:
        modifier(o, 'DECIMATE', ratio=tris / n, use_symmetry=False)
        bake(o)
    return o

PARTS = []
def emit(o, region, source, extra=None):
    PARTS.append((o, region, source, extra))

def near_weights(co, src_co, src_w):
    from mathutils.kdtree import KDTree
    t = KDTree(len(src_co))
    for i, c in enumerate(src_co):
        t.insert(c, i)
    t.balance()
    out = np.zeros((len(co), 13))
    for k, c in enumerate(co):
        for _, i, d in t.find_n(c, 4):
            out[k] += src_w[i] / (d + 1e-3)
    return out / out.sum(1, keepdims=True)

DIRS = []
for k in range(40):
    z = 1 - (k + .5) / 40; a = k * 2.39996; r = math.sqrt(1 - z * z)
    DIRS.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))

def occlusion(points, normals, tree, reach):
    out = np.ones(len(points))
    for k, (p, n) in enumerate(zip(points, normals)):
        n = Vector(n)
        q = n.to_track_quat('Z', 'Y')
        hit = 0.0
        for d in DIRS:
            _, _, _, dist = tree.ray_cast(Vector(p) + n * .0025, q @ d, reach)
            if dist is not None:
                hit += 1 - dist / reach * .6
        out[k] = 1 - hit / len(DIRS)
    return out

def write(name, joints=None, reach=.16):
    """Merge PARTS in one surface: position, normal, colour, uv, region, bones."""
    vs, fs, at = [], [], 0
    for o, *_ in PARTS:
        vs += [v.co[:] for v in o.data.vertices]
        fs += [tuple(i + at for i in p.vertices) for p in o.data.polygons]
        at += len(o.data.vertices)
    tree = BVHTree.FromPolygons(vs, fs)
    D = {k: [] for k in 'v n c uv r b w i'.split()}
    base = 0
    for o, region, (sc, sw), extra in PARTS:
        me = o.data
        me.calc_loop_triangles()
        co = np.array([v.co[:] for v in me.vertices]); no = np.array([v.normal[:] for v in me.vertices])
        w = near_weights(co, sc, sw) if len(sc) != len(co) or not np.allclose(sc, co) else sw
        ao = occlusion(co, no, tree, reach)
        ex = extra(co, no) if extra else {}
        col = np.ones((len(co), 4)); col[:, 0] = ao; col[:, 1:] = 0
        for ch, k in ((1, 'lips'), (2, 'dark'), (3, 'scalp')):
            if k in ex:
                col[:, ch] = ex[k]
        uv = ex.get('uv', np.zeros((len(co), 2)))
        top = np.argsort(-w, 1)[:, :4]
        tw = np.take_along_axis(w, top, 1); tw /= tw.sum(1, keepdims=True)
        # Blender (x, y, z), facing -Y  ->  game (-x, z, y), facing -Z
        g = lambda a: np.stack([-a[:, 0], a[:, 2], a[:, 1]], 1)
        D['v'].append(g(co)); D['n'].append(g(no)); D['c'].append(col); D['uv'].append(uv)
        D['r'].append(np.full(len(co), region)); D['b'].append(top); D['w'].append(tw)
        # (-x, z, y) keeps handedness; Godot wants clockwise fronts.
        tri = np.array([t.vertices[:] for t in me.loop_triangles])[:, ::-1] + base
        D['i'].append(tri.reshape(-1)); base += len(co)
    head = {}
    with open(os.path.join(OUT, name + '.bin'), 'wb') as f:
        for k, t in (('v', 'f4'), ('n', 'f4'), ('c', 'f4'), ('uv', 'f4'), ('r', 'f4'), ('b', 'i4'), ('w', 'f4'), ('i', 'i4')):
            a = np.concatenate(D[k]).astype('<' + t).tobytes()
            head[k] = [f.tell(), len(a)]
            f.write(a)
    if joints:
        g = lambda p: [-float(p[0]), float(p[2]), float(p[1])]
        head['joints'] = [[0, .95, 0]] + [g(joints[k]) for k in ('spine_02', 'head', 'thigh_l', 'calf_l', 'foot_l', 'thigh_r', 'calf_r', 'foot_r', 'upperarm_l', 'lowerarm_l', 'upperarm_r', 'lowerarm_r')]
    json.dump(head, open(os.path.join(OUT, name + '.json'), 'w'))
    print('MODELO', name, 'vértices', base, 'triángulos', sum(len(i) for i in D['i']) // 3)
    PARTS.clear()

# ---------------------------------------------------------------- body and kit
def build_body():
    wipe()
    co, faces, groups, w, J = human(FACES[0])
    body = np.zeros(len(co), bool); body[list(groups['body'])] = True
    src = (co[body], w[body])
    bco, bf, idx = sub(co, faces, body)
    solid = to_mesh('solid', bco, bf)
    bw = w[idx]
    arm = bw[:, AR_L] + bw[:, FA_L] + bw[:, AR_R] + bw[:, FA_R]
    leg = bw[:, TH_L] + bw[:, SH_L] + bw[:, FT_L] + bw[:, TH_R] + bw[:, SH_R] + bw[:, FT_R]
    sh, el, hip, knee, ankle = (J[k + '_l'] for k in ('upperarm', 'lowerarm', 'thigh', 'calf', 'foot'))
    neck = J['neck_01']
    collar = float(neck[2]) + .012
    def arm_plane(t):
        for s in (1, -1):
            a = np.array([sh[0] * s, sh[1], sh[2]]); b = np.array([el[0] * s, el[1], el[2]])
            yield s, tuple(a + (b - a) * t), tuple(b - a)
    from mathutils.kdtree import KDTree
    kd = KDTree(len(bco))
    for i, p in enumerate(bco):
        kd.insert(p, i)
    kd.balance()
    armside = lambda s: (lambda c: c.x * s > .10 and arm[kd.find(c)[1]] > .5)
    only = lambda m: (bco[m], bw[m])
    # shirt
    c, f, _ = sub(bco, bf, (bw[:, HEAD] < .62) & (bco[:, 2] > hip[2] - .03) & (bw[:, FA_L] + bw[:, FA_R] < .6))
    shirt = to_mesh('shirt', c, f)
    cut(shirt, (0, neck[1] - .055, collar - .022), (0, -.42, 1), lambda c: abs(c.x) < .12 and c.z > collar - .10)
    for s, p, n in arm_plane(.62):
        cut(shirt, p, n, armside(s))
    hands_off = lambda c: arm[kd.find(c)[1]] < .5
    cut(shirt, (0, 0, hip[2] + .005), (0, 0, -1), hands_off)
    modifier(shirt, 'SMOOTH', factor=.5, iterations=14); bake(shirt)
    push(shirt, .016)
    modifier(shirt, 'SUBSURF', levels=1, render_levels=1); bake(shirt)
    for v in shirt.data.vertices:
        k = max(0, min(1, (1.32 - v.co.z) / .30)) if abs(v.co.x) < .2 else 0
        v.co.x *= 1 + .10 * k; v.co.y *= 1 + .14 * k
    drape(shirt, solid, lambda c: 1.0 if c.z > collar - .055 and abs(c.x) < .10 else (.35 if c.z > sh[2] + .02 else 0))
    # shorts
    c, f, _ = sub(bco, bf, (bco[:, 2] > knee[2] + .02) & (bco[:, 2] < hip[2] + .13) & (arm < .3))
    shorts = to_mesh('shorts', c, f)
    cut(shorts, (0, 0, hip[2] + .085), (0, 0, 1))
    cut(shorts, (0, 0, knee[2] + .115), (0, 0, -1))
    modifier(shorts, 'SMOOTH', factor=.5, iterations=10); bake(shorts)
    push(shorts, .010)
    modifier(shorts, 'SUBSURF', levels=1, render_levels=1); bake(shorts)
    for v in shorts.data.vertices:
        k = max(0, min(1, (hip[2] - v.co.z) / .28))
        cx = hip[0] * (1 if v.co.x > 0 else -1)
        v.co.x = cx + (v.co.x - cx) * (1 + .26 * k); v.co.y *= 1 + .26 * k
    drape(shorts, solid, lambda c: 1.0 if c.z > hip[2] + .055 else 0)
    # the shirt hangs over the waistband
    ts = BVHTree.FromPolygons([v.co[:] for v in shorts.data.vertices], [tuple(p.vertices) for p in shorts.data.polygons])
    for v in shirt.data.vertices:
        if v.co.z < hip[2] + .12:
            hit = ts.find_nearest(v.co)
            if hit[0] is not None:
                d = (v.co - hit[0]).dot(hit[1])
                if d < .007:
                    v.co += hit[1] * (.007 - d)
    shirt.data.update()
    # collar and cuffs
    trim = to_mesh('trim', *band(shirt, lambda c: c.z > collar - .10 and abs(c.x) < .11, .014, .0035))
    # socks
    c, f, _ = sub(bco, bf, (bco[:, 2] < knee[2] + .02) & (bco[:, 2] > ankle[2] - .03) & (leg > .5))
    socks = to_mesh('socks', c, f)
    cut(socks, (0, 0, knee[2] - .052), (0, 0, 1))
    cut(socks, (0, 0, ankle[2] - .005), (0, 0, -1))
    modifier(socks, 'SMOOTH', factor=.5, iterations=3); bake(socks)
    top = knee[2] - .052
    push(socks, lambda c: .0065 + (.0045 if c.z > top - .032 else 0) + .005 * math.exp(-((c.z - .27) / .09) ** 2) * (1 if c.y < 0 else 0))
    # boots: fused toes through a voxel shell
    c, f, _ = sub(bco, bf, (bco[:, 2] < ankle[2] + .055) & (leg > .5))
    boots = to_mesh('boots', c, f)
    cut(boots, (0, ankle[1], ankle[2] + .022), (0, .25, 1))
    bm = bmesh.new(); bm.from_mesh(boots.data)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary]); bm.to_mesh(boots.data); bm.free()
    push(boots, .007)
    modifier(boots, 'REMESH', mode='VOXEL', voxel_size=.007); modifier(boots, 'SMOOTH', factor=.6, iterations=16); bake(boots)
    push(boots, .006)
    for v in boots.data.vertices:
        if v.co.z < .010:
            v.co.z = .002
    boots.data.update()
    # visible skin: forearms and hands, thighs and knees
    keep = (bw[:, HEAD] < .3) & ((arm > .5) | ((leg > .5) & (bco[:, 2] > knee[2] - .09) & (bco[:, 2] < knee[2] + .19)))
    c, f, _ = sub(bco, bf, keep)
    skin = to_mesh('skin', c, f)
    for s, p, n in arm_plane(.50):
        cut(skin, p, tuple(-x for x in n), armside(s))
    plain = lambda o: (np.array([v.co[:] for v in o.data.vertices]))
    # Garments copy nearby weights; the shirt must ignore the arms' lower half.
    emit(finish(shirt, 3000, .010), SHIRT, only(bw[:, FA_L] + bw[:, FA_R] < .4)); emit(finish(shorts, 1900, .012), SHORTS, only(arm < .05))
    emit(finish(trim, 400), TRIM, only(arm < .3))
    emit(finish(socks, 1100, .005), SOCKS, src); emit(finish(boots, 1300), BOOTS, src)
    finish(skin, 3600)
    pick = {}
    for limb in (True, False):
        c = plain(skin); m = np.array([(arm[kd.find(p)[1]] > .5) == limb for p in c])
        c2, f2, _ = sub(c, [tuple(p.vertices) for p in skin.data.polygons], m)
        emit(to_mesh('limb', c2, f2), SKIN, only(arm > .3 if limb else arm < .05))
    write('cuerpo', J)
    return J

def band(o, where, height, lift):
    """Ribbed collar: a rim that follows the open edge."""
    bm = bmesh.new(); bm.from_mesh(o.data)
    edge = {v for e in bm.edges if e.is_boundary for v in e.verts if where(v.co)}
    start = next(iter(edge)); loop = [start]; seen = {start}
    while True:
        nxt = [e.other_vert(loop[-1]) for e in loop[-1].link_edges if e.is_boundary and e.other_vert(loop[-1]) in edge and e.other_vert(loop[-1]) not in seen]
        if not nxt:
            break
        loop.append(nxt[0]); seen.add(nxt[0])
    pts = [v.co.copy() for v in loop]; bm.free()
    mid = sum(pts, Vector()) / len(pts)
    co, fs, n = [], [], len(pts)
    prof = [(-height * .6, lift * .6), (-height * .5, lift * 1.6), (height * .4, lift * 1.4), (height * .55, 0), (height * .3, -lift * 2.2), (-height * .3, -lift * 2.6)]
    for p in pts:
        r = Vector((p.x - mid.x, p.y - mid.y, 0)).normalized()
        for up, out in prof:
            co.append((p + r * out + Vector((0, 0, up)) - r * up * .35)[:])
    m = len(prof)
    for i in range(n):
        for k in range(m - 1):
            fs.append((i * m + k, ((i + 1) % n) * m + k, ((i + 1) % n) * m + k + 1, i * m + k + 1))
    return co, fs

# ---------------------------------------------------------------- heads
class Hair:
    def __init__(self, tree, centre):
        self.t, self.c, self.v, self.f = tree, centre, [], []

    def lock(self, root, d, length, width, lift, steps=5, droop=0.0, curl=0.0):
        """Tapered clump that travels over the skull with an arched profile."""
        p = Vector(root); d = Vector(d).normalized(); rings = []
        for k in range(steps + 1):
            t = k / steps
            near, n, _, _ = self.t.find_nearest(p)
            h = lift * (.35 + math.sin(math.pi * min(1, t * .8 + .15)) * .9)
            q = near + n * h if (p - near).dot(n) < h else p
            side = d.cross(n).normalized()
            wd = width * (math.sin(math.pi * (.22 + .74 * t)) if t < 1 else .06)
            rings.append((q, side, n, wd))
            d = (d - n * d.dot(n) * .8 + Vector((0, 0, -droop)) + side * curl).normalized()
            p = q + d * length / steps
        base = len(self.v)
        shape = [(-1, 0), (-.5, .55), (.12, .72), (.6, .45), (1, 0), (0, -.55)]
        for q, side, n, wd in rings:
            self.v += [(q + side * a * wd + n * b * wd * .62)[:] for a, b in shape]
        m = len(shape)
        for k in range(steps):
            for j in range(m):
                a, b = base + k * m + j, base + k * m + (j + 1) % m
                self.f.append((a, b, b + m, a + m))
        self.f.append(tuple(base + steps * m + j for j in range(m)))
        self.f.append(tuple(base + j for j in reversed(range(m))))

    def ball(self, c, r):
        bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
        base = len(self.v)
        self.v += [(Vector(c) + v.co)[:] for v in bm.verts]
        self.f += [tuple(v.index + base for v in f.verts) for f in bm.faces]; bm.free()

def scatter(points, normals, count, ok):
    """Even roots: farthest-point picks among the scalp vertices."""
    idx = [i for i in range(len(points)) if ok(points[i], normals[i])]
    pts = points[idx]; pick = [0]; d = np.linalg.norm(pts - pts[0], axis=1)
    while len(pick) < min(count, len(idx)):
        k = int(d.argmax()); pick.append(k); d = np.minimum(d, np.linalg.norm(pts - pts[k], axis=1))
    return [idx[k] for k in pick]

def build_head(number, J0):
    wipe()
    face = FACES[number]
    co, faces, groups, w, J = human(face)
    shift = J0['neck_01'] - J['neck_01']
    co = co + shift
    body = np.zeros(len(co), bool); body[list(groups['body'])] = True
    bco, bf, idx = sub(co, faces, body)
    bw = w[idx]; back = {int(i): k for k, i in enumerate(idx)}
    J = {k: v + shift for k, v in J.items()}
    keep = (bw[:, HEAD] > .10) & (bco[:, 2] > J0['neck_01'][2] - .035) & (np.abs(bco[:, 0]) < .13)
    hc, hf, hi = sub(bco, bf, keep)
    head = to_mesh('head', hc, hf)
    full = BVHTree.FromPolygons([tuple(c) for c in bco], bf)
    at = {int(i): k for k, i in enumerate(hi)}
    def mask(name):
        m = np.zeros(len(hc))
        for i, x in groups[name].items():
            if i in back and back[i] in at:
                m[at[back[i]]] = x
        return m
    lips, scalp, ears = mask('lips'), mask('scalp'), mask('ears')
    top = hc[:, 2].max()
    eyes = []
    for g in ('helper-l-eye', 'helper-r-eye'):
        ids = np.zeros(len(co), bool); ids[list(groups[g])] = True
        ec, ef, _ = sub(co, faces, ids)
        eyes.append((ec, ef, ec.mean(0), (ec[:, 0].max() - ec[:, 0].min()) / 2))
    # Lash line: rim of the eyelids; also drop what nobody sees (mouth, sockets).
    dark = np.zeros(len(hc))
    for ec, _, c, r in eyes:
        d = np.linalg.norm(hc - c, axis=1)
        front = hc[:, 1] < c[1] - r * .25
        dark = np.maximum(dark, np.where(front, np.clip(1 - (d - r * 1.03) / (r * .16), 0, 1), 0) * np.where(hc[:, 2] > c[2] - r * .1, 1, .35))
    ns = np.array([v.normal[:] for v in head.data.vertices])
    seen = occlusion(hc, ns, BVHTree.FromPolygons([tuple(c) for c in hc], hf), .12)
    inner = seen < .035
    attr = {'lips': lips, 'dark': dark}
    hair = Hair(BVHTree.FromPolygons([tuple(c) for c in hc], hf), Vector(hc[scalp > .5].mean(0)))
    crown = hc[scalp > .5]; low = crown[:, 2].min(); yc = crown[:, 1].mean()
    front_y = crown[:, 1].min(); H = top - low
    style = face['hair']
    # Cap: the scalp pushed out, thin on the sides for a barber's fade.
    depth = {'crop': .007, 'curls': .008, 'back': .008, 'fade': .0035, 'side': .008, 'afro': .020}[style]
    sel = scalp > .35
    cc, cf, ci = sub(hc, hf, sel & ~inner)
    cap = to_mesh('cap', cc, cf)
    modifier(cap, 'SUBSURF', levels=1, render_levels=1); bake(cap)
    rim = set()
    bm = bmesh.new(); bm.from_mesh(cap.data)
    rim = [v.co.copy() for v in bm.verts if v.is_boundary]; bm.free()
    from mathutils.kdtree import KDTree
    kt = KDTree(len(rim))
    for i, p in enumerate(rim):
        kt.insert(p, i)
    kt.balance()
    def thick(c):
        edge = min(1, kt.find(c)[2] / .022)
        up = max(0, min(1, (c.z - low) / H * 1.5 - .25))
        wave = noise.noise(c * (55 if style == 'afro' else 90)) * (.0045 if style == 'afro' else .0012)
        side = 1.0 if style in ('back', 'side') else .45 + .55 * up
        return -.0006 + (.0012 + (depth + wave) * side) * min(1, edge * 1.4)
    push(cap, thick)
    hn = ns
    H_ok = lambda lo, a=-9: (lambda p, n: scalp[np.abs(hc - p).sum(1).argmin()] > .5 and (p[2] - low) / H > lo and p[1] > a)
    R = lambda a, b: float(rng.uniform(a, b))
    if style == 'crop':
        for i in scatter(hc, hn, 92, H_ok(.52)):
            p = hc[i]; hair.lock(p, (p[0] * 2 + R(-.3, .3), -1, .25), R(.034, .05), R(.0085, .012), R(.010, .015), droop=.10)
    elif style == 'back':
        for i in scatter(hc, hn, 105, H_ok(.22)):
            p = hc[i]; hair.lock(p, (p[0] * 2.5 + R(-.12, .12), 1, .35 if p[1] < yc else -.5), R(.075, .11), R(.010, .014), R(.011, .017) * (.6 + .5 * min(1, (p[2] - low) / H)), steps=6, droop=.16)
    elif style == 'side':
        for i in scatter(hc, hn, 100, H_ok(.38)):
            p = hc[i]; hair.lock(p, (1 if p[0] > -.028 else -1, -.55 + R(-.2, .2), .15), R(.05, .075), R(.010, .0135), R(.011, .017), steps=6, droop=.22, curl=.08)
    elif style == 'curls':
        for i in scatter(hc, hn, 150, H_ok(.42)):
            p, n = hc[i], hn[i]; r = R(.0085, .0125)
            hair.ball(p + n * (r * .8 + R(.003, .012)), r)
    elif style == 'afro':
        for i in scatter(hc, hn, 170, H_ok(.12)):
            p, n = hc[i], hn[i]; up = min(1, (p[2] - low) / H)
            hair.ball(p + n * (.010 + .016 * up), R(.010, .0145))
    # Eyebrows as sculpted strokes along the ridge.
    for ec, _, c, r in eyes:
        s = 1 if c[0] > 0 else -1
        for k in range(9):
            t = k / 8
            x = c[0] + s * r * (-1.05 + 2.35 * t); z = c[2] + r * (1.32 + .30 * math.sin(t * 2.2) - .28 * t)
            hit = full.ray_cast(Vector((x, c[1] - .2, z)), Vector((0, 1, 0)), .4)
            if hit[0] is None:
                continue
            hair.lock(hit[0], (s, 0, .55 - .9 * t), .013, .0056 * (1.05 - .5 * t), .0022, steps=2)
    print('CARA', number, style, 'ojo', [round(float(x), 3) for x in eyes[0][2]], 'r', round(eyes[0][3], 4), 'cima', round(top, 3))
    src = (hc, bw[hi])
    # remove hidden faces after colours are known
    vis, vf, vi = sub(hc, hf, ~inner)
    skinned = to_mesh('face', vis, vf)
    ids = {tuple(np.round(p, 5)): k for k, p in enumerate(hc)}
    modifier(skinned, 'DECIMATE', ratio=.75); 
    g = skinned.vertex_groups.new(name='far')
    for v in skinned.data.vertices:
        g.add([v.index], 1.0 if v.co.y > yc - .03 else 0.05, 'REPLACE')
    skinned.modifiers[-1].vertex_group = 'far'
    bake(skinned)
    kd = KDTree(len(hc))
    for i, p in enumerate(hc):
        kd.insert(p, i)
    kd.balance()
    def paint(c, n):
        at_ = [kd.find(p)[1] for p in c]
        # Jaw stubble zone, fades to the cheeks.
        ec = eyes[0][2]; mouth = hc[lips > .5].mean(0)
        zone = np.clip((mouth[2] + .022 - c[:, 2] + (np.abs(c[:, 0]) - .02) * .75) / .018, 0, 1) * np.clip((c[:, 2] - mouth[2] + .062) / .012, 0, 1) * np.clip((yc + .015 - c[:, 1]) / .02, 0, 1)
        return {'lips': lips[at_], 'dark': dark[at_], 'scalp': zone}
    emit(skinned, SKIN, src, paint)
    for ec, ef, c, r in eyes:
        e = to_mesh('eye', ec, ef)
        # Slightly inward gaze; uv holds the iris plane in eye radii.
        emit(e, EYE, src, lambda p, n, c=c, r=r: {'uv': np.where((p[:, 1:2] < c[1]), np.stack([(p[:, 0] - c[0]) / r, (p[:, 2] - c[2]) / r], 1), 9.0)})
    emit(finish(cap, 1300), HAIR, src)
    emit(to_mesh('hair', hair.v, hair.f), HAIR, src)
    write('cabeza%d' % number, None, .07)

J0 = build_body()
for k in range(len(FACES)):
    build_head(k, J0)
