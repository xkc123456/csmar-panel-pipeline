import time
import numpy as np
import pandas as pd
import akshare as ak

def pick_col(df, candidates):
    """兼容接口列名微调，自动匹配可用字段"""
    for c in candidates:
        if c in df.columns:
            return c
    raise KeyError(f"未找到预期列名 {candidates}，当前列名为: {list(df.columns)}")

years = list(range(2017, 2024))
panel_list = []

for y in years:
    report_date = f"{y}1231"
    print(f"正在抓取 {y} 年报公开数据...")
    
    # 1. 从东方财富公开接口抓取全市场资产负债表与利润表
    bs = ak.stock_zcfz_em(date=report_date)
    inc = ak.stock_lrb_em(date=report_date)
    
    # 2. 匹配关键财务字段
    code_bs = pick_col(bs, ["股票代码"])
    ind_col = pick_col(bs, ["所处行业", "行业"])
    asset_col = pick_col(bs, ["资产-总资产", "总资产"])
    debt_col = pick_col(bs, ["负债-总负债", "总负债"])
    other_rec_col = pick_col(bs, ["资产-其他应收款", "其他应收款"])
    
    code_inc = pick_col(inc, ["股票代码"])
    profit_col = pick_col(inc, ["净利润", "归属于母公司所有者的净利润"])
    
    bs_sub = bs[[code_bs, ind_col, asset_col, debt_col, other_rec_col]].copy()
    bs_sub.columns = ["stkcd", "ind", "total_asset", "total_debt", "other_rec"]
    
    inc_sub = inc[[code_inc, profit_col]].copy()
    inc_sub.columns = ["stkcd", "net_profit"]
    
    # 3. 合并单年数据
    df_y = pd.merge(bs_sub, inc_sub, on="stkcd", how="inner")
    df_y["year"] = y
    panel_list.append(df_y)
    
    time.sleep(1.5)  # 礼貌停顿，避免请求过快被接口限流

df = pd.concat(panel_list, ignore_index=True)

# 4. 数值类型清洗与指标计算
for col in ["total_asset", "total_debt", "other_rec", "net_profit"]:
    df[col] = pd.to_numeric(df[col], errors="coerce")

df = df[df["total_asset"] > 0].dropna(subset=["ind", "net_profit", "total_debt"]).copy()
df["stkcd"] = df["stkcd"].astype(str).str.zfill(6)

# 筛选制造业大类（包含电子、半导体、通信设备、医药等，保证同行业年度样本充足）
target_inds = ["半导体", "消费电子", "电子元件", "通信设备", "光学光电子", "化学制药", "医疗器械"]
df = df[df["ind"].isin(target_inds)].copy()

df["ROA"] = df["net_profit"] / df["total_asset"]
df["Tunneling"] = df["other_rec"].fillna(0) / df["total_asset"]
df["Size"] = np.log(df["total_asset"])
df["Lev"] = df["total_debt"] / df["total_asset"]
df["InstHold"] = df["Size"]  # 用企业规模代理外部监督强度

cols = ["stkcd", "year", "ind", "ROA", "Tunneling", "Size", "Lev", "InstHold"]
df_out = df[cols].drop_duplicates(subset=["stkcd", "year"]).sort_values(["stkcd", "year"])
df_out.to_excel("csmar_industry_panel.xlsx", index=False)

print(f"真实 A 股数据抓取完成！共 {df_out['stkcd'].nunique()} 家真实上市公司，{len(df_out)} 条观测值。")