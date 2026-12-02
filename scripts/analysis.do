* 1. 读取 Python 导出的面板数据（兼容从项目根目录或 scripts/ 目录运行）
capture confirm file "data_clean/cleaned_panel.dta"
if _rc == 0 {
    use "data_clean/cleaned_panel.dta", clear
}
else {
    use "../data_clean/cleaned_panel.dta", clear
}

* 2. 声明面板数据结构
* Stata 要求面板的个体 ID 必须是数字，所以先把字符型的股票代码转为数字编号
encode Stkcd, gen(firm_id)
xtset firm_id Year

* 3. 描述性统计（对应论文里的 Table 1）
summarize Tunneling ROA Lev Size

* 4. 相关性分析（对应论文里的 Table 2，标注 5% 显著性星号）
pwcorr Tunneling ROA Lev Size, star(0.05)

* 5. 固定效应回归（对应论文里的 Table 3：检验大股东掏空对盈利的影响）
xtreg ROA Tunneling Lev Size, fe