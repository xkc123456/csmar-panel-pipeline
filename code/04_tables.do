*==============================================================
* 04_tables.do
* Publication tables and event-study figure for the practice panel.
*   code/out/04_descriptives.rtf   Table 1 descriptive statistics
*   code/out/04_correlation.rtf    Table 2 Pearson correlations
*   code/out/04_event_study.csv    event-study coefficients + 95% CI
*   code/out/04_event_study.png    coefficient plot
* Run from the project root:  StataMP-64.exe /e do code\04_tables.do
*==============================================================
clear all
set more off
set seed 2026

import delimited "clean_causal_panel_v2.csv", case(preserve) clear
destring stkcd, replace
xtset stkcd year
winsor2 ROA Tunneling IV_Tunneling Size Lev, cuts(1 99) replace

*--------------------------------------------------------------
* Table 1: descriptive statistics (analysis sample, N = 840)
*--------------------------------------------------------------
estpost summarize Tunneling ROA Size Lev IV_Tunneling, detail
esttab using "code/out/04_descriptives.rtf", replace ///
    cells("count(fmt(%9.0f)) mean(fmt(%9.4f)) sd(fmt(%9.4f)) min(fmt(%9.4f)) p50(fmt(%9.4f)) max(fmt(%9.4f))") ///
    label nonumber noobs ///
    title("Table 1: Descriptive statistics (winsorized 1/99, N = 840)")

*--------------------------------------------------------------
* Table 2: Pearson correlation matrix
*--------------------------------------------------------------
estpost correlate Tunneling ROA Size Lev, matrix listwise
esttab using "code/out/04_correlation.rtf", replace unstack not noobs compress ///
    b(%9.3f) star(* 0.1 ** 0.05 *** 0.01) ///
    title("Table 2: Pearson correlation matrix")

*--------------------------------------------------------------
* Event study: coefficients, 95% CI, and figure
*--------------------------------------------------------------
forvalues y = 2017/2023 {
    if `y' != 2019 {
        quietly gen d_`y' = (year == `y') * Treat
    }
}
reghdfe Tunneling d_2017 d_2018 d_2020 d_2021 d_2022 d_2023 Size Lev, ///
    absorb(stkcd year) vce(cluster stkcd)
scalar tcrit = invttail(e(df_r), 0.025)

local b17 = _b[d_2017]
local b18 = _b[d_2018]
local b20 = _b[d_2020]
local b21 = _b[d_2021]
local b22 = _b[d_2022]
local b23 = _b[d_2023]
local l17 = _b[d_2017] - tcrit*_se[d_2017]
local l18 = _b[d_2018] - tcrit*_se[d_2018]
local l20 = _b[d_2020] - tcrit*_se[d_2020]
local l21 = _b[d_2021] - tcrit*_se[d_2021]
local l22 = _b[d_2022] - tcrit*_se[d_2022]
local l23 = _b[d_2023] - tcrit*_se[d_2023]
local h17 = _b[d_2017] + tcrit*_se[d_2017]
local h18 = _b[d_2018] + tcrit*_se[d_2018]
local h20 = _b[d_2020] + tcrit*_se[d_2020]
local h21 = _b[d_2021] + tcrit*_se[d_2021]
local h22 = _b[d_2022] + tcrit*_se[d_2022]
local h23 = _b[d_2023] + tcrit*_se[d_2023]

tempname fh
file open `fh' using "code/out/04_event_study.csv", write replace text
file write `fh' "year,coef,se,lo,hi" _n
foreach y in 2017 2018 2019 2020 2021 2022 2023 {
    if `y' == 2019 {
        file write `fh' "2019,0,0,0,0" _n
    }
    else {
        local b  = _b[d_`y']
        local se = _se[d_`y']
        local lo = `b' - tcrit*`se'
        local hi = `b' + tcrit*`se'
        file write `fh' "`y'," (`b') "," (`se') "," (`lo') "," (`hi') _n
    }
}
file close `fh'

clear
set obs 7
gen int year = 2016 + _n
gen double coef = .
gen double lo = .
gen double hi = .

replace coef = `b17' if year == 2017
replace lo   = `l17' if year == 2017
replace hi   = `h17' if year == 2017
replace coef = `b18' if year == 2018
replace lo   = `l18' if year == 2018
replace hi   = `h18' if year == 2018
replace coef = 0     if year == 2019
replace coef = `b20' if year == 2020
replace lo   = `l20' if year == 2020
replace hi   = `h20' if year == 2020
replace coef = `b21' if year == 2021
replace lo   = `l21' if year == 2021
replace hi   = `h21' if year == 2021
replace coef = `b22' if year == 2022
replace lo   = `l22' if year == 2022
replace hi   = `h22' if year == 2022
replace coef = `b23' if year == 2023
replace lo   = `l23' if year == 2023
replace hi   = `h23' if year == 2023

twoway (rcap lo hi year, lcolor(navy) lwidth(medium)) ///
       (scatter coef year if year != 2019, mcolor(navy) msymbol(O) msize(medium)) ///
       (scatter coef year if year == 2019, mcolor(gs6) msymbol(Oh) msize(medium)), ///
    yline(0, lpattern(dash) lcolor(gs8)) ///
    xline(2019.5, lpattern(shortdash) lcolor(red)) ///
    xlabel(2017(1)2023) ///
    xtitle("Year") ytitle("DID estimate on Tunneling") ///
    title("Event study: 2020 Securities Law and tunneling") ///
    subtitle("Base year 2019; 95% CI; firm and year FE; SE clustered by firm") ///
    legend(order(2 "Point estimate" 3 "Base year") rows(1) region(lcolor(white))) ///
    graphregion(color(white)) plotregion(color(white))
graph export "code/out/04_event_study.png", replace width(1600) height(1000)
display "TABLES DONE"
