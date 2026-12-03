*==============================================================
* 03_diagnostics.do
* Practice panel: DID + event study + 2SLS
* Adds the diagnostics and robustness checks missing from 02:
*   - pre-trend joint test
*   - first stage / Kleibergen-Paap rk Wald F
*   - Anderson-Rubin weak-IV-robust CI (grid inversion)
*   - control-function endogeneity test (DWH)
*   - threshold sensitivity, drop 2020, base-year 2018
*   - placebo year, randomization inference, alternate clustering
*   - industry x year FE, no-winsor, common-denominator (1/TA) control
*   - lagged instrument
* Outputs: 03_main_results.rtf, 03_first_stage.rtf, 03_robustness.csv,
*          03_key_numbers.csv, 03_diagnostics.log
*==============================================================
clear all
set more off
set seed 2026

import delimited "clean_causal_panel_v2.csv", case(preserve) clear
destring stkcd, replace
encode ind, gen(ind_num)
xtset stkcd year

* keep untouched copies for the no-winsor sensitivity check
foreach v in ROA Tunneling Size Lev IV_Tunneling {
    quietly gen double `v'_raw = `v'
}
winsor2 ROA Tunneling IV_Tunneling Size Lev, cuts(1 99) replace
quietly gen double invTA = exp(-Size)

*--------------------------------------------------------------
* 1. Main specifications
*--------------------------------------------------------------
reghdfe Tunneling DID Size Lev, absorb(stkcd year) vce(cluster stkcd)
est store m_did
scalar did_b = _b[DID]
scalar did_se = _se[DID]
scalar did_t = _b[DID]/_se[DID]
scalar did_p = 2*ttail(e(df_r), abs(did_t))
scalar did_n = e(N)

forvalues y = 2017/2023 {
    if `y' != 2019 {
        quietly gen d_`y' = (year == `y') * Treat
    }
}
reghdfe Tunneling d_2017 d_2018 d_2020 d_2021 d_2022 d_2023 Size Lev, ///
    absorb(stkcd year) vce(cluster stkcd)
test d_2017 d_2018
scalar preF = r(F)
scalar preP = r(p)
estadd scalar preF = preF
estadd scalar preP = preP
est store m_trend

*--------------------------------------------------------------
* 2. 2SLS with first stage and weak-IV diagnostics
*--------------------------------------------------------------
ivreghdfe ROA (Tunneling = IV_Tunneling) Size Lev, ///
    absorb(stkcd year) cluster(stkcd) first savefirst savefprefix(fs_)
est store m_iv
scalar kpFvalue = e(widstat)
scalar iv_b = _b[Tunneling]
scalar iv_t = _b[Tunneling]/_se[Tunneling]
scalar iv_p = 2*ttail(e(df_r), abs(iv_t))
quietly reghdfe Tunneling IV_Tunneling Size Lev, absorb(stkcd year) vce(cluster stkcd)
test IV_Tunneling
scalar fs_F = r(F)
estadd scalar Fstat = fs_F
est store m_fs

