"""
Draw the crow's foot ERD of the kodes_retail database as an SVG (and a PNG through
Chromium when Playwright is available).

Tables, columns, data types, primary keys, unique keys and foreign keys are read from
sql/schema.sql, so the diagram always matches the script. Only the layout, the short rule
next to each column and the line ends are set here.

Usage:  python3 scripts/draw_erd.py
Output: docs/erd.svg, docs/erd.png
"""
import re
from pathlib import Path
from xml.sax.saxutils import escape

SCHEMA = Path("sql/schema.sql").read_text(encoding="utf-8")
OUT = Path("docs")

RULES = {
    "countries": {"country_id": "auto increment", "country_name": "not null", "is_country": "default true"},
    "customers": {"customer_id": "auto increment", "is_guest": "default false",
                  "email": "optional, format checked", "phone": "optional, format checked"},
    "invoices": {"invoice_no": "", "customer_id": "not null", "country_id": "not null", "invoice_date": "default now",
                 "invoice_type": "Sale or Return", "status": "Completed or Cancelled",
                 "cancelled_at": "set when cancelled"},
    "invoice_lines": {"invoice_no": "", "line_no": "at least 1", "stock_code": "not null", "quantity": "not 0",
                      "unit_price": "price paid, 0 or more"},
    "products": {"stock_code": "", "description": "not null", "unit_price": "list price, 0 or more",
                 "is_stock_item": "default true"},
    "inventory": {"stock_code": "", "quantity_on_hand": "0 or more", "reorder_level": "0 or more",
                  "last_updated": "set on every change"},
}
GRID = [["customers", "countries"], ["invoices", "invoice_lines"], ["inventory", "products"]]

# Line ends: one = exactly one, many0 = zero or many, many1 = one or many, one0 = zero or one
RELATIONS = [
    ("customers", "invoices", "one", "many0"),
    ("countries", "invoices", "one", "many0"),
    ("invoices", "invoice_lines", "one", "many1"),
    ("products", "invoice_lines", "one", "many0"),
    ("products", "inventory", "one", "one0"),
]


def read_schema(sql: str):
    tables, links = {}, set()
    for name, body in re.findall(r"CREATE TABLE (\w+) \((.*?)\n\) ENGINE", sql, re.S):
        keys = {k: re.findall(r"\w+", cols) for k, cols in re.findall(r"(PRIMARY KEY|UNIQUE) \(([^)]*)\)", body)}
        foreign = re.findall(r"FOREIGN KEY \((\w+)\)\s+REFERENCES (\w+)", body)
        links |= {(parent, name) for _, parent in foreign}
        rows = []
        for col, kind in re.findall(r"^ {4}(\w+) +([A-Z]+(?:\([\d,]+\))?(?: UNSIGNED)?)", body, re.M):
            if col == "CONSTRAINT":
                continue
            marks = [m for m, on in (("PK", col in keys.get("PRIMARY KEY", [])), ("FK", col in dict(foreign)),
                                     ("UK", col in keys.get("UNIQUE", []))) if on]
            rows.append((marks, col, kind.lower(), RULES[name][col]))
        assert [r[1] for r in rows] == list(RULES[name]), f"RULES for {name} do not match schema.sql"
        tables[name] = rows
    assert set(tables) == set(RULES) and links == {(p, c) for p, c, _, _ in RELATIONS}, "relations do not match schema.sql"
    return tables


TABLES = read_schema(SCHEMA)

KEY_W, NAME_W, TYPE_W, RULE_W = 66, 136, 128, 184
BOX_W = KEY_W + NAME_W + TYPE_W + RULE_W
ROW, HEAD = 27, 36
GAP_X, GAP_Y, MARGIN, TOP, LEGEND = 118, 84, 28, 64, 40
INK, LINE, HEADER = "#1b2733", "#3d5166", "#23405e"

box_h = {t: HEAD + ROW * len(r) for t, r in TABLES.items()}
row_h = [max(box_h[t] for t in names) for names in GRID]
pos = {}
y = TOP
for names, h in zip(GRID, row_h):
    for c, t in enumerate(names):
        pos[t] = (MARGIN + c * (BOX_W + GAP_X), y)
    y += h + GAP_Y
W, H = 2 * MARGIN + 2 * BOX_W + GAP_X, y - GAP_Y + LEGEND + MARGIN

svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
       f'font-family="Inter, Helvetica, Arial, sans-serif" font-size="14">',
       '<style>.l{fill:none;stroke:%s;stroke-width:1.6}.m{fill:#fff;stroke:%s;stroke-width:1.6}'
       '.g{stroke:#dbe2ea}.t{fill:#566575}.n{fill:%s;font-weight:500}</style>' % (LINE, LINE, INK),
       f'<rect width="{W}" height="{H}" fill="#fff"/>',
       f'<text x="{MARGIN}" y="38" fill="{INK}" font-size="15">KoDes Retail ERD in crow\'s foot notation. '
       f'PK = primary key, FK = foreign key, UK = unique</text>']


