from pathlib import Path
import pandas as pd
import numpy as np

# 项目根目录与数据目录路径（支持从根目录或 scripts/ 目录直接运行）
BASE_DIR = Path(__file__).resolve().parent.parent
RAW_DIR = BASE_DIR / "data_raw"
CLEAN_DIR = BASE_DIR / "data_clean"
CLEAN_DIR.mkdir(parents=True, exist_ok=True)

# 1. 读取数据：跳过第2行中文说明
bs = pd.read_excel(RAW_DIR / "CSMAR_资产负债表_原始.xlsx", skiprows=[1])
inc = pd.read_excel(RAW_DIR / "CSMAR_利润表_原始.xlsx", skiprows=[1])

def clean_base(df):
    df["Stkcd"] = df["Stkcd"].astype(str).str.strip().str.zfill(6)
    df = df[df["Typrep"] == "A"].copy()
    df["Accper"] = pd.to_datetime(df["Accper"], format="mixed")
    df = df[df["Accper"].dt.month == 12].copy()
    df["Year"] = df["Accper"].dt.year
    df = df.drop_duplicates(subset=["Stkcd", "Year"], keep="first")
    return df

bs_clean = clean_base(bs)
inc_clean = clean_base(inc)

# 2. 剔除金融业（J开头）并重命名变量
bs_clean = bs_clean[~bs_clean["Indcd"].astype(str).str.startswith("J")].copy()
bs_clean = bs_clean.rename(columns={
    "A001121000": "OtherRec",
    "A001000000": "TotalAssets",
    "A002000000": "TotalLiab"
})
inc_clean = inc_clean.rename(columns={
    "B001101000": "Revenue",
    "B002000000": "NetProfit"
})

# 3. 合并资产负债表与利润表
panel = pd.merge(
    bs_clean[["Stkcd", "ShortName", "Indcd", "Year", "OtherRec", "TotalAssets", "TotalLiab"]],
    inc_clean[["Stkcd", "Year", "Revenue", "NetProfit"]],
    on=["Stkcd", "Year"],
    how="inner"
)

# 4. 剔除总资产异常行，构造核心实证指标
panel = panel[panel["TotalAssets"] > 0].copy()
panel["OtherRec"] = panel["OtherRec"].fillna(0)
panel["Tunneling"] = panel["OtherRec"] / panel["TotalAssets"]
panel["ROA"] = panel["NetProfit"] / panel["TotalAssets"]
panel["Lev"] = panel["TotalLiab"] / panel["TotalAssets"]
panel["Size"] = np.log(panel["TotalAssets"])

panel = panel.sort_values(["Stkcd", "Year"]).reset_index(drop=True)
print("清洗完成！最终面板数据预览：")
print(panel[["Stkcd", "ShortName", "Year", "Tunneling", "ROA", "Lev"]])

panel.to_csv(CLEAN_DIR / "cleaned_panel.csv", index=False, encoding="utf-8-sig")
panel.to_stata(CLEAN_DIR / "cleaned_panel.dta", write_index=False, version=118)