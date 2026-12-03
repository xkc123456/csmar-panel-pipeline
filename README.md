# CSMAR 财务数据自动化清洗与 Stata 面板计量流水线

## 项目简介

本项目是一个练习项目，是一个规范化的经管实证科研数据处理与计量分析流水线（Pipeline），基于国泰安（CSMAR）上市公司资产负债表与利润表原始数据，完成**自动化 Python 数据清洗、跨表合并与实证指标构建**，并输出可供 **Stata** 直接读取的面板数据集，进一步执行描述性统计、相关性检验与个体固定效应回归（检验大股东掏空行为对企业盈利能力的影响）。

---

## 目录结构说明

```text
csmar-panel-pipeline/
├── data_raw/                     # 原始数据目录（CSMAR 导出的原始 Excel 报表）
│   ├── CSMAR_资产负债表_原始.xlsx
│   └── CSMAR_利润表_原始.xlsx
├── data_clean/                   # 清洗后数据目录（供实证回归使用的面板数据）
│   ├── cleaned_panel.csv         # UTF-8-SIG 编码面板数据（便于核查与跨平台读取）
│   └── cleaned_panel.dta         # Stata 118 格式面板数据（保留完整变量结构）
├── scripts/                      # 核心处理与计量分析脚本
│   ├── clean_data.py             # Python 数据清洗与指标构造脚本
│   └── analysis.do               # Stata 面板设定、统计检验与固定效应回归脚本
├── .gitignore                    # Git 忽略规则（缓存、系统文件与 Stata 日志）
└── README.md                     # 项目说明文档
```

---

## 6 步数据清洗业务规则

`scripts/clean_data.py` 严格按照经管实证研究惯例执行以下 6 步清洗流程：

1. **跳过表头中文说明行**：读取 CSMAR 原始 Excel 时使用 `skiprows=[1]` 跳过第 2 行中文指标说明，保留标准英文字段名。
2. **股票代码与报表类型标准化**：将股票代码 `Stkcd` 转为字符串、去除首尾空格并左侧补零至 6 位（如 `000002`）；仅保留合并财务报表（`Typrep == "A"`）。
3. **会计期间筛选与唯一性去重**：将 `Accper` 解析为日期格式，仅保留年度报告数据（12 月期末，提取年份 `Year`），并按 `(Stkcd, Year)` 联合主键去重（保留首条记录）。
4. **剔除金融行业与科目重命名**：剔除证监会行业代码 `Indcd` 以 `J` 开头的金融类上市公司样本，并将 CSMAR 原始会计科目编码重命名为可读英文变量名（如 `A001121000` -> `OtherRec`、`A001000000` -> `TotalAssets`、`A002000000` -> `TotalLiab`、`B001101000` -> `Revenue`、`B002000000` -> `NetProfit`）。
5. **跨表内连接与异常值处理**：按 `(Stkcd, Year)` 对资产负债表和利润表执行内连接（`inner`）；剔除总资产 `TotalAssets <= 0` 的异常观测，并将缺失的其他应收款 `OtherRec` 填充为 `0`。
6. **实证变量构造与面板排序导出**：计算 `Tunneling`、`ROA`、`Lev`、`Size` 等核心指标，按 `(Stkcd, Year)` 升序排列后导出至 `data_clean/cleaned_panel.csv` 与 `data_clean/cleaned_panel.dta`。

---

## 核心实证变量定义表

| 变量名称 | 变量含义 | 实证角色 | 计算公式 / CSMAR 科目来源 |
| :--- | :--- | :--- | :--- |
| `ROA` | 总资产收益率 | 被解释变量 | `NetProfit / TotalAssets`（净利润 `B002000000` / 资产总计 `A001000000`） |
| `Tunneling` | 大股东资金占用（掏空程度） | 核心解释变量 | `OtherRec / TotalAssets`（其他应收款 `A001121000` / 资产总计 `A001000000`） |
| `Lev` | 资产负债率 | 控制变量 | `TotalLiab / TotalAssets`（负债合计 `A002000000` / 资产总计 `A001000000`） |
| `Size` | 企业规模 | 控制变量 | `ln(TotalAssets)`（资产总计 `A001000000` 取自然对数） |

---

## 运行结果预览

Python 清洗脚本生成的核心变量预览：

![Python 清洗输出预览](assets/01_python_cleaning_output.png)

Stata 描述性统计、相关性分析与固定效应回归结果：

![Stata 面板分析结果](assets/04_stata_results.png)

更多流程截图及结果解读见[详细学习实践与排错复盘](docs/PRACTICE_LOG.md)。

---

## 运行步骤

### 1. 环境准备

- **Python**：3.9+，需安装 `pandas`、`numpy`、`openpyxl`（用于读取 `.xlsx`）：
  ```bash
  pip install pandas numpy openpyxl
  ```
- **Stata**：Stata 15 及以上版本（兼容 Stata 118 `.dta` 格式）。

### 2. 运行 Python 数据清洗脚本

在仓库根目录执行（也支持在 `scripts/` 目录下直接运行）：

```bash
python scripts/clean_data.py
```

运行成功后，终端将输出最终面板数据预览，并在 `data_clean/` 目录下生成 `cleaned_panel.csv` 和 `cleaned_panel.dta`。

### 3. 运行 Stata 计量分析脚本

在 Stata 中将工作目录切换至本仓库根目录（或 `scripts/` 目录），然后执行：

```stata
do scripts/analysis.do
```

脚本将自动完成以下输出：
1. **面板声明**：将字符型 `Stkcd` 编码为数值型 `firm_id` 并执行 `xtset firm_id Year`。
2. **描述性统计（Table 1）**：`summarize Tunneling ROA Lev Size`。
3. **相关性分析（Table 2）**：`pwcorr Tunneling ROA Lev Size, star(0.05)`（标注 5% 显著性水平星号）。
4. **固定效应回归（Table 3）**：`xtreg ROA Tunneling Lev Size, fe`。

---

## 因果推断诊断（2026-12-03 新增）

`code/03_diagnostics.do` 在 `02_causal_models.do` 的基础上补齐了第一阶段、弱工具变量检验、Anderson–Rubin 区间、内生性检验与 10 项稳健性检验，结果见 [docs/DIAGNOSTICS_1203.md](docs/DIAGNOSTICS_1203.md)，表格与日志在 `code/out/`。

```powershell
& 'D:\StataMP-64.exe' /e do code\03_diagnostics.do
```

注意：`clean_causal_panel_v2.csv` 是由 `code/00b_build_panel_v2.py` 生成的**模拟面板**（与 `00_build_panel_safe.py` 同种子，仅新增 `InstOwn2019`），用于方法练习，不代表真实上市公司样本。