*--------------------------------------------------------------
* 3. Anderson-Rubin CI by grid inversion (just-identified)
*   for each b0: regress (ROA - b0*Tunneling) on IV + controls + FE,
*   AR p-value = 2*ttail(df, |t_IV|)
*--------------------------------------------------------------
quietly gen double ystar = .
scalar ar_lo = .
scalar ar_hi = .
forvalues i = 0/200 {
    scalar b0 = -1.00 + 0.005*`i'
    quietly {
        replace ystar = ROA - b0*Tunneling
        reghdfe ystar IV_Tunneling Size Lev, absorb(stkcd year) vce(cluster stkcd)
        scalar tv = _b[IV_Tunneling]/_se[IV_Tunneling]
        scalar pv = 2*ttail(e(df_r), abs(tv))
    }
    if pv > 0.05 {
        if ar_lo == . {
            scalar ar_lo = b0
        }
        scalar ar_hi = b0
    }
}
display "AR 95% CI: [" %6.3f ar_lo ", " %6.3f ar_hi "]"

*--------------------------------------------------------------
* 4. Control-function endogeneity test (OLS vs 2SLS)
*--------------------------------------------------------------
quietly reghdfe Tunneling IV_Tunneling Size Lev, absorb(stkcd year) vce(cluster stkcd) resid
quietly predict double v_hat, resid
quietly reghdfe ROA Tunneling v_hat Size Lev, absorb(stkcd year) vce(cluster stkcd)
test v_hat
scalar endog_p = r(p)
est store m_cf

quietly reghdfe ROA Tunneling Size Lev, absorb(stkcd year) vce(cluster stkcd)
scalar ols_b = _b[Tunneling]
scalar ols_t = _b[Tunneling]/_se[Tunneling]
est store m_ols

*--------------------------------------------------------------
* 5. Robustness battery
*--------------------------------------------------------------
postfile pf str34 spec double b double se double t double p double n using "03_robustness.dta", replace
post pf ("(1) baseline (winsor 1/99)") (did_b) (did_se) (did_t) (did_p) (did_n)

* 5a. alternative cutoffs on 2019 institutional ownership
foreach h in 25 30 40 45 {
    quietly gen byte tr_`h' = InstOwn2019 < `h'
    quietly gen double did_`h' = tr_`h'*Post
    quietly reghdfe Tunneling did_`h' Size Lev, absorb(stkcd year) vce(cluster stkcd)
    local b = _b[did_`h']
    local se = _se[did_`h']
    local t = `b'/`se'
    local p = 2*ttail(e(df_r), abs(`t'))
    post pf ("(2) cutoff InstOwn<`h'") (`b') (`se') (`t') (`p') (e(N))
}
quietly summarize InstOwn2019 if year == 2019, detail
local med = r(p50)
quietly gen byte tr_med = InstOwn2019 < `med'
quietly gen double did_med = tr_med*Post
quietly reghdfe Tunneling did_med Size Lev, absorb(stkcd year) vce(cluster stkcd)
local b = _b[did_med]
local se = _se[did_med]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(2) cutoff at median") (`b') (`se') (`t') (`p') (e(N))

* 5b. drop 2020 (partial treatment year)
preserve
quietly drop if year == 2020
quietly reghdfe Tunneling DID Size Lev, absorb(stkcd year) vce(cluster stkcd)
local b = _b[DID]
local se = _se[DID]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(3) drop 2020") (`b') (`se') (`t') (`p') (e(N))
restore

* 5c. placebo policy year 2018 (2017-2019 only)
preserve
quietly keep if year <= 2019
quietly gen byte post18 = year >= 2018
quietly gen double did18 = Treat*post18
quietly reghdfe Tunneling did18 Size Lev, absorb(stkcd year) vce(cluster stkcd)
local b = _b[did18]
local se = _se[did18]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(4) placebo 2018") (`b') (`se') (`t') (`p') (e(N))
restore

* 5d. alternative clustering: industry x year
quietly egen indyear = group(ind year)
quietly reghdfe Tunneling DID Size Lev, absorb(stkcd year) vce(cluster indyear)
local b = _b[DID]
local se = _se[DID]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(5) cluster industry-year") (`b') (`se') (`t') (`p') (e(N))

* 5e. industry x year FE (absorbs industry shocks)
quietly reghdfe Tunneling DID Size Lev, absorb(stkcd year ind_num#year) vce(cluster stkcd)
local b = _b[DID]
local se = _se[DID]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(6) industry-year FE") (`b') (`se') (`t') (`p') (e(N))

* 5f. no winsorization
quietly reghdfe Tunneling_raw DID Size_raw Lev_raw, absorb(stkcd year) vce(cluster stkcd)
local b = _b[DID]
local se = _se[DID]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(7) no winsor") (`b') (`se') (`t') (`p') (e(N))

* 5g. common-denominator control: add 1/TotalAssets
quietly reghdfe Tunneling DID Size Lev invTA, absorb(stkcd year) vce(cluster stkcd)
local b = _b[DID]
local se = _se[DID]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(8) add 1/TA control") (`b') (`se') (`t') (`p') (e(N))

* 5h. event study with 2018 as base year (anticipation-robust pre-trend test)
quietly gen double e17 = (year == 2017) * Treat
quietly gen double e19 = (year == 2019) * Treat
quietly gen double e20 = (year == 2020) * Treat
quietly gen double e21 = (year == 2021) * Treat
quietly gen double e22 = (year == 2022) * Treat
quietly gen double e23 = (year == 2023) * Treat
quietly reghdfe Tunneling e17 e19 e20 e21 e22 e23 Size Lev, ///
    absorb(stkcd year) vce(cluster stkcd)
test e17
scalar preF18 = r(F)
scalar preP18 = r(p)
display "Base-2018 pre-trend test: F = " %5.3f preF18 ", p = " %5.3f preP18

* 5i. IV with lagged instrument (mitigates contemporaneous shared shocks)
quietly gen double IV_lag = L.IV_Tunneling
quietly ivreghdfe ROA (Tunneling = IV_lag) Size Lev, ///
    absorb(stkcd year) cluster(stkcd)
local b = _b[Tunneling]
local se = _se[Tunneling]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(9) IV: lagged instrument") (`b') (`se') (`t') (`p') (e(N))

* 5j. IV with common-denominator control
quietly ivreghdfe ROA (Tunneling = IV_Tunneling) Size Lev invTA, ///
    absorb(stkcd year) cluster(stkcd)
local b = _b[Tunneling]
local se = _se[Tunneling]
local t = `b'/`se'
local p = 2*ttail(e(df_r), abs(`t'))
post pf ("(10) IV: add 1/TA") (`b') (`se') (`t') (`p') (e(N))
postclose pf
use "03_robustness.dta", clear
export delimited using "03_robustness.csv", replace

*--------------------------------------------------------------
* 6. Randomization inference (permute treatment across firms)
*--------------------------------------------------------------
import delimited "clean_causal_panel_v2.csv", case(preserve) clear
destring stkcd, replace
xtset stkcd year
winsor2 ROA Tunneling IV_Tunneling Size Lev, cuts(1 99) replace
quietly gen double invTA = exp(-Size)
tempfile panelft ft
quietly save `panelft', replace

preserve
quietly keep stkcd Treat
quietly duplicates drop
quietly gen long fid = _n
quietly save `ft', replace
restore

matrix RI = J(999, 1, .)
forvalues r = 1/999 {
    quietly use `ft', clear
    quietly gen double u = runiform()
    quietly sort u
    quietly gen byte tp = Treat
    quietly sort fid
    tempfile tpr
    quietly save `tpr', replace
    quietly use `panelft', clear
    quietly merge m:1 stkcd using `tpr', keep(match) nogen
    quietly gen double didp = tp*Post
    quietly reghdfe Tunneling didp Size Lev, absorb(stkcd year) vce(cluster stkcd)
    matrix RI[`r', 1] = _b[didp]
}
clear
svmat RI, names(ri_b)
quietly count if abs(ri_b1) >= abs(did_b)
scalar ri_p = r(N)/999
display "Randomization inference p = " %5.3f ri_p

*--------------------------------------------------------------
* 7. Export tables
*--------------------------------------------------------------
import delimited "clean_causal_panel_v2.csv", case(preserve) clear
destring stkcd, replace
xtset stkcd year
winsor2 ROA Tunneling IV_Tunneling Size Lev, cuts(1 99) replace
quietly gen double invTA = exp(-Size)

est restore m_did
estadd scalar kpF = .
estadd scalar preF = .
estadd scalar preP = .
est store m_did2
est restore m_trend
estadd scalar kpF = .
est store m_trend2
est restore m_iv
estadd scalar kpF = kpFvalue
estadd scalar ar_lo = scalar(ar_lo)
estadd scalar ar_hi = scalar(ar_hi)
estadd scalar preF = .
estadd scalar preP = .
est store m_iv2

esttab m_did2 m_trend2 m_iv2 using "03_main_results.rtf", replace ///
    b(%9.4f) t(%9.2f) star(* 0.1 ** 0.05 *** 0.01) ///
    title("Table 1: DID, event study and 2SLS with diagnostics") ///
    stats(N r2_a kpF preF preP ar_lo ar_hi, ///
        labels("Observations" "Adjusted R2" "KP rk Wald F" "Pre-trend F" ///
               "Pre-trend p" "AR 95% CI low" "AR 95% CI high") ///
        fmt(%9.0f %9.4f %9.1f %9.2f %9.3f %9.2f %9.2f)) ///
    mtitles("DID" "Event study" "2SLS")

esttab m_fs using "03_first_stage.rtf", replace ///
    b(%9.4f) t(%9.2f) star(* 0.1 ** 0.05 *** 0.01) ///
    title("First stage: Tunneling on IV_Tunneling") ///
    stats(N r2_a, labels("Observations" "Adjusted R2") fmt(%9.0f %9.4f))

* key numbers for the write-up
scalar mean_tun = .
quietly summarize Tunneling
scalar mean_tun = r(mean)
quietly summarize ROA
scalar mean_roa = r(mean)
quietly summarize Tunneling if year >= 2020
scalar post_mean_tun = r(mean)

tempname kf
file open `kf' using "03_key_numbers.csv", write replace text
file write `kf' "item,value" _n
file write `kf' "DID_coef," (did_b) _n
file write `kf' "DID_t," (did_t) _n
file write `kf' "DID_p," (did_p) _n
file write `kf' "pre_trend_F," (preF) _n
file write `kf' "pre_trend_p," (preP) _n
file write `kf' "pre_trend_F_base2018," (preF18) _n
file write `kf' "pre_trend_p_base2018," (preP18) _n
file write `kf' "first_stage_F," (fs_F) _n
file write `kf' "KP_rk_Wald_F," (kpFvalue) _n
file write `kf' "AR_CI_low," (ar_lo) _n
file write `kf' "AR_CI_high," (ar_hi) _n
file write `kf' "IV_coef," (iv_b) _n
file write `kf' "IV_t," (iv_t) _n
file write `kf' "OLS_coef," (ols_b) _n
file write `kf' "OLS_t," (ols_t) _n
file write `kf' "endogeneity_p," (endog_p) _n
file write `kf' "RI_p," (ri_p) _n
file write `kf' "mean_Tunneling," (mean_tun) _n
file write `kf' "mean_ROA," (mean_roa) _n
file write `kf' "DID_pct_of_mean_Tunneling," (did_b/mean_tun) _n
file close `kf'

display "DONE"
