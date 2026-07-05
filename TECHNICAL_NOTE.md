# Technical Note: GLOBIOM FADN Cost Allocation Module

**Author:** Dimitrios Kremmydas
**Repository:** `iiasa_fadn/code`

---

## 1. Executive Summary

This note documents the R/GAMS pipeline that converts EU Farm Accountancy Data Network (FADN) farm-level accountancy data into per-hectare and per-unit production costs for the GLOBIOM model. FADN reports each farm's costs as farm-level totals per cost category (e.g. total fertiliser spend), not broken down by the individual activities. GLOBIOM, on the other hand, needs unit costs (€/ha) by **crop**, **production system** (subsistence SS, low-input LI, high-input HI, irrigated IR) and **NUTS2 region**.

The pipeline closes this gap in two stages:

1. A **Bayesian (HPD – Highest Posterior Density) input-output allocation model**, implemented in GAMS, estimates farm-level unit costs per crop and cost category, using a Leontief (fixed-coefficient) technology whose coefficients are shrunk toward regional/farm-type priors and then corrected so they reproduce each farm's own observed total cost exactly.
2. A rule-based **R post-processing layer** aggregates the farm-level estimates to NUTS2/EU quantiles, maps them onto the GLOBIOM crop/region/production-system classification, enforces cross-technology and cross-region plausibility (ordering, output-value caps, EU-wide outlier caps), projects 2020 estimates back to 2000/2010 using GLOBIOM output-value trends, and re-splits the validated total costs back into individual cost categories.

The final deliverable, `GLOBIOM_COSTS.RDS`, is validated both internally (accounting-consistency and plausibility checks) and externally (comparison against an independent benchmark dataset, with choropleth maps to spot outlier NUTS2 regions).

---

## 2. Project Background and Objective

IIASA's GLOBIOM model requires production-cost inputs at a resolution that no single data source provides directly: **€/ha by crop, by production system, by NUTS2 region, for the years 2000, 2010 and 2020**. FADN is the richest available source of farm-level cost data for the EU, but it has two structural limitations relative to this requirement:

- **Costs are reported at farm level, not per activity.** A mixed farm growing wheat, maize and barley reports one total fertiliser bill, not three.
- **FADN does not use GLOBIOM's classification.** Regions are FADN NUTS2 codes, farms are classified by Type of Farming (TF14) rather than by GLOBIOM production system, and the panel used here runs 2014–2020, not back to 2000.

The objective of this module is to statistically allocate FADN's farm-level cost totals down to the crop level, aggregate the results into GLOBIOM's crop/region/production-system grid, and extend them across the three GLOBIOM benchmark years, producing a defensible, validated, and reproducible cost dataset for use as a GLOBIOM model input.

This note documents the pipeline as implemented in the `code/` repository: raw FADN import, table construction, outlier handling, imputation, the cost-allocation optimisation, the mapping to GLOBIOM nomenclature, and validation.

---

## 3. Overview of the FADN Data Used

FADN (Farm Accountancy Data Network) is a panel of commercial farm accounts collected annually across EU member states, following the RICC/1680 reporting nomenclature. Farms in the sample are classified along three main dimensions used throughout this pipeline:

- **Region**: NUTS0 (country), NUTS1, NUTS2.
- **Type of Farming (TF14 / TF8 / TF3)**: a 14-class technical-economic specialisation typology (aggregating to 8 and to a 3-way crop/animal/mixed split). See Annex C for the full table.
- **Economic size class (ESC / ESC6)**: a 14-class standard-output size classification, aggregated to 6 bands (small/medium/large groupings). See Annex C.
- **Organic status**: conventional, organic, mixed, or converting.

Raw data arrives as one CSV file per country per year from 2014–2020. Because the 2000 and 2010 GLOBIOM benchmark years fall outside this window, this pipeline does not estimate them independently from FADN; it derives them from the 2020 estimate by scaling with GLOBIOM's own output-value index (see §9 and §12).

We split the FADN original csv dataset into the following tables, which are used throughout the pipeline:

- **Table A+B** — farm identification / structure
- **Table SE** — farm economic results
- **Table H** — cost-category breakdown
- **Table I** — crop-level area / production / output
- **Table C** — labor
- **Table D** — assets
- **Table M** — subsidies

See Annex C for the full list of columns and codes.

---

## 4. Data Preparation and Processing

The raw FADN CSVs pass through four preparatory steps before cost allocation begins:

| Step | Script | What it does |
|---|---|---|
| 1 | `01_import_fadn_data.R` | Reads the raw per-country/per-year CSV files (selected via a configurable filename regex, default `^[A-Z]{3}(201[4-9]\|2020)\.csv$`) and converts them to R-friendly RDS files, one per source file. |
| 2 | `02_convert_to_tables.R` | Reshapes the imported data into the standard FADN "tables" used throughout the rest of the pipeline, using the column/code definitions in `external_data/raw_data_codes.inc.2020.R` and `dictionary.xlsx::CROPS`: farm identification/structure (**Table A+B**), farm economic results (**Table SE**), cost-category breakdown (**Table H**), crop-level area/production/output (**Table I**), plus Tables C, D and M. |
| 3 | `03_outliers.R` | Detects implausible observations using two complementary methods. **(a) Bivariate farm-level check**: a regression of total output (`TO`) on total cost (`TC`) fitted per `YEAR × TF8 × NUTS0 × ORGANIC` group; farm-years flagged by either the residual-standard-deviation rule (`CONFIG$bivariate_sd_max`) or Cook's distance (`CONFIG$bivariate_cooks_threshold`) are **removed entirely** (all tables) as whole farm-year records. **(b) Univariate per-crop check**: an IQR-based rule on `YIELD` and `PRICE` separately, computed per `CROP × NUTS0` with crop-specific coefficient overrides (`CONFIG$iqr_coeff`, `CONFIG$crop.groups`); flagged values are **set to `NA`** (not removed) for Step 4 to impute. |
| 4 | `04_impute.R` | Fills missing/outlier-nulled values. Non-grassland crop yields/prices use a hierarchical median gap-fill cascade — `NUTS2 → NUTS1 → NUTS0 → neighbouring country → NUTS0 (all years) → EU (year) → EU (all years)` — with a minimum sample-size threshold at each level before falling back further. Pasture/rough-grazing (`CGRSXRG`/`CRG`) is handled differently: FADN's own yield for these categories is **replaced outright** (not gap-filled) using external CAPRI/EUROSTAT grassland yield series (`GRAE.GRAS`/`GRAI.GRAS`/`UVAG.GRAS`, loaded from CAPRI GDX files via `external_data/IFMCAP_CAPRI_mappings.xlsx`) split between the two categories by each farm's area shares (`YIELD.CGRSXRG = EUROSTAT.VALUE / (SHARE.CGRSXRG + SHARE.CGR × 0.428)`, reflecting an assumed 1.4×/0.6× EUROSTAT split between the two grassland types). The reconciled `A × PRICE × YIELD` is then blended with the originally reported `TO` into a final rebalanced output-value estimate (`To.est.new`) — **this rebalanced value, not the raw reported `TO`, is what Table I carries forward as `TO` into Step 5.** |