def pill(x, cy, text):
    dark = text == "PK"
    fill, stroke, ink = (HEADER, HEADER, "#fff") if dark else ("#fff", "#8fa3b7", HEADER)
    return (f'<rect x="{x}" y="{cy - 9}" width="25" height="18" rx="4" fill="{fill}" stroke="{stroke}"/>'
            f'<text x="{x + 12.5}" y="{cy + 4}" text-anchor="middle" font-size="11" font-weight="600" fill="{ink}">{text}</text>')


for t, rows in TABLES.items():
    x, y = pos[t]
    h = box_h[t]
    svg.append(f'<rect x="{x}" y="{y}" width="{BOX_W}" height="{h}" rx="6" fill="#fff" stroke="{LINE}" stroke-width="1.4"/>')
    svg.append(f'<path d="M{x} {y + HEAD}V{y + 6}Q{x} {y} {x + 6} {y}H{x + BOX_W - 6}Q{x + BOX_W} {y} {x + BOX_W} {y + 6}'
               f'V{y + HEAD}Z" fill="{HEADER}"/>')
    svg.append(f'<text x="{x + 14}" y="{y + 24}" font-size="16" font-weight="600" fill="#fff">{t}</text>')
    for i, (marks, col, kind, rule) in enumerate(rows):
        ry = y + HEAD + i * ROW
        if i:
            svg.append(f'<line class="g" x1="{x + 1}" y1="{ry}" x2="{x + BOX_W - 1}" y2="{ry}"/>')
        for k, mark in enumerate(marks):
            svg.append(pill(x + 9 + k * 28, ry + ROW / 2, mark))
        ty = ry + 18.5
        svg.append(f'<text class="n" x="{x + KEY_W + 4}" y="{ty}">{col}</text>')
        svg.append(f'<text class="t" x="{x + KEY_W + NAME_W}" y="{ty}">{escape(kind)}</text>')
        svg.append(f'<text class="t" x="{x + KEY_W + NAME_W + TYPE_W}" y="{ty}">{escape(rule)}</text>')


def end(px, py, dx, dy, kind):
    """Line end at (px, py) on a box edge; (dx, dy) points away from the box."""
    nx, ny = -dy, dx

    def tick(d):
        return (f'<line class="l" x1="{px + dx * d + nx * 8}" y1="{py + dy * d + ny * 8}" '
                f'x2="{px + dx * d - nx * 8}" y2="{py + dy * d - ny * 8}"/>')

    def circle(d):
        return f'<circle class="m" cx="{px + dx * d}" cy="{py + dy * d}" r="5.5"/>'

    foot = "".join(f'<line class="l" x1="{px + dx * 15}" y1="{py + dy * 15}" x2="{px + nx * s}" y2="{py + ny * s}"/>'
                   for s in (-9, 9))
    return {"one": tick(10) + tick(16), "one0": tick(10) + circle(21),
            "many1": foot + tick(21), "many0": foot + circle(21)}[kind]


for parent, child, p_end, c_end in RELATIONS:
    (px, py), (cx, cy) = pos[parent], pos[child]
    if py == cy:  # Same row: straight horizontal line
        ly = py + HEAD + ROW / 2
        left = px < cx
        a, da = ((px + BOX_W, ly), (1, 0)) if left else ((px, ly), (-1, 0))
        b, db = ((cx, ly), (-1, 0)) if left else ((cx + BOX_W, ly), (1, 0))
        path = f"M{a[0]} {a[1]}H{b[0]}"
    else:  # Rows above each other: vertical line, with one bend when the columns differ
        down = py < cy
        a = (px + BOX_W / 2, py + box_h[parent] if down else py)
        b = (cx + (BOX_W / 2 if px == cx else BOX_W - 90), cy if down else cy + box_h[child])
        da, db = ((0, 1), (0, -1)) if down else ((0, -1), (0, 1))
        mid = (row_h[0] + TOP + GAP_Y / 2) if px != cx else a[1]
        path = f"M{a[0]} {a[1]}V{mid}H{b[0]}V{b[1]}"
    svg.append(f'<path class="l" d="{path}"/>')
    svg.append(end(*a, *da, p_end) + end(*b, *db, c_end))

# Legend: the four line ends, each drawn against a short piece of box edge
lx, ly = MARGIN, H - MARGIN
for kind, label in [("one", "exactly one"), ("one0", "zero or one"), ("many1", "one or many"), ("many0", "zero or many")]:
    svg.append(f'<path class="l" d="M{lx} {ly - 11}V{ly + 11}M{lx} {ly}H{lx + 40}"/>' + end(lx, ly, 1, 0, kind))
    svg.append(f'<text class="t" x="{lx + 52}" y="{ly + 5}">{label}</text>')
    lx += 190

svg.append("</svg>")
text = re.sub(r"(\d)\.0(?=\D)", r"\1", "".join(svg))  # 42.0 -> 42
(OUT / "erd.svg").write_text(text, encoding="utf-8")
print(f"docs/erd.svg written ({len(text):,} bytes, {W} x {H})")

try:
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": W, "height": H}, device_scale_factor=2)
        page.set_content(f'<html><body style="margin:0">{text}</body></html>')
        page.locator("svg").screenshot(path=str(OUT / "erd.png"), animations="disabled", timeout=20000)
        browser.close()
    print("docs/erd.png written")
except Exception as e:  # Playwright is optional
    print("png skipped:", str(e).splitlines()[0])
