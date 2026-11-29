import json, math, os, copy, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
R = 76.0
SQ3 = math.sqrt(3)

def hex_vertices(cx, cy):
    return [(cx + R*math.cos(math.radians(60*i)), cy + R*math.sin(math.radians(60*i))) for i in range(6)]

def hex_center(q, r):
    return (1.5*R*q, SQ3*R*(r + q/2))

def make_cluster(prefix, coords, offset, region):
    pts = [hex_center(q, r) for q, r in coords]
    mx = sum(p[0] for p in pts)/len(pts)
    my = sum(p[1] for p in pts)/len(pts)
    cells = []
    for idx, (q, r) in enumerate(coords):
        x, y = hex_center(q, r)
        x = x - mx + offset[0]
        y = y - my + offset[1]
        cells.append({
            "id": f"{prefix}{idx}", "shape": "hex", "sides": 6,
            "center": [round(x, 3), round(y, 3)],
            "vertices": [[round(vx, 3), round(vy, 3)] for vx, vy in hex_vertices(x, y)],
            "region": region, "landmarks": [], "petal_of": None
        })
    return cells

def add_petal(cells, hex_idx, edge_i, petal_id):
    hx = cells[hex_idx]
    vs = hx["vertices"]
    p0 = vs[edge_i]; p1 = vs[(edge_i+1) % 6]
    mx = (p0[0]+p1[0])/2; my = (p0[1]+p1[1])/2
    cx, cy = hx["center"]
    nx = mx-cx; ny = my-cy
    ln = math.hypot(nx, ny); nx/=ln; ny/=ln
    q0 = (p0[0], p0[1]); q1 = (p1[0], p1[1])
    q2 = (p1[0]+nx*R, p1[1]+ny*R); q3 = (p0[0]+nx*R, p0[1]+ny*R)
    poly = [q0, q1, q2, q3]
    area = sum(poly[i][0]*poly[(i+1)%4][1]-poly[(i+1)%4][0]*poly[i][1] for i in range(4))
    if area < 0:
        poly = poly[::-1]
    cenx = sum(p[0] for p in poly)/4; ceny = sum(p[1] for p in poly)/4
    return {
        "id": petal_id, "shape": "square", "sides": 4,
        "center": [round(cenx, 3), round(ceny, 3)],
        "vertices": [[round(vx, 3), round(vy, 3)] for vx, vy in poly],
        "region": hx["region"], "landmarks": [], "petal_of": hx["id"]
    }

west = make_cluster("w", [(0,0),(1,0),(0,1),(1,1)], (-540, 20), "garden")
center = make_cluster("c", [(0,0),(1,0),(-1,0),(0,1),(0,-1),(1,-1),(-1,1)], (0, 0), "hall")
east = make_cluster("e", [(0,0),(1,0),(-1,0),(0,1),(0,-1)], (520, 20), "forge")

petals = []
for args in [
    (west, 0, 4, "wN"), (west, 2, 2, "wW"), (west, 3, 0, "wE"),
    (center, 2, 3, "cW"), (center, 4, 4, "cN"), (center, 5, 0, "cE"),
    (center, 3, 1, "cS"), (center, 6, 2, "cSW"),
    (east, 2, 3, "eW"), (east, 4, 4, "eN"), (east, 1, 0, "eE"), (east, 3, 1, "eS"),
]:
    petals.append(add_petal(*args))

allcells = west + center + east + petals

def shared_edges(cells):
    out = {}
    for a in cells:
        for i in range(a["sides"]):
            va = a["vertices"][i]; vb = a["vertices"][(i+1)%a["sides"]]
            for b in cells:
                if a is b: continue
                for j in range(b["sides"]):
                    vc = b["vertices"][j]; vd = b["vertices"][(j+1)%b["sides"]]
                    if (abs(va[0]-vd[0])<0.5 and abs(va[1]-vd[1])<0.5 and
                        abs(vb[0]-vc[0])<0.5 and abs(vb[1]-vc[1])<0.5):
                        out[(a["id"],i)] = (b["id"],j)
    return out

sh = shared_edges(allcells)
for cell in allcells:
    cell["neighbors"] = []
    for i in range(cell["sides"]):
        pair = sh.get((cell["id"], i))
        cell["neighbors"].append(pair[0] if pair else None)
    cell["shared"] = {i: sh[(cell["id"],i)] for i in range(cell["sides"]) if (cell["id"],i) in sh}

# landmarks
cell_by_id = {c["id"]: c for c in allcells}
cell_by_id["w1"]["landmarks"].append({"ref": "nav_arbor"})
cell_by_id["c0"]["landmarks"].append({"ref": "nav_bell"})
cell_by_id["e0"]["landmarks"].append({"ref": "nav_forge"})
struct = {
    "wN": "str_root", "wW": "str_shards", "wE": "str_lantern",
    "cW": "str_eye", "cN": "str_lantern", "cE": "str_eye",
    "cS": "str_shards", "cSW": "str_root",
    "eW": "str_shards", "eN": "str_lantern", "eE": "str_tally", "eS": "str_tally",
}
for cid, ref in struct.items():
    cell_by_id[cid]["landmarks"].append({"ref": ref, "edge": 0, "offset": 0.58})

def clean_cell(c):
    return {k: c[k] for k in ("id","shape","sides","center","vertices","region","neighbors","landmarks")}


def edge_mid(cell, i):
    vs = cell["vertices"]
    a = vs[i]; b = vs[(i + 1) % cell["sides"]]
    return ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5)


def edge_outward(cell, i):
    vs = cell["vertices"]
    a = vs[i]; b = vs[(i + 1) % cell["sides"]]
    mx, my = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
    cx, cy = cell["center"]
    nx, ny = mx - cx, my - cy
    ln = math.hypot(nx, ny) or 1.0
    return nx / ln, ny / ln