Each script follows the repository's "R Flow" convention as described in Annex G.

---

## 5. Definition of Farms, Activities, and Cost Categories

### 6.1 Farms

A farm is a single FADN accountancy unit (`ID`), observed in one or more years, tagged with its NUTS0/1/2 region, TF14/TF8 type of farming, ESC6 economic size class, organic status, and a FADN sampling/extrapolation weight (`SYS02`) used to weight all downstream aggregate estimates.

### 6.2 Activities (crops)

FADN reports land use and output across ~58 standardised crop/land-use codes (e.g. `CWHTC` common wheat, `CMZ` grain maize, `CBRL` barley — full list in Annex C), each with area (ha), production, output value, yield and price. Not every FADN crop code maps to a GLOBIOM crop, and a few GLOBIOM crops (sugar cane `SugC`, sweet potato `SwPo`, millet `Mill`, groundnut `Gnut`) have no FADN counterpart and are therefore not estimated by this pipeline (see Annex C, `crops_FADN_to_GLOBIOM`).

The output value (`TO`) carried into cost allocation is **not** the raw value as originally reported by the farm: Step 4 (`04_impute.R`) reconciles each activity's reported `TO` against an independent `Area × Price × Yield` estimate (after outlier/imputation corrections to yield and price) into a rebalanced value, `To.est.new`, which is what Table I passes downstream as `TO`. This matters because `y(f,i)` in the HPD model (§8.1) is this rebalanced value, not the farm's originally-reported output.

### 6.3 Cost categories

FADN Table H reports roughly 40 elementary cost items (e.g. code `5010` "Electricity", `3020`/`3010` "Wages and social security"), which the pipeline groups into standardised cost categories (e.g. `IFERT_V`, `IPROT_V`, `ICNTR_V`, `LABOR_VALUE`, …; full mapping in Annex B). These categories are further split by `CONFIG$costs_groups` in `05_1_cost_allocation_prepare_data.R` into three groups:

- **`costs_crop_spec`** — directly attributable to the crop sector (seeds `ISED_V`, fertiliser `IFERT_V`, plant protection `IPROT_V`, other crop-specific costs `ICRPOTH_V`).
- **`costs_lvst_spec`** — directly attributable to the livestock sector (feed, veterinary, and other livestock-specific costs — 10 categories).
- **`costs_to_allocate`** — shared overheads that must be split between the crop and livestock sectors before further allocation: contract work (`ICNTR_V`), fuel and lubricants (`IFULS_V`), electricity (`IELE_V`), heating fuel (`IHFULS_V`), water (`IWATR_V`), and labour (`LABOR_VALUE`).

`CONFIG$costs_to_crops` further restricts each cost category to the crop activities it is plausibly relevant to (e.g. seed costs exclude permanent crops, which are not re-seeded annually; overhead categories exclude fallow land and unused grassland).

An artificial **`VALUE_ADDED`** category is added as the residual between a crop's total output value and the sum of its allocated costs, so that — by construction — the input-output coefficients for any activity sum to 1 (see §8.1). This residual absorbs capital, land and entrepreneurial returns not captured by the explicit cost categories, and also serves as a data-quality screen: farms with negative value added (allocated crop costs exceeding output) are excluded from the estimation entirely.

**Labour treatment** is a configurable policy choice (`CONFIG$labour_type`): `"paid_labor"` (default — only actually paid wages, from FADN Table H), `"opportunity_cost"` (paid + unpaid labour hours valued at an estimated market wage), or `"none"` (labour excluded from the allocation altogether). The wage rate used for the opportunity-cost option is estimated per farm from its own paid-wage rate where available, falling back through a NUTS1×TF14 → NUTS0×TF14 → NUTS0 → EU-wide median cascade when a farm's own rate is missing or degenerate (zero paid hours with positive wages paid, etc.).

---

## 7. Cost Allocation Problem

FADN gives, for each farm, a set of cost-category totals (e.g. "this farm spent €4,200 on fertiliser") and a set of per-crop output values (e.g. "this farm produced €3,000 of wheat and €5,000 of maize"), but **not** the split of that €4,200 fertiliser bill between wheat and maize. GLOBIOM needs exactly that split, aggregated to €/ha by crop, production system and region.

The pipeline solves this in two sequential allocation problems:

1. **Sector split** (crop vs. livestock) for the shared overhead cost categories (`costs_to_allocate`). Crop-specific and livestock-specific costs need no split — they are assigned 100% to their sector directly.
2. **Crop-level split** within the crop sector — for each remaining cost category, the farm's crop-sector total must be divided across the individual crop activities the farm grows. This cannot be resolved from farm-level accounting alone (there is no direct observation of "wheat's share of this farm's fertiliser bill"), so it is solved statistically, using information pooled across similar farms, via the Bayesian HPD model described in §8.

### 7.1 Sector split methodology ("MED" approach)

For each `YEAR × NUTS0 × ESC6 × cost_category` cell, the ratio of crop-sector to animal-sector cost is computed from the sampling-weighted sums of the shared cost categories across farms of each `TF3` sector orientation (`alloc = Crop sector / Animal sector`). This ratio is then applied to split each individual farm's shared cost:

- Farms with both crop and livestock activity: `value.crop = value × alloc / (1 + alloc)`, `value.lvst = value / (1 + alloc)`.
- Farms with only one sector: 100% of the shared cost goes to that sector.
- **Heating fuel** (`IHFULS_V`): assigned entirely to livestock if the farm has no under-glass crops (`CFLWUG`/`CVEGUG`).
- **Water** (`IWATR_V`): assigned entirely to livestock if the farm has no irrigated area.
- A documented cascade of fallback rules handles edge cases (missing ratio, infinite/zero ratio, zero output on one side), defaulting to a 50/50 split only as a last resort.

---

## 8. Methodological Approach

### 8.1 Model Specification

For each `(YEAR-period, NUTS0, NUTS2, TF14)` cell, let `f` index farms in that cell, `i` index crop activities, and `k` index cost categories (including the artificial `VALUE_ADDED` category). The model assumes a **Leontief (fixed-coefficient) technology in value terms**: farm `f`'s observed total spend on cost category `k` equals the sum, over its crop activities, of that activity's output value times a shared input-output coefficient, plus a farm-specific residual:

```text
c(f,k) = Σ_i  y(f,i) · β(k,i)  +  e(f,k)                         [defCost]
```

The coefficients `β(k,i)` are **not farm-specific** — they represent a common technology shared by all farms in the same region/type-of-farming/period cell, with the residual `e(f,k)` absorbing each farm's individual deviation from that shared technology.

An adding-up constraint ensures that, for every activity, the cost shares across **all** categories (including `VALUE_ADDED`) sum to one — i.e. `β(·,i)` is a full decomposition of a crop's unit output value:

```text
Σ_k  β(k,i) = 1     for every activity i                          [coeffSum]
```

Coefficients are constrained non-negative (they are interpreted as cost shares of output value).

### 8.2 Estimation and Allocation Procedure

Coefficients are estimated by minimising a **Bayesian / HPD (Highest Posterior Density) objective** — a penalised quadratic program combining a prior-adherence term and a data-fit term:

```text
zPrior = Σ_(k,i)  [ (β(k,i) − β0(k,i)) / (2·sd0(k,i) + ε) ]²

zFit   = Σ_(f,k)  w(f) · [ e(f,k) / (c(f,k) + ε) ]²

z      = zPrior + λ_fit · zFit                                      (λ_fit = 0.5)
```

- `β0(k,i)`, `sd0(k,i)` are **priors** — the regional/typological mean and standard deviation of the observed cost share (`cost / output value`) for that crop and cost category, estimated in `05_1_cost_allocation_prepare_data.R` (`THETA_PRIOR` / `THETA_SD`) as a sampling-weighted mean/variance over farms in the same `YEAR × NUTS0 × NUTS2 × TF14 × CROP × cost_category` cell, falling back to progressively broader cells (`NUTS0 × TF14` → `NUTS0` → year-agnostic `NUTS0`) when a cell has too few observations.
- `w(f)` is the farm's FADN sampling weight (`SYS02`).
- The residual is normalised by the observed cost itself, so `zFit` penalises *relative* (percentage) misfit rather than absolute euro misfit, preventing large farms from dominating the objective.
- `ε` is a small constant (`1e-9`) guarding against division by zero.

The model is solved independently for every `(YEAR-period, NUTS0, NUTS2, TF14)` combination present in the data — i.e. one QCP/NLP solve per region × farm-type × period — implemented as a `LOOP` in GAMS (`05_2_cost_allocation_hpd.gms`) with an NLP solver (CONOPT/IPOPT-class). Two year-periods are estimated: a single-year **"2020"** period, and a pooled multi-year **"2014-2020"** period used as a fallback where 2020-only data is too sparse (see §9).

### 8.3 Residual Adjustment and Consistency with Observed Costs

Because `β` is shared across all farms in a cell, applying it directly to an individual farm's output values will not, in general, reproduce that farm's own observed cost exactly — that discrepancy is precisely what the residual `e(f,k)` captures in estimation. A second, **deterministic** correction step is applied after solving, so that farm-level accounting is satisfied exactly:

```text
unit_cost(f,k,i)      = β(k,i) · y(f,i) / actlvl(f,i)

unit_cost_corr(f,k,i) = unit_cost(f,k,i) · c(f,k) / Σ_j [ actlvl(f,j) · unit_cost(f,k,j) ]
```

This rescales each farm's per-crop unit costs proportionally so that, summed across the farm's own activity levels, they reproduce its observed total cost `c(f,k)` exactly, while preserving the *relative* cross-crop cost pattern implied by the estimated `β`. The correction is applied to every cost category except the artificial `VALUE_ADDED` residual.

Every solved cell records diagnostics (`modelStat`, `solveStat`, `zPrior`, `zFit`, and a derived `okSolve` flag requiring `solveStat = 1` and `modelStat ∈ {1, 2}`, i.e. GAMS-reported optimal or locally-optimal completion) alongside the farm-level results, so downstream steps can filter out non-converged cells.

---

## 9. Implementation Workflow

```text
01_import_fadn_data.R  →  02_convert_to_tables.R  →  03_outliers.R  →  04_impute.R
        │
        ▼
05_1_cost_allocation_prepare_data.R   (sector split, priors, builds hpd_input_data.gdx)
        │
        ▼
05_2_cost_allocation_hpd.gms          (Bayesian HPD estimation, one solve per NUTS0×NUTS2×TF14×period,
        │                              parallelised across NUTS0×period by 05_2_cost_allocation_runner.bat)
        ▼
05_3_collect_results_and_compute_globiom_costs.R   (aggregation, GLOBIOM mapping, plausibility corrections)
        │
        ▼
05_4_cost_allocation_validation.R     (external validation, maps)
```

`run_all.bat` automates the full chain, steps 1 through 5.4 (configurable via `RUN_STEPS`; all of 5.1–5.4 run together under step `5`). Step 5.2 is parallelised across `NUTS0 × YEAR-period` (≈ 27 countries × 2 periods) by `05_2_cost_allocation_runner.bat`, which generates one GAMS command line per pair and dispatches them through `tools/run_in_parallel.bat`, capped at `CPU_COUNT − 1` concurrent workers via a lock-file mechanism; each individual GAMS run internally loops over all `NUTS2 × TF14` cells for its assigned country/period.

`05_3_collect_results_and_compute_globiom_costs.R` performs the following, in order:

1. **Load & filter**: reads all `results.<NUTS0>.<YEAR>.gdx` files, keeps only successfully solved farms (`okSolve`), restricts to TF14 ∈ {15, 16} (specialist arable farm types — Specialist COP and Specialist other fieldcrops, `CONFIG$TF14_to_keep`) with at most 5 distinct crop activities (a plausibility filter against implausibly diversified farms), and excludes the `VALUE_ADDED` category from the cost results proper. An "all costs" pseudo-category (sum of all cost categories) is added for each farm × crop.
2. **Quantile estimates** (`COST_ESTIMATES`): computes the 25th/50th/75th percentile (`CONFIG$maps_globiomT_to_fadnQ`) of farm-level unit costs across the cross-section of farms, at NUTS0/NUTS1/NUTS2/EU resolution, by TF14 (and pooled "all TFs"), separately for each cost category and for "all costs" — mapping these quantiles onto GLOBIOM's LI (q25) / HI (q50) / IR (q75) production-system labels.
3. **Projection into the GLOBIOM grid** (`GLOBIOM_COSTS_2020`): matches FADN NUTS2/crop quantiles to GLOBIOM's `(GLOBIOM_NUTS_ID, GLOBIOM_Species)` cells via the mapping tables in `FADN_GLOBIOM_mappings.xlsx`, with a fallback cascade (NUTS2/2020 → NUTS2/2014-2020 → NUTS0/2014-2020 → EU/2020) where finer-resolution data is unavailable. SS is derived from LI via a fixed ratio (`CONFIG$croptech_ratios$SS_LI`), and IR/HI/LI are cross-filled from one another via fixed ratios (`HI_IR`, `LI_HI`) where directly missing. A final adjustment corrects cases where the cross-technology cost ordering is inconsistent with the underlying output-value ordering.
4. **Extension to 2000/2010** (`GLOBIOM_COSTS`): the 2020 cost estimate is scaled by a GLOBIOM output-value index (`GLOBIOM_OUTVAL` at year *t* ÷ at year 2020), under the assumption that 2020 FADN-estimated cost *shares* are representative of the whole 2000–2020 window and that costs move with the region/crop's output-value trend.
5. **Plausibility corrections**, applied in sequence:
   - **`GLOBIOM_COSTS_SHIFTED_1`** — enforces SS ≤ LI ≤ HI ≤ IR total cost/ha ordering per cell, correcting violations via the fixed CROPTECH ratios.
   - **`GLOBIOM_COSTS_SHIFTED_2`** — caps aggregate cost/ha (summed across production systems, area-weighted) below 95% of aggregate output value/ha, where it would otherwise exceed it.
   - **`GLOBIOM_COSTS_SHIFTED_3`** — caps individual NUTS2 estimates that exceed `CONFIG$max_ratio_across_eu` (default 5×) times the EU-wide median for that crop/production-system/year.
6. **Category breakdown** (`GLOBIOM_COSTS_FINAL`): the validated total from step 5 is broken back down into individual cost categories by computing each category's share of the total from its own regional quantile estimate (via a similar NUTS2/2020 → NUTS0/2014-2020 → EU/2020 cascade), then rescaling those shares onto the validated total — so categories sum to the validated total *by construction*.

`05_4_cost_allocation_validation.R` reads the resulting `GLOBIOM_COSTS.RDS` and benchmarks it against an independent validation dataset (§11).

---

## 10. Description of Outputs

All outputs are written under `database/05_cost_allocation/`:

| File | Produced by | Content |
|---|---|---|
| `hpd/hpd_input_data.gdx` | 05_1 | HPD model inputs (sets & parameters: `y`, `c`, `beta0`, `sd0`, `w`, `actlvl`, and their domain sets) |
| `hpd/results.<NUTS0>.<YEAR>.gdx` | 05_2 | Per-country, per-period GAMS solve results (`report_cell`, `report_farm`) |
| `hpd/run_commands.txt` | 05_2 runner | Generated list of parallel GAMS invocations |
| `TABLE_AB.RDS`, `TABLE_H.RDS`, `TABLE_SE.RDS`, `TABLE_I.RDS`, `TABLE_C/D/M.RDS` | 05_1 | Carried-forward / period-aggregated FADN tables |
| `COST_RESULTS.RDS` | 05_3 | Filtered farm-level unit costs by crop and cost category |
| `COST_ESTIMATES.RDS` | 05_3 | NUTS0/1/2/EU quantile aggregates (LI/HI/IR) by cost category and crop |
| **`GLOBIOM_COSTS.RDS`** | 05_3 | **Final deliverable**: cost/ha by YEAR (2000/2010/2020) × `GLOBIOM_NUTS_ID` × `GLOBIOM_Species` × `CROPTECH` (SS/LI/HI/IR) × cost category (incl. an `"all costs"` total row), with `share` and `source` provenance columns |
| `_report.xlsx`, `_collected_results.xlsx` | 05_1, 05_3 | Diagnostic workbooks (see Annex E) |
| `_validation_report.xlsx` | 05_4 | External validation metrics and comparison tables |
| `validation_maps/*.png` | 05_4 | NUTS2 choropleth maps flagging outlier regions |

---

## 11. Validation and Quality Checks

**Internal consistency checks** (05_3), reported as pass/fail counts plus offending-cell listings in `_collected_results.xlsx`:

- SS ≤ LI ≤ HI ≤ IR cost ordering, before and after correction.
- Output-value ordering across production systems (a prerequisite check, independent of cost).
- Cost/ha vs. output-value/ha (cell-level and aggregate-level).
- EU-wide range check (NUTS2 vs. EU median ratio) before and after capping.
- Sum-of-individual-categories vs. validated total, per cell (should match by construction after the final rescaling step).

**External validation** (05_4) compares `GLOBIOM_COSTS.RDS` against an independent benchmark dataset (`validation_data_v2.xlsx`), matched through configurable crosswalks (`CONFIG$costs_map`, `years_map`, `nuts_map`, `activity_map`). Metrics computed per cost category: Mean Error, Mean Absolute Error, RMSE, MAPE, normalised RMSE (vs. mean and vs. range), correlation, and R². The script also compares the estimated LI/HI/IR interquartile range against the benchmark's own quantile range, and flags NUTS2 regions whose estimate deviates from the benchmark by more than a factor of two.

**Visual spot-checking**: NUTS2 choropleth maps (one per crop, faceted by cost category; one map faceted by crop using the "all costs" total) classify each region's value relative to the **median of its own facet** into five bands (< 0.2×, 0.2–0.5×, 0.5–2× ["normal"], 2–5×, > 5× the facet median), using a diverging colour scale so extreme regions are immediately visible; each facet's median (€/ha) is printed in its panel title for reference.

**GAMS-side diagnostics**: `modelStat`, `solveStat`, `okSolve`, and the `zPrior`/`zFit` objective decomposition are recorded per solved cell, allowing identification of non-converged or poorly-fit `NUTS0 × NUTS2 × TF14 × YEAR-period` cells.

---

## 12. Interpretation of Results

The delivered unit costs are **modelled, not directly observed** — FADN does not record per-crop costs, so the values in `GLOBIOM_COSTS.RDS` represent the Bayesian-optimal allocation of each farm's observed total cost, consistent with regional/typological average cost-share patterns (the priors) and constrained to reproduce farm-level accounting exactly (§8.3).

- **HI** corresponds to the median (q50) of the cross-farm distribution of estimated unit costs in a cell — a "typical farm" reference.
- **LI** and **IR** correspond to the 25th and 75th percentiles of that same empirical distribution. These are **not** independently modelled low-/high-input technology scenarios; they are a data-driven proxy for GLOBIOM's production-system spread, under the assumption that the observed cross-farm cost dispersion reflects real intensity differences.
- **SS** is not estimated from data at all — FADN's commercial-farm sample structurally under-represents subsistence farming — and is instead derived from LI via a fixed discount ratio (`CONFIG$croptech_ratios$SS_LI`, default 0.25).
- **2000 and 2010** values are **not** independently re-estimated from historical FADN data (which does not extend that far back in this pipeline's configured import window). They are the 2020 estimate scaled by GLOBIOM's own output-value trend for that crop/region, so they inherit whatever price and yield assumptions are embedded in the GLOBIOM baseline series, and will not capture any genuine shift in cost-allocation patterns that occurred over 2000–2020.

---

## 13. Limitations and Assumptions

- **Sample coverage.** FADN only surveys commercial farms above a national economic-size threshold; subsistence and very small farms are structurally under-represented, which is why the SS production system is derived by a fixed ratio rather than estimated.
- **Regional correspondence.** FADN NUTS2 codes and GLOBIOM regions are matched via static crosswalk tables (`external_data/FADN_GLOBIOM_mappings.xlsx`) that may not perfectly align administrative and modelling geographies.
- **Crop coverage.** Several GLOBIOM crops (sugar cane, sweet potato, millet, groundnut) have no FADN counterpart and are not produced by this pipeline.
- **Farm-type restriction.** Only TF14 15/16 (specialist arable) farms feed the GLOBIOM cost estimates in step 05_3, and farms with more than 5 distinct crop activities are excluded as an implausibility filter — both choices narrow the effective sample and could exclude legitimately diversified farms.
- **Labour cost policy.** The choice between paid-labour-only, opportunity-cost, or no labour cost is a modelling decision (`CONFIG$labour_type`) that materially changes cost totals, and is not itself empirically validated.
- **Prior shrinkage.** The Bayesian priors and their geographic fallback cascade mean sparsely sampled NUTS2/TF14/crop cells effectively "borrow strength" from broader regions, which can mask genuine local variation.
- **Historical projection is a scaling assumption, not a re-estimation** (see §12).
- **Rule-based corrections.** The ordering, output-value-cap, and EU-range-cap corrections in 05_3 use fixed, calibration-chosen parameters (`max_ratio_across_eu = 5`, the `croptech_ratios`) rather than statistically fitted values.
- **Solver behaviour.** The HPD objective is a smooth but non-convex normalised-residual quadratic program; convergence to a local rather than global optimum is possible, mitigated by initialising `beta` at the prior mean.

---

## 14. Reproducibility and Delivered Files

The full pipeline is reproducible end-to-end from a single `run_all.bat` invocation (steps 1 through 5.4), given:

- `database/config.ini`, generated once by `install.bat` (paths, R/GAMS executables).
- The IIASA-provided `external_data/` folder (dictionaries, GLOBIOM mapping tables, GLOBIOM price/area/production data, validation dataset) — not stored in git.

Code is version-controlled in the `code/` git repository; `database/` (generated) and `external_data/` (provided) are excluded from git per the repository layout in `CLAUDE.md`. No randomised elements were identified in the pipeline; given identical inputs and solver, GAMS NLP solves are deterministic modulo solver-path dependence for the non-convex objective.

---

## 15. Conclusions

This pipeline turns EU FADN farm-level accountancy micro-data into a GLOBIOM-ready panel of production costs by crop, production system, region and benchmark year. It does so through a Bayesian input-output allocation model that respects farm-level accounting identities exactly while borrowing statistical strength from regional and farm-type peer groups, followed by a transparent, auditable, rule-based post-processing layer that guarantees cross-technology and cross-region plausibility. Both internal consistency and external benchmark validation are built into the pipeline, with diagnostic workbooks and choropleth maps to support quality review at every stage.

---

## Annexes

### Annex A — Variable Dictionary

| Variable | Table / Source | Description |
|---|---|---|
| `ID` | Table A+B | FADN farm identifier |
| `YEAR` | all | Calendar year, or an aggregated period label (`"2020"`, `"2014-2020"`) |
| `NUTS0` / `NUTS1` / `NUTS2` | Table A+B | Farm's administrative region |
| `TF14` / `TF8` / `TF3.text` | Table A+B, `dictionary.xlsx::TF14` | Type-of-farming classification (14-class, 8-class, crop/animal/mixed) |
| `SIZ6` / `SIZC` (→ `ESC6.text`) | Table A+B, `dictionary.xlsx::ESC` | Economic size class (14-class raw, 6-class aggregated) |
| `ORGANIC` | Table A+B, `dictionary.xlsx::ORGANIC_2014` | Conventional / organic / mixed / converting |
| `SYS02` | Table A+B | FADN sampling / extrapolation weight |
| `SE011` | Table SE | Total labour input (hours) |
| `SE016` | Table SE | Unpaid labour input (hours) |
| `SE021` | Table SE | Paid labour input (hours) |
| `SE025` | Table SE | Total Utilised Agricultural Area, `uaa` (ha) |
| `SE080` | Table SE | Livestock units, `lsu` |
| `SE135` | Table SE | Total crop-sector output, `TO.crop` (€) |
| `SE206` | Table SE | Total livestock-sector output, `TO.lvst` (€) |
| `SE370` | Table SE | Wages paid (€) |
| `CROP` | Table I | FADN crop/activity code (see Annex C) |
| `A` | Table I | Activity area (ha) |
| `TO` | Table I | Activity output value (€) |
| `YIELD`, `PRICE` | Table I | Activity yield and price |
| `IRA` | Table I | Irrigated area (ha) |
| `cost_category` / `value` | Table H | Elementary FADN cost item and its value (see Annex B) |
| `GLOBIOM_NUTS_ID` | `FADN_GLOBIOM_mappings.xlsx` | GLOBIOM region code (≈ NUTS2) |
| `GLOBIOM_Species` | `FADN_GLOBIOM_mappings.xlsx` | GLOBIOM crop code |
| `CROPTECH` | 05_3 output | GLOBIOM production system: `SS`, `LI`, `HI`, `IR` |
| `cost_ha` | 05_3 output | Estimated cost per hectare (€/ha) |
| `share` | 05_3 output | Cost category's share of the total cost/ha in its cell |
| `source` | 05_3 output | Provenance tag for the value (e.g. `"NUTS2/2020"`, `"EU/2020+eu_range_corr"`) |

### Annex B — Cost Category Mapping

Elementary FADN cost items (from `dictionary.xlsx::INPUT` / `TABLE_H`) are grouped into standardised cost categories (`common.name`) by FADN cost group (`SC` = specific crop, `SL` = specific livestock, `OS` = other specific/gainful activity, `LM` = labour & machinery, `FO` = farm overheads):

| Cost category | Group | Description | Allocation treatment |
|---|---|---|---|
| `ISED_V` | SC | Seeds and seedlings (purchased + farm-produced) | crop-specific |
| `IFERT_V` | SC | Fertilisers and soil improvers | crop-specific |
| `IPROT_V` | SC | Crop protection products | crop-specific |
| `ICRPOTH_V` | SC | Other specific crop costs | crop-specific |
| `ICNTR_V` | LM | Contract work and machinery hire | shared — sector split, then crop-level HPD allocation |
| `IFULS_V` | LM | Motor fuels and lubricants | shared |
| `IELE_V` | FO | Electricity | shared |
| `IHFULS_V` | FO | Heating fuels | shared (→ livestock if no under-glass crops) |
| `IWATR_V` | FO | Water | shared (→ livestock if no irrigated area) |
| `LABOR_VALUE` | (derived) | Labour cost (paid-only, opportunity-cost, or excluded — `CONFIG$labour_type`) | shared |
| `ILOTH_VET_V`, `ILVOTH_V`, `IVET_V`, `IPLTRFEDFPR_V`, `IPIGFEDFPR_V`, `ILVFEDFPR_V`, `IPLTRFEDPUR_V`, `IPIGFEDPUR_V`, `IGRFEDCRSPUR_V`, `IGRFEDCNCTRPUR_V` | SL | Feed, veterinary and other livestock-specific costs | livestock-specific (100% to livestock sector) |
| `VALUE_ADDED` | (artificial) | Output value minus sum of allocated crop costs | residual category, closes the `Σ_k β(k,i) = 1` identity |

The full elementary-item-to-category crosswalk (40 raw FADN cost codes) is maintained in `external_data/dictionary.xlsx`, sheet `INPUT` / `TABLE_H`.

### Annex C — Crop / Activity Mapping

FADN's ~58 standardised crop/land-use codes (`external_data/dictionary.xlsx`, sheet `CROPS`) are grouped into categories (CEREAL, INDUSTRIAL, PULSES, PERMANENT, FEEDS & GRASSLAND, VEGETABLE AND FLOWERS, FALLOW, OTHER). A subset maps to GLOBIOM's crop classification via `external_data/FADN_GLOBIOM_mappings.xlsx`, sheet `crops_FADN_to_GLOBIOM`:

| GLOBIOM_Species | FADN_crop | | GLOBIOM_Species | FADN_crop |
|---|---|---|---|---|
| Barl | `CBRL` | | Rice | `CRICE` |
| BeaD | `CLEG`, `CPEA` | | Sunf | `CSNFL` |
| ChkP | `CLNTL` | | Whea | `CWHTC` |
| Corn | `CMZ` | | Cott | `CCOTN` |
| Pota | `CPOT` | | Srgh | `CCEROTH` |
| Rape | `CRAPE` | | Soya | `CSOYA` |
| **SugC, SwPo, Mill, Gnut** | *no FADN mapping* | | | |

Regional correspondence uses `FADN_GLOBIOM_mappings.xlsx`, sheets `nuts2_FADN_to_GLOBIOM` / `nuts2_GLOBIOM_to_FADN` (NUTS2 ↔ `GLOBIOM_NUTS_ID`, largely 1:1 by code) and `nuts0_FADN_to_GLOBIOM` / `nuts0_GLOBIOM_to_FADN` (country ↔ GLOBIOM region name, e.g. `AT` ↔ `AustriaReg`).

### Annex D — Mathematical Notation

**Sets**
- `f` — farms in the current `(NUTS0, NUTS2, TF14, YEAR-period)` cell (`rf ⊆ f`)
- `i, j` — production activities (crops), `j` an alias of `i`
- `k` — input/cost categories, including the artificial `VALUE_ADDED`

**Data (parameters)**
- `y(f,i)` — output value of activity `i` on farm `f`
- `c(f,k)` — observed farm-level cost for category `k`
- `β0(k,i)`, `sd0(k,i)` — prior mean and standard deviation of the input-output coefficient, by `(NUTS2, TF14, YEAR)` cell
- `w(f)` — farm sampling weight
- `actlvl(f,i)` — observed activity level (ha) for activity `i`
- `λ_fit = 0.5` — relative weight on the data-fit term
- `ε = 10⁻⁹` — safety constant

**Decision variables**
- `β(k,i) ≥ 0` — estimated input-output coefficient
- `e(f,k)` — equation residual

**Equations**

$$c(f,k) = \sum_i y(f,i)\,\beta(k,i) + e(f,k) \qquad \forall f \in rf,\; k : c(f,k) \neq 0$$

$$\sum_k \beta(k,i) = 1 \qquad \forall i$$

$$z_{Prior} = \sum_{k,i} \left( \frac{\beta(k,i) - \beta_0(k,i)}{2\,sd_0(k,i) + \varepsilon} \right)^{2}$$

$$z_{Fit} = \sum_{f \in rf,\,k} w(f) \left( \frac{e(f,k)}{c(f,k) + \varepsilon} \right)^{2}$$

$$z = z_{Prior} + \lambda_{fit}\, z_{Fit} \qquad \text{minimise } z \text{ (NLP)}$$

**Post-estimation correction**

$$\text{unit\_cost}(f,k,i) = \frac{\beta(k,i)\, y(f,i)}{\text{actlvl}(f,i)}$$

$$\text{unit\_cost\_corr}(f,k,i) = \text{unit\_cost}(f,k,i) \cdot \frac{c(f,k)}{\sum_j \text{actlvl}(f,j)\, \text{unit\_cost}(f,k,j)}$$

The model is re-solved independently for every `(YEAR-period, NUTS0, NUTS2, TF14)` combination present in the data.

### Annex E — Diagnostic Tables

Excel diagnostic workbooks produced along the pipeline (sheet names as they appear in the workbooks):

- **`_report.xlsx`** (05_1): `CROP LVST ALLOCATION table` (crop/animal cost ratios by NUTS0×ESC6×cost), `CROP LVST ALLOCATION bench` (MED-allocated cost/unit vs. a direct single-sector benchmark, by quantile and median).
- **`_collected_results.xlsx`** (05_3): `COST_RESULTS` (distribution of cost/ha by crop), `FADN_OUTVAL`, `GLOBIOM_OUTVAL` (GLOBIOM vs. FADN output value comparison), `GLOBIOM_COSTS_2020`, `GLOBIOM_COSTS`, `GLOBIOM_COSTS_SHIFTED_1` (ordering checks), `GLOBIOM_COSTS_SHIFTED_2` (output-value cap checks), `GLOBIOM_COSTS_SHIFTED_3` (EU-range cap checks), `GLOBIOM_COSTS_FINAL` (category-share checks).
- **`_validation_report.xlsx`** (05_4): `VALIDATION_DATA` (matched benchmark records), `VALIDATION metrics` (ME/MAE/RMSE/MAPE/NRMSE/correlation/R² by cost category), `VALIDATION results NUTS0` (estimate vs. benchmark ranges).
- **`validation_maps/*.png`** (05_4): NUTS2 choropleth maps, classed by ratio to facet median (see §11).

### Annex F — File Inventory

| Script | Reads | Writes | Key outputs |
|---|---|---|---|
| `01_import_fadn_data.R` | Raw FADN CSVs matching `fadn_import_regex` in `fadn_raw_csv_dir` (one per country-year) | `01_fadn_rds/` | One RDS per input CSV, `_report.xlsx` |
| `02_convert_to_tables.R` | `01_fadn_rds/*.rds` (hardcoded, not a CONFIG key); `external_data/raw_data_codes.inc.2020.R` (sourced); `external_data/dictionary.xlsx` sheet `CROPS` | `02_convert_to_tables/` | `TABLE_AB.RDS`, `TABLE_C.RDS`, `TABLE_D.RDS`, `TABLE_H.RDS`, `TABLE_I.RDS`, `TABLE_M.RDS`, `TABLE_SE.RDS`, `_report.xlsx` |
| `03_outliers.R` | `02_convert_to_tables/TABLE_AB.RDS`, `TABLE_I.RDS`, `TABLE_H.RDS` (re-filters `TABLE_C/D/SE/M.RDS` at save time) | `03_outliers/` | `TABLE_I.RDS` (YIELD/PRICE outliers set to `NA`); `TABLE_AB/C/D/SE/H/M.RDS` filtered to non-outlier farm-years; `_report.xlsx` |
| `04_impute.R` | `03_outliers/TABLE_AB.RDS`, `TABLE_I.RDS`; `external_data/capri_data/capreg2016/Capreg_tseries/*.gdx`; `external_data/IFMCAP_CAPRI_mappings.xlsx` sheet `NUTS0`; requires a GAMS install (`gams_executable`) for `gdxrrw::igdx()` | `04_impute/` | `TABLE_I.RDS` (imputed/rebalanced); `TABLE_AB/C/D/SE/H/M.RDS` (unchanged copies); `_report.xlsx` |
| `05_1_cost_allocation_prepare_data.R` | `04_impute/` | `05_cost_allocation/` + `05_cost_allocation/hpd/` | `hpd_input_data.gdx`, carried-forward FADN tables, `_report.xlsx` |
| `05_2_cost_allocation_hpd.gms` (via `05_2_cost_allocation_runner.bat`) | `05_cost_allocation/hpd/hpd_input_data.gdx` | `05_cost_allocation/hpd/` | `results.<NUTS0>.<YEAR>.gdx` |
| `05_3_collect_results_and_compute_globiom_costs.R` | `05_cost_allocation/hpd/*.gdx` | `05_cost_allocation/` | `COST_RESULTS.RDS`, `COST_ESTIMATES.RDS`, **`GLOBIOM_COSTS.RDS`**, `_collected_results.xlsx` |
| `05_4_cost_allocation_validation.R` | `05_cost_allocation/GLOBIOM_COSTS.RDS` | `05_cost_allocation/` | `_validation_report.xlsx`, `05_cost_allocation/validation_maps/*.png` |
| `06_irrigation.R` | *(not implemented — absent from the repository and its full git history; mentioned only as a planned step in `CLAUDE.md`, presumably to consume `04_impute/TABLE_I.RDS`'s `IRA` column and external irrigated-area references)* | — | — |

Configuration precedence for every script (highest to lowest): environment variables → command-line arguments → `database/config.ini` (generated by `install.bat`) → the script's own `CONFIG` list defaults.

### Annex G — How the Scripts Are Organized, Configured, and Run

#### G.1 Script organization ("R Flow" convention)

Every R script in the repository (`01_import_fadn_data.R` through `05_4_cost_allocation_validation.R`) follows the same internal structure, so that once you know one script you can navigate any of them:

- **Task-based blocks.** Each logical step is delimited by an RStudio section marker, `## Task Name ----`, which also makes the script navigable via RStudio's outline/section-folding sidebar.
- **ALL-CAPS deliverables.** Each block produces one main output object, named in ALL CAPS (e.g. `TABLE_AB`, `COST_RESULTS`, `GLOBIOM_COSTS_FINAL`). These are the variables that matter; everything else inside a block is disposable working data.
- **`tmp1`, `tmp2`, … scratch variables.** Intermediate steps within a block use numbered temporary variables, which are overwritten freely and not meant to be inspected after the block finishes — only the final ALL-CAPS object is.
- **Fixed script skeleton**, in order: header (purpose/author) → Setup (libraries, the `CONFIG` list) → directory creation → Load data blocks → Processing blocks → Deliverables (Excel/GDX/CSV/RDS saves) → a closing `METADATA` block recording the run date, script name, and the `CONFIG` used.
- **Accumulator lists.** Diagnostic tables, GDX symbols, and plots are pushed into `EXCEL.list`, `GDX.list`, and `PLOT.list` as the script runs, and written to disk once, at the very end — so a script can be read top-to-bottom to see everything it will eventually report, without needing to trace multiple scattered write calls.

This consistency means that, to understand *what a script actually does*, you can skip straight to its ALL-CAPS objects and read the block that produces each one, rather than reading line by line.

#### G.2 The `CONFIG` list

At the top of every script (in the "Setup" block) there is a single `CONFIG` list that holds **every parameter that controls that script's behaviour** — folder locations, thresholds, ratios, year definitions, mapping tables, policy switches, and so on. This is deliberate: **if you want to change how a script behaves, `CONFIG` is the first and usually only place to look**, before touching any processing logic further down. Examples already referenced throughout this note: `CONFIG$labour_type`, `CONFIG$costs_groups`, `CONFIG$croptech_ratios`, `CONFIG$max_ratio_across_eu`, `CONFIG$maps_globiomT_to_fadnQ`, `CONFIG$bivariate_sd_max`, `CONFIG$iqr_coeff`.

`CONFIG` values are resolved through a four-tier precedence, highest to lowest:

1. **Environment variables** (e.g. `IIASA_FADN_DATABASE_DIR`) — for machine-level settings that rarely change.
2. **Command-line arguments** (e.g. `Rscript 04_impute.R load_folder="03_outliers"`) — for overriding a specific run.
3. **`database/config.ini`** — generated once by `install.bat`, holding installation-wide paths (`database_dir`, `external_data_dir`, `gams_executable`, …).
4. **The script's own `CONFIG` list defaults** — the fallback values hard-coded in the script itself.

A `CONFIG` entry can also reference another `CONFIG` entry using `%element_name%` placeholders (e.g. `validation_path = "%external_data_dir%/validation_data_v2.xlsx"`), resolved after all four tiers have been merged — so a single change to `external_data_dir` propagates to every path built from it.

#### G.3 The `external_data/` folder

`external_data/` holds everything the pipeline **consumes but never produces** — reference and lookup data that is exogenous to the pipeline itself, supplied once (by IIASA) rather than generated by any script. Per the repository layout, it lives alongside `code/` and `database/` (`E:\iiasa_fadn\external_data`) and, unlike `database/`, its contents are curated by hand rather than regenerated on every run — so it is **not** cleared or rewritten by re-running the pipeline. It is also excluded from git, since it is large, externally provided, and not something the codebase itself owns.

Contents referenced throughout this note include: `dictionary.xlsx` (FADN code dictionaries — TF14, ESC, TABLE_H, CROPS, INPUT, ORGANIC, …), `FADN_GLOBIOM_mappings.xlsx` (crop, NUTS2 and NUTS0 crosswalks between FADN and GLOBIOM nomenclature), `IFMCAP_CAPRI_mappings.xlsx` and the CAPRI GDX series (used for grassland yield imputation in Step 4), `raw_data_codes.inc.2020.R` (raw FADN column/code definitions used in Step 2), GLOBIOM's own area/production/price reference data (used in Step 5.3 to build `GLOBIOM_OUTVAL`), the `gis/` NUTS boundary shapefiles (used for the validation choropleth maps), and `validation_data_v2.xlsx` (the independent benchmark used in Step 5.4). Every script accesses this folder exclusively through `CONFIG$external_data_dir` — never a hard-coded path — so relocating it only requires updating `config.ini`.

#### G.4 Running the scripts

Each script can be run in two ways:

- **Externally, via `Rscript`** — either directly from a terminal (`Rscript 03_outliers.R database_dir="E:\iiasa_fadn\database" load_folder="02_convert_to_tables" save_folder="03_outliers"`), or orchestrated through a batch file such as `run_all.bat` (which chains steps 1–5.2) or `05_2_cost_allocation_runner.bat` (which fans step 5.2 out across NUTS0×period). This is the right mode for unattended, end-to-end, or parallelised production runs, and is how command-line arguments (tier 2 of `CONFIG` precedence, §G.2) come into play.
- **Interactively, from within an R session (e.g. RStudio)** — opening the script and running it block by block. **This is the recommended way to debug or develop a script**: because of the task-based block structure (§G.1), you can execute one `## Task Name ----` section at a time and inspect the resulting ALL-CAPS object (or any `tmpN` scratch variable) directly in the environment, rather than re-running the whole script to see the effect of a change. Note that `commandArgs()` returns nothing in an interactive session, so tier 2 of the `CONFIG` precedence is effectively skipped — set `CONFIG$database_dir` (and any other override) directly at the top of the script, or rely on `database/config.ini`, before stepping through the rest.

### Annex H — Installation

The best practice to install on Windows is the following:

**A. Create an `E:` drive**, using the following instructions:

1. Create a `.reg` file. Open Notepad and write:

   ```text
   Windows Registry Editor Version 5.00

   [HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\DOS Devices]
   "E:"="\\??\\C:\\Path\\To\\Your\\Folder"
   ```

2. Apply the registry file:
   - Right-click the `.reg` file and select **Merge**.
   - If prompted by **User Account Control (UAC)**, click **Yes**.
   - Click **OK** after merging successfully.
   - **Restart your computer** to apply the changes.

**B.** Create the folder `E:\iiasa_fadn` and, inside it, the folders `code`, `database`, `external_data`.

**C.** Clone the GitHub repository `https://github.com/dkremmydas/iiasa_fadn` into `code`.

**D.** Copy `external_data` (it must be provided by IIASA) into `E:\iiasa_fadn\external_data` — see Annex G.3 for what this folder contains.

**E.** Run `E:\iiasa_fadn\code\install.bat` to set up the required paths and the R environment. This generates `database\config.ini` (see Annex G.2) and ensures all necessary R packages are installed and configured correctly.
