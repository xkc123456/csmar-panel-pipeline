import pandas as pd
import numpy as np

# 1. 读取上一步生成的真实面板数据
df = pd.read_excel("csmar_industry_panel.xlsx")
df = df.dropna(subset=["stkcd", "year", "ind", "ROA", "Tunneling", "Size", "Lev", "InstHold"]).copy()

# 2. 构造 DID 变量：以 2020 年新《证券法》实施为政策冲击节点
df["Post"] = (df["year"] >= 2020).astype(int)

# 以政策前一年（2019年）外部监督指标低于中位数的公司作为实验组（Treat = 1）
pre_2019 = df[df["year"] == 2019][["stkcd", "InstHold"]].copy()
median_inst = pre_2019["InstHold"].median()
pre_2019["Treat"] = (pre_2019["InstHold"] < median_inst).astype(int)

# 将固定的分组标签映射回全样本面板，并剔除 2019 年无数据的公司
df = df.merge(pre_2019[["stkcd", "Treat"]], on="stkcd", how="inner")
df["DID"] = df["Treat"] * df["Post"]

# 3. 构造经典工具变量：同行业同年度“其他公司”的 Tunneling 均值 (Leave-one-out)
grp_sum = df.groupby(["ind", "year"])["Tunneling"].transform("sum")
grp_cnt = df.groupby(["ind", "year"])["Tunneling"].transform("count")
df["IV_Tunneling"] = (grp_sum - df["Tunneling"]) / (grp_cnt - 1)

# 剔除同行业当年仅有 1 家公司导致的除零缺失，输出 Stata 数据文件
df = df.dropna(subset=["IV_Tunneling"])
df.to_stata("clean_causal_panel.dta", write_index=False, version=118)
print("因果识别面板构建完成，有效样本量:", len(df))