def fill_full_graph(cells):
    """Every half-edge gets a neighbour id. Interior edges keep their geometric
    partner; boundary edges are attached to a nearby cell across the seam, with
    a deterministic fallback that guarantees a closed, strongly connected graph."""
    by_id = {c["id"]: c for c in cells}
    nb = {c["id"]: list(c["neighbors"]) for c in cells}
    boundary = []
    for c in cells:
        for i, n in enumerate(c["neighbors"]):
            if n is None:
                boundary.append((c["id"], i))
    # nearest cell in the outward direction
    for cid, e in boundary:
        cell = by_id[cid]
        mx, my = edge_mid(cell, e)
        nx, ny = edge_outward(cell, e)
        best = None
        best_score = 1e30
        for oid, other in by_id.items():
            if oid == cid:
                continue
            ox, oy = other["center"]
            dx, dy = ox - mx, oy - my
            proj = dx * nx + dy * ny
            if proj <= 1.0:
                continue
            perp = abs(dx * ny - dy * nx)
            score = math.hypot(dx, dy) + perp * 1.5
            if score < best_score:
                best_score = score
                best = oid
        nb[cid][e] = best
    # fallback: cycle through the remaining boundary half-edges
    n = len(boundary)
    for idx, (cid, e) in enumerate(boundary):
        if nb[cid][e] is not None:
            continue
        j = 1
        while j <= n:
            oc, _ = boundary[(idx + j) % n]
            if oc != cid:
                nb[cid][e] = oc
                break
            j += 1
    # no self loops / no holes
    for cid in nb:
        for i, t in enumerate(nb[cid]):
            if t is None or t == cid:
                nb[cid][i] = next(x for x in nb if x != cid)
    return nb


def graph_adj(nb):
    adj = {cid: set() for cid in nb}
    for cid, row in nb.items():
        for t in row:
            if t and t != cid:
                adj[cid].add(t)
    return adj


def reachable(adj, start, reverse=False):
    if reverse:
        rev = {cid: set() for cid in adj}
        for u in adj:
            for v in adj[u]:
                rev[v].add(u)
        adj = rev
    seen = {start}
    q = collections.deque([start])
    while q:
        u = q.popleft()
        for v in adj[u]:
            if v not in seen:
                seen.add(v)
                q.append(v)
    return seen


def shortest_path(nb, start, goal):
    adj = graph_adj(nb)
    q = collections.deque([start])
    prev = {start: None}
    while q:
        u = q.popleft()
        if u == goal:
            break
        for v in adj[u]:
            if v not in prev:
                prev[v] = u
                q.append(v)
    if goal not in prev:
        return []
    path = []
    u = goal
    while u is not None:
        path.append(u)
        u = prev[u]
    return list(reversed(path))


baseline = fill_full_graph(allcells)
for c in allcells:
    c["neighbors"] = baseline[c["id"]]

# Validate the baseline.
adj = graph_adj(baseline)
assert len(reachable(adj, "w0")) == len(allcells)
assert len(reachable(adj, "w0", reverse=True)) == len(allcells)
assert not any(t is None or t == cid for cid, row in baseline.items() for t in row)
print("baseline strongly connected; A-B:", shortest_path(baseline, "w0", "e4"))

# The only structural difference between the two levels: one half-edge.
level2_neighbors = {cid: list(row) for cid, row in baseline.items()}
level2_neighbors["w1"][1] = "c5"
assert len(reachable(graph_adj(level2_neighbors), "w0")) == len(allcells)
assert len(reachable(graph_adj(level2_neighbors), "w0", reverse=True)) == len(allcells)
print("level 2 strongly connected; A-B:", shortest_path(level2_neighbors, "w0", "e4"))
print("changed half-edge: w1[1] ->", level2_neighbors["w1"][1], "(level 1:", baseline["w1"][1], ")")

os.makedirs(os.path.join(ROOT, "data", "levels"), exist_ok=True)
cells1 = [clean_cell(c) for c in allcells]
cells2 = copy.deepcopy(cells1)
for c in cells2:
    if c["id"] == "w1":
        c["neighbors"][1] = "c5"

levels = {
    "level_1": {
        "version": 2,
        "id": "level_1",
        "title": "第一幕 · 回声庭院",
        "subtitle": "苔庭 · 潮厅 · 烬庭",
        "start": "w0", "a": "w0", "b": "e4",
        "cells": cells1,
    },
    "level_2": {
        "version": 2,
        "id": "level_2",
        "title": "第二幕 · 同图异门",
        "subtitle": "同样的庭院，有一条边换了去向",
        "start": "w0", "a": "w0", "b": "e4",
        "cells": cells2,
    },
}
for lid, data in levels.items():
    with open(os.path.join(ROOT, "data", "levels", lid + ".json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

# Structural diff check.
diff = []
for c1, c2 in zip(cells1, cells2):
    assert c1["vertices"] == c2["vertices"]
    assert c1["region"] == c2["region"]
    assert c1["landmarks"] == c2["landmarks"]
    for i, (a, b) in enumerate(zip(c1["neighbors"], c2["neighbors"])):
        if a != b:
            diff.append((c1["id"], i, a, b))
print("neighbor diff:", diff)

print("Board extents:", min(p[0] for c in allcells for p in c["vertices"]), max(p[0] for c in allcells for p in c["vertices"]),
      min(p[1] for c in allcells for p in c["vertices"]), max(p[1] for c in allcells for p in c["vertices"]))
print("cells:", len(allcells), "boundary edges filled:", sum(1 for c in allcells for i,t in enumerate(c["neighbors"]) if t is None))
print("wrote levels")
