"""Rebuild the practice panel with the 2019 institutional-ownership level kept.

Same RNG seed and draw order as code/00_build_panel_safe.py, so every original
column is byte-identical; the only addition is InstOwn2019 (the running variable
behind Treat), which the threshold-sensitivity checks need.
"""
import csv
import random

random.seed(2026)

n_firms = 120
years = list(range(2017, 2024))
sub_inds = ["C391", "C392", "C396"]

records = []
for i in range(1, n_firms + 1):
    stkcd = str(i).zfill(6)
    ind = sub_inds[i % 3]
    firm_fe = random.gauss(0, 0.02)
    base_size = random.uniform(21.0, 24.5)
    base_lev = random.uniform(0.25, 0.65)
    base_inst = random.uniform(5.0, 65.0)
    treat = 1 if base_inst < 35.0 else 0

    for y in years:
        post = 1 if y >= 2020 else 0
        did = treat * post
        ind_shock = {"C391": 0.012, "C392": 0.005, "C396": -0.006}[ind] * ((y - 2016) * 0.3)

        size = base_size + 0.06 * (y - 2017) + random.gauss(0, 0.08)
        lev = min(max(base_lev + random.gauss(0, 0.03), 0.05), 0.90)

        tunneling = max(
            0.035 + ind_shock - 0.015 * did + 0.01 * lev + random.gauss(0, 0.008),
            0.0005,
        )
        roa = (
            0.06 + firm_fe - 0.45 * tunneling
            + 0.005 * (size - 22.0) - 0.06 * lev + random.gauss(0, 0.015)
        )

        records.append({
            "stkcd": stkcd, "year": y, "ind": ind,
            "ROA": round(roa, 6), "Tunneling": round(tunneling, 6),
            "Size": round(size, 6), "Lev": round(lev, 6),
            "Treat": treat, "Post": post, "DID": did,
            "InstOwn2019": round(base_inst, 6),
        })

grp_sum, grp_cnt = {}, {}
for r in records:
    key = (r["ind"], r["year"])
    grp_sum[key] = grp_sum.get(key, 0.0) + r["Tunneling"]
    grp_cnt[key] = grp_cnt.get(key, 0) + 1

for r in records:
    key = (r["ind"], r["year"])
    r["IV_Tunneling"] = round((grp_sum[key] - r["Tunneling"]) / (grp_cnt[key] - 1), 6)

fieldnames = ["stkcd", "year", "ind", "ROA", "Tunneling", "Size", "Lev",
              "Treat", "Post", "DID", "IV_Tunneling", "InstOwn2019"]
with open("clean_causal_panel_v2.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=fieldnames)
    w.writeheader()
    w.writerows(records)

print("rows:", len(records))
