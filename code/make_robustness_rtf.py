"""Build a three-line RTF table from the Stata robustness CSV.

Stata's esttab cannot lay models out as rows, so the table is rendered here
straight from the estimates that 03_diagnostics.do saved.
"""
import csv
import sys

src = sys.argv[1]
dst = sys.argv[2]

rows = []
with open(src, newline="", encoding="utf-8") as f:
    for r in csv.DictReader(f):
        rows.append(r)

def fmt_p(p):
    try:
        v = float(p)
    except ValueError:
        return p
    if v < 0.001:
        return "<0.001"
    return f"{v:.3f}"

def esc(s):
    return s.replace("\\", "\\\\").replace("{", "\\{").replace("}", "\\}")

widths = [4600, 1500, 1500, 1300, 1300, 1000]

def cell_border(row_idx, last_row):
    top = "\\clbrdrt\\brdrs\\brdrw10" if row_idx == 0 else ""
    bottom = "\\clbrdrs\\brdrw10"
    if row_idx == 0:
        bottom = "\\clbrdrb\\brdrs\\brdrw5"
    if last_row:
        bottom = "\\clbrdrb\\brdrs\\brdrw10"
    return top + bottom

def make_row(cells, row_idx, last=False, bold=False):
    out = "\\trowd\\trgaph108\\trleft0"
    x = 0
    for w in widths:
        x += w
        out += "\\clbrdrt\\brdrs\\brdrw10" if row_idx == 0 else ""
        out += "\\clbrdrb\\brdrs\\brdrw10" if last else ("\\clbrdrb\\brdrs\\brdrw5" if row_idx == 0 else "")
        out += f"\\cellx{x}"
    for c in cells:
        out += "\\pard\\intbl\\q" + ("c" if c is not cells[0] else "l") + " "
        if bold:
            out += "\\b "
        out += esc(str(c)) + ("\\b0" if bold else "") + " \\cell "
    out += "\\row\n"
    return out

body = []
header = ["Specification", "Coef.", "S.E.", "t", "p", "N"]
body.append(make_row(header, 0, bold=True))

for i, r in enumerate(rows):
    vals = [
        r["spec"],
        f'{float(r["b"]):.4f}',
        f'{float(r["se"]):.4f}',
        f'{float(r["t"]):.2f}',
        fmt_p(r["p"]),
        f'{float(r["n"]):.0f}',
    ]
    body.append(make_row(vals, i + 1, last=(i == len(rows) - 1)))

rtf = (
    "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Times New Roman;}}\n"
    "\\fs20\n"
    "\\pard\\qc\\b Table 3: Robustness of the DID estimate\\b0\\par\n"
    "\\pard\\qc\\i Dependent variable: Tunneling\\i0\\par\n"
    "\\pard\\par\n"
    + "".join(body)
    + "\\pard\\par\n"
    "\\fs16 Notes: rows (1)-(8) are DID specifications; rows (9)-(10) report the 2SLS coefficient\\par\n"
    "on Tunneling. All specifications include firm and year fixed effects; standard errors are\\par\n"
    "clustered by firm unless stated otherwise. Row (3) drops 2020, the partial treatment year;\\par\n"
    "row (4) is a placebo using 2017-2019 with a fake 2018 policy date.\\par\n"
    "}"
)

with open(dst, "w", encoding="ascii") as f:
    f.write(rtf)
print("wrote", dst, "rows:", len(rows))
