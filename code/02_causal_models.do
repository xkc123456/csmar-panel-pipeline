clear all
import delimited "clean_causal_panel.csv", case(preserve) clear

* 1. 声明面板并做 1% 缩尾处理
xtset stkcd year
winsor2 ROA Tunneling IV_Tunneling Size Lev, cuts(1 99) replace

* 2. 模块 A：双向固定效应 DID（新《证券法》对大股东掏空的抑制）
reghdfe Tunneling DID Size Lev, absorb(stkcd year) vce(cluster stkcd)
est store Table1_DID

* 3. 平行趋势检验（以政策前一年 2019 为基准期）
forvalues y = 2017/2023 {
    if `y' != 2019 {
        gen d_`y' = (year == `y') * Treat
    }
}
reghdfe Tunneling d_2017 d_2018 d_2020 d_2021 d_2022 d_2023 Size Lev, absorb(stkcd year) vce(cluster stkcd)
est store Table1_Trend

* 4. 模块 B：工具变量法 2SLS（检验掏空对 ROA 的因果损害）
ivreghdfe ROA (Tunneling = IV_Tunneling) Size Lev, absorb(stkcd year) cluster(stkcd) first
est store Table2_IV

* 5. 导出规范三线表
esttab Table1_DID Table1_Trend Table2_IV using "causal_results.rtf", replace ///
    b(%9.4f) t(%9.2f) star(* 0.1 ** 0.05 *** 0.01) ///
    stats(N r2_a, fmt(%9.0f %9.4f) labels("Observations" "Adjusted R2")) ///
    title("Table 1 & 2: DID and IV Estimation Results")