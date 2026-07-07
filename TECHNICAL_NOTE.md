# Technical Note: A FADN-Based Cost Allocation Module for GLOBIOM

**Author:** Dimitrios Kremmydas
**Repository:** `https://github.com/dkremmydas/iiasa_fadn`

---

## Contents

1. [Abstract](#1-abstract)
2. [Background, Objective, and Scope](#2-background-objective-and-scope)
3. [Data Sources and Empirical Coverage](#3-data-sources-and-empirical-coverage)
4. [Data Preparation and Processing Protocol](#4-data-preparation-and-processing-protocol)
5. [Cost-Allocation Framework](#5-cost-allocation-framework)
6. [Computational Workflow and Implementation](#6-computational-workflow-and-implementation)
7. [Outputs](#7-outputs)
8. [Validation and Quality-Assurance Procedures](#8-validation-and-quality-assurance-procedures)
9. [Assumptions and Limitations](#9-assumptions-and-limitations)
10. [Annexes](#annexes)

## 1. Abstract

This technical note documents a reproducible R/GAMS workflow for deriving per-hectare crop production costs for the GLOBIOM model from EU Farm Accountancy Data Network (FADN) farm-level accounts. The central empirical challenge is that FADN records costs at farm level, whereas GLOBIOM requires unit costs (€/ha) disaggregated by **crop**, **production system** (subsistence SS, low-input LI, high-input HI, irrigated IR), and **NUTS2 region**.

The module addresses this measurement gap through a two-stage procedure:

1. A **Bayesian Highest Posterior Density (HPD) input-output allocation model**, implemented in GAMS, estimates farm-level unit costs by crop and cost category. The model assumes a Leontief fixed-coefficient technology, regularises input-output coefficients toward regional and farm-type priors, and applies a deterministic accounting correction so that the allocated costs reproduce each farm's observed cost totals exactly.
2. A deterministic **R post-processing module** aggregates farm-level estimates to NUTS2 and EU quantiles, maps them to the GLOBIOM crop/region/production-system classification, imposes cross-technology and cross-region plausibility constraints, projects 2020 estimates to 2000 and 2010 using GLOBIOM output-value trends, and reconstructs the final cost-category breakdown.

The final deliverable, `GLOBIOM_COSTS.RDS`, is validated internally through accounting-consistency and plausibility checks and externally against an independent benchmark dataset. Choropleth maps are also produced to identify potentially anomalous NUTS2-level estimates.

**Keywords:** FADN; GLOBIOM; cost allocation; Bayesian HPD; agricultural production costs; input-output coefficients; NUTS2; R/GAMS pipeline.

---

## 2. Background, Objective, and Scope

The GLOBIOM model requires production-cost inputs at a resolution that is not directly available from a single empirical source: **€/ha by crop, production system, NUTS2 region, and benchmark year (2000, 2010, and 2020)**. FADN provides one of the most detailed sources of EU farm-level accounting information, but it has two important limitations for this application:

- **Costs are reported at farm level rather than at activity level.**
- **The FADN nomenclature differs from the crop, region, and production-system classification used in GLOBIOM.**

The objective of this module is therefore to allocate FADN farm-level cost totals statistically to individual crop activities, aggregate the resulting estimates into the GLOBIOM crop/region/production-system grid, and extend the estimates across the three GLOBIOM benchmark years. The output is a validated and reproducible cost dataset suitable for use as an input to GLOBIOM.

This note describes the implementation in the [GitHub](https://github.com/dkremmydas/iiasa_fadn) repository, including raw FADN import, table construction, outlier treatment, imputation, optimisation-based cost allocation, mapping to GLOBIOM nomenclature, and validation.

---

## 3. Data Sources and Empirical Coverage

FADN is a panel of commercial farm accounts collected annually across EU Member States under the RICC/1680 reporting nomenclature.

The raw dataset is provided as one CSV file per country and year for 2014–2020. Because the 2000 and 2010 GLOBIOM benchmark years fall outside this empirical window, the pipeline does not estimate those years directly from FADN. Instead, it derives them from the 2020 estimate using GLOBIOM output-value indices, as described in Sections 6 and 9.

The original FADN CSV data are transformed into the following analytical tables, which are used throughout the pipeline:

- **Table A+B** — farm identification / structure
- **Table C** — labor
- **Table D** — assets
- **Table H** — cost-category breakdown
- **Table I** — crop-level area / production / output
- **Table M** — subsidies
- **Table SE** — farm economic results

See Annex C for the full list of columns and codes.

---

## 4. Data Preparation and Processing Protocol

The raw FADN CSV files are processed through four preparatory stages before cost allocation:

| Step | Script | Function in the pipeline |
|---|---|---|
| 1 | `01_import_fadn_data.R` | Reads the raw per-country/per-year CSV files (selected via a configurable filename regex, default `^[A-Z]{3}(201[4-9]\|2020)\.csv$`) and converts them to R-friendly RDS files, one per source file. |
| 2 | `02_convert_to_tables.R` | Reshapes the imported data into the standard FADN "tables" used throughout the rest of the pipeline, using the column/code definitions in `external_data/raw_data_codes.inc.2020.R` and `dictionary.xlsx::CROPS`: farm identification/structure (**Table A+B**), farm economic results (**Table SE**), cost-category breakdown (**Table H**), crop-level area/production/output (**Table I**), plus Tables C, D and M. |
| 3 | `03_outliers.R` | Detects implausible observations using two complementary methods. **(a) Bivariate farm-level check**: a regression of total output (`TO`) on total cost (`TC`) fitted per `YEAR × TF8 × NUTS0 × ORGANIC` group; farm-years flagged by either the residual-standard-deviation rule (`CONFIG$bivariate_sd_max`) or Cook's distance (`CONFIG$bivariate_cooks_threshold`) are **removed entirely** (all tables) as whole farm-year records. **(b) Univariate per-crop check**: an IQR-based rule on `YIELD` and `PRICE` separately, computed per `CROP × NUTS0` with crop-specific coefficient overrides (`CONFIG$iqr_coeff`, `CONFIG$crop.groups`); flagged values are **set to `NA`** (not removed) for Step 4 to impute. |
| 4 | `04_impute.R` | Fills missing/outlier-nulled values. Non-grassland crop yields/prices use a hierarchical median gap-fill cascade — `NUTS2 → NUTS1 → NUTS0 → neighbouring country → NUTS0 (all years) → EU (year) → EU (all years)` — with a minimum sample-size threshold at each level before falling back further. Pasture/rough-grazing (`CGRSXRG`/`CRG`) is handled differently: FADN-reported yield for these categories is **replaced outright** (not merely gap-filled) using external CAPRI/EUROSTAT grassland yield series (`GRAE.GRAS`/`GRAI.GRAS`/`UVAG.GRAS`, loaded from CAPRI GDX files via `external_data/IFMCAP_CAPRI_mappings.xlsx`) split between the two categories by each farm's area shares (`YIELD.CGRSXRG = EUROSTAT.VALUE / (SHARE.CGRSXRG + SHARE.CGR × 0.428)`, reflecting an assumed 1.4×/0.6× EUROSTAT split between the two grassland types). The reconciled `A × PRICE × YIELD` is then blended with the originally reported `TO` into a final rebalanced output-value estimate (`To.est.new`) — **this rebalanced value, not the raw reported `TO`, is the value carried forward in Table I as `TO` into Step 5.** |

Each script follows the repository's “R Flow” convention described in Annex F.

---

## 5. Cost-Allocation Framework

For each farm, FADN reports cost-category totals and crop-level output values, but it does **not** report the allocation of cost categories to individual crop activities.

The pipeline addresses this problem through two sequential allocation stages:

1. **Sectoral allocation** (crop vs. livestock) for the shared overhead cost categories (`costs_to_allocate`): contract work (`ICNTR_V`), fuel and lubricants (`IFULS_V`), electricity (`IELE_V`), heating fuel (`IHFULS_V`), water (`IWATR_V`), and labour (`LABOR_VALUE`). Crop-specific and livestock-specific costs need no split — they are assigned 100% to their sector directly.
2. **Crop-level allocation** within the crop sector — for each remaining cost category, the farm's crop-sector total must be divided across the individual crop activities the farm grows. This allocation is not identifiable from farm-level accounting data alone, so it is solved statistically, using information pooled across similar farms, via the Bayesian HPD model described below.

### 5.1 Sectoral Allocation Methodology

For each `YEAR × NUTS0 × ESC6 × cost_category` cell, the ratio of crop-sector to animal-sector cost is computed from the sampling-weighted sums of the shared cost categories across farms of each `TF3` sector orientation (`alloc = Crop sector / Animal sector`). This ratio is then applied to split each individual farm's shared cost:

- Farms with both crop and livestock activity: `value.crop = value × alloc / (1 + alloc)`, `value.lvst = value / (1 + alloc)`.
- Farms with only one sector: 100% of the shared cost goes to that sector.
- **Heating fuel** (`IHFULS_V`): assigned entirely to livestock if the farm has no under-glass crops (`CFLWUG`/`CVEGUG`).
- **Water** (`IWATR_V`): assigned entirely to livestock if the farm has no irrigated area.
- A documented cascade of fallback rules handles edge cases (missing ratio, infinite/zero ratio, zero output on one side), defaulting to a 50/50 split only as a last resort.

---

### 5.2 Crop-Level Allocation

After the sectoral split, each farm has a crop-sector cost total for each relevant cost category. The purpose of the crop-level allocation model is to distribute these farm-level crop-sector costs across the individual crop activities observed on the farm. Because FADN does not report crop-specific costs directly, this allocation is treated as a statistical inverse problem estimated over relatively homogeneous cells.

The model is solved independently for each `(YEAR-period, NUTS0, NUTS2, TF14)` cell. Two year periods are estimated: a single-year **"2020"** period and a pooled **"2014-2020"** period, which is used as a fallback where 2020-only observations are insufficient.

#### 5.2.1 Notation

The notation used in the crop-level allocation model is as follows.

**Sets and indices**

| Symbol | Definition |
|---|---|
| `rf` | Set of farms included in the current `(YEAR-period, NUTS0, NUTS2, TF14)` estimation cell. |
| `f` | Farm index, with `f ∈ rf`. |
| `i, j` | Crop-activity indices; `j` is used as an alias of `i` in summations over activities. |
| `k` | Cost-category index, including the artificial residual category `VALUE_ADDED`. |

**Data and parameters**

| Symbol | Definition |
|---|---|
| `y(f,i)` | Output value of crop activity `i` on farm `f`. |
| `c(f,k)` | Observed crop-sector cost of farm `f` for cost category `k`. |
| `β0(k,i)` | Prior mean of the input-output coefficient for cost category `k` and crop activity `i`. |
| `sd0(k,i)` | Prior standard deviation of the corresponding input-output coefficient. |
| `w(f)` | FADN sampling weight (`SYS02`) for farm `f`. |
| `actlvl(f,i)` | Activity level, measured in hectares, of crop activity `i` on farm `f`. |
| `λ_fit` | Relative weight assigned to the data-fit component of the objective function; set to `0.5`. |
| `ε` | Small numerical constant, set to `10⁻⁹`, used to avoid division by zero. |

**Decision variables**

| Symbol | Definition |
|---|---|
| `β(k,i) ≥ 0` | Input-output coefficient: the share of the output value of crop activity `i` attributed to cost category `k`. |
| `e(f,k)` | Farm-level residual for cost category `k`. |

#### 5.2.2 Technology Assumption and Cost Identity

The model assumes a **Leontief fixed-coefficient technology in value terms**. For each farm and cost category, observed cost is represented as the sum of the farm's crop-specific output values multiplied by a common input-output coefficient, plus a farm-specific residual:

$$
c(f,k) = \sum_i y(f,i)\,\beta(k,i) + e(f,k) \qquad \forall f \in rf,\; k : c(f,k) \neq 0.
$$

The coefficient `β(k,i)` is not farm-specific. It represents a common production-cost structure shared by farms in the same region, farm type, and year-period cell. The residual `e(f,k)` captures deviations of individual farms from this common technology.

For each crop activity, the coefficients across all cost categories are constrained to sum to one:

$$
\sum_k \beta(k,i) = 1 \qquad \forall i.
$$

This adding-up condition implies that `β(·,i)` provides a complete decomposition of the output value of crop activity `i` across the observed cost categories and the artificial `VALUE_ADDED` category. Coefficients are constrained to be non-negative because they are interpreted as shares of output value.

#### 5.2.3 Bayesian HPD Estimation Objective

The coefficients are estimated using a Bayesian Highest Posterior Density (HPD) criterion. Operationally, this is implemented as the minimisation of a penalised quadratic objective that combines adherence to prior information with goodness of fit to the observed farm-level cost totals:

$$
z_{Prior} = \sum_{k,i} \left( \frac{\beta(k,i) - \beta_0(k,i)}{2\,sd_0(k,i) + \varepsilon} \right)^2,
$$

$$
z_{Fit} = \sum_{f \in rf,\,k} w(f) \left( \frac{e(f,k)}{c(f,k) + \varepsilon} \right)^2,
$$

$$
z = z_{Prior} + \lambda_{fit}\,z_{Fit}, \qquad \text{minimise } z.
$$

The prior parameters `β0(k,i)` and `sd0(k,i)` are estimated in `05_1_cost_allocation_prepare_data.R` (`THETA_PRIOR` and `THETA_SD`). They are calculated as sampling-weighted means and variances of observed cost shares (`cost / output value`) by `YEAR × NUTS0 × NUTS2 × TF14 × CROP × cost_category`. Where cell-level information is too sparse, the estimation falls back to progressively broader reference groups: `NUTS0 × TF14`, then `NUTS0`, and finally year-agnostic `NUTS0`.

The data-fit term is weighted by the FADN sampling weight `w(f)`. The residual is divided by the observed cost `c(f,k)`, so the model penalises relative percentage deviations rather than absolute euro deviations. This prevents large farms from dominating the objective function solely because of scale.

#### 5.2.4 Post-Estimation Accounting Correction

Because the estimated coefficient `β(k,i)` is common to all farms in an estimation cell, direct application of the coefficients to an individual farm's output values does not necessarily reproduce that farm's observed cost total exactly. The residual `e(f,k)` measures this discrepancy during estimation. After estimation, a deterministic correction is applied so that accounting consistency is restored at farm level.

First, uncorrected unit costs are computed as:

$$
\text{unit\_cost}(f,k,i) = \frac{\beta(k,i)\,y(f,i)}{\text{actlvl}(f,i)}.
$$

They are then rescaled proportionally within each farm and cost category:

$$
\text{unit\_cost\_corr}(f,k,i)
= \text{unit\_cost}(f,k,i) \cdot
\frac{c(f,k)}{\sum_j \text{actlvl}(f,j)\,\text{unit\_cost}(f,k,j)}.
$$

This correction ensures that the sum of allocated costs across all crop activities reproduces the farm's observed cost total `c(f,k)` exactly, while preserving the relative cross-crop cost pattern implied by the estimated coefficients. The correction is applied to all cost categories except the artificial `VALUE_ADDED` category.

#### 5.2.5 Solution and Diagnostics

The model is implemented in GAMS (`05_2_cost_allocation_hpd.gms`) and solved independently for each `(YEAR-period, NUTS0, NUTS2, TF14)` combination, i.e. one QCP/NLP problem per region, farm type, and period. The GAMS implementation uses a `LOOP` structure, with NLP solvers from the CONOPT/IPOPT class.

For every solved cell, the pipeline records diagnostic information including `modelStat`, `solveStat`, `zPrior`, `zFit`, and a derived `okSolve` flag. The `okSolve` flag requires `solveStat = 1` and `modelStat ∈ {1, 2}`, corresponding to GAMS-reported optimal or locally optimal completion. Subsequent processing steps retain only successfully solved cells and exclude non-converged solutions.

---

## 6. Computational Workflow and Implementation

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

1. **Load & filter**: reads all `results.<NUTS0>.<YEAR>.gdx` files, retains only successfully solved farm records (`okSolve`), restricts to TF14 ∈ {15, 16} (specialist arable farm types — Specialist COP and Specialist other fieldcrops, `CONFIG$TF14_to_keep`) with no more than five distinct crop activities (a plausibility filter against implausibly diversified farms), and excludes the `VALUE_ADDED` category from the cost results proper. An "all costs" pseudo-category (sum of all cost categories) is added for each farm × crop.
2. **Quantile estimates** (`COST_ESTIMATES`): computes the 25th/50th/75th percentile (`CONFIG$maps_globiomT_to_fadnQ`) of farm-level unit costs across the cross-section of farms, at NUTS0/NUTS1/NUTS2 and EU resolution, by TF14 (and pooled "all TFs"), separately for each cost category and for "all costs" — mapping these quantiles onto GLOBIOM's LI (q25) / HI (q50) / IR (q75) production-system labels.
3. **Projection into the GLOBIOM grid** (`GLOBIOM_COSTS_2020`): matches FADN NUTS2/crop quantiles to GLOBIOM's `(GLOBIOM_NUTS_ID, GLOBIOM_Species)` cells via the mapping tables in `FADN_GLOBIOM_mappings.xlsx`, with a fallback cascade (NUTS2/2020 → NUTS2/2014-2020 → NUTS0/2014-2020 → EU/2020) when finer-resolution data are unavailable. SS is derived from LI via a fixed ratio (`CONFIG$croptech_ratios$SS_LI`), and IR/HI/LI are cross-filled from one another via fixed ratios (`HI_IR`, `LI_HI`) where direct estimates are unavailable. A final adjustment corrects cases where the cross-technology cost ordering is inconsistent with the underlying output-value ordering.
4. **Extension to 2000/2010** (`GLOBIOM_COSTS`): the 2020 cost estimate is scaled by a GLOBIOM output-value index (`GLOBIOM_OUTVAL` at year *t* ÷ at year 2020), under the assumption that 2020 FADN-estimated cost *shares* are representative of the whole 2000–2020 window and that costs move with the region/crop's output-value trend.
5. **Plausibility corrections**, applied in sequence:
   - **`GLOBIOM_COSTS_SHIFTED_1`** — enforces SS ≤ LI ≤ HI ≤ IR total cost/ha ordering per cell, correcting violations via the fixed CROPTECH ratios.
   - **`GLOBIOM_COSTS_SHIFTED_2`** — caps aggregate cost/ha (summed across production systems, area-weighted) below 95% of aggregate output value/ha, where it would otherwise exceed it.
   - **`GLOBIOM_COSTS_SHIFTED_3`** — caps individual NUTS2 estimates that exceed `CONFIG$max_ratio_across_eu` (default 5×) times the EU-wide median for that crop/production-system/year.
6. **Category breakdown** (`GLOBIOM_COSTS_FINAL`): the validated total from step 5 is broken back down into individual cost categories by computing each category's share of the total from its own regional quantile estimate (via a similar NUTS2/2020 → NUTS0/2014-2020 → EU/2020 cascade), then rescaling those shares onto the validated total — so categories sum to the validated total *by construction*.

`05_4_cost_allocation_validation.R` reads the resulting `GLOBIOM_COSTS.RDS` and benchmarks it against an independent validation dataset (see Section 8).

---

## 7. Outputs

The pipeline writes its outputs under `database/05_cost_allocation/`:

| File | Produced by | Content |
|---|---|---|
| `hpd/hpd_input_data.gdx` | 05_1 | HPD model inputs (sets & parameters: `y`, `c`, `beta0`, `sd0`, `w`, `actlvl`, and their domain sets) |
| `hpd/results.<NUTS0>.<YEAR>.gdx` | 05_2 | Per-country, per-period GAMS solve results (`report_cell`, `report_farm`) |
| `hpd/run_commands.txt` | 05_2 runner | Generated list of parallel GAMS invocations |
| `TABLE_AB.RDS`, `TABLE_H.RDS`, `TABLE_SE.RDS`, `TABLE_I.RDS`, `TABLE_C/D/M.RDS` | 05_1 | Carried-forward / period-aggregated FADN tables |
| `COST_RESULTS.RDS` | 05_3 | Filtered farm-level unit costs by crop and cost category |
| `COST_ESTIMATES.RDS` | 05_3 | NUTS0/1/2/EU quantile aggregates (LI/HI/IR) by cost category and crop |
| **`GLOBIOM_COSTS.RDS`** | 05_3 | **Final deliverable**: cost/ha by YEAR (2000/2010/2020) × `GLOBIOM_NUTS_ID` × `GLOBIOM_Species` × `CROPTECH` (SS/LI/HI/IR) × cost category (incl. an `"all costs"` total row), with `share` and `source` provenance columns |
| `_report.xlsx`, `_collected_results.xlsx` | 05_1, 05_3 | Diagnostic workbooks (see Annex D) |
| `_validation_report.xlsx` | 05_4 | External validation metrics and comparison tables |
| `validation_maps/*.png` | 05_4 | NUTS2 choropleth maps flagging outlier regions |

---

## 8. Validation and Quality-Assurance Procedures

**Internal consistency checks** (05_3), reported as pass/fail counts plus offending-cell listings in `_collected_results.xlsx`:

- SS ≤ LI ≤ HI ≤ IR cost ordering, before and after the correction procedure.
- Output-value ordering across production systems.
- Cost/ha vs. output-value/ha (cell-level and aggregate-level).
- EU-wide range check (NUTS2 vs. EU median ratio) before and after capping.
- Sum-of-individual-categories vs. validated total, per cell (are expected to match by construction after the final rescaling step).

**External validation** (05_4) compares `GLOBIOM_COSTS.RDS` against an independent benchmark dataset (`validation_data_v2.xlsx` in external data). Metrics computed per cost category: Mean Error, Mean Absolute Error, RMSE, MAPE, normalised RMSE (vs. mean and vs. range), correlation, and R². The script also compares the estimated LI/HI/IR interquartile range against the benchmark's own quantile range, and flags NUTS2 regions whose estimate deviates from the benchmark by more than a factor of two.

**Visual spot-checking**: NUTS2 choropleth maps (one per crop, faceted by cost category; one map faceted by crop using the "all costs" total) classify each region's value relative to the **median of its own facet** into five bands (< 0.2×, 0.2–0.5×, 0.5–2× ["normal"], 2–5×, > 5× the facet median), using a diverging colour scale so extreme regions are immediately visible; each facet's median (€/ha) is printed in its panel title for reference.


---

## 9. Assumptions and Limitations

- **Sample coverage.** FADN only surveys commercial farms above a national economic-size threshold; subsistence and very small farms are structurally under-represented, which is why the SS production system is derived by a fixed ratio rather than estimated.
- **Crop coverage.** Several GLOBIOM crops (sugar cane, sweet potato, millet, groundnut) have no FADN counterpart and are not produced by this pipeline.
- **Farm-type restriction.** Only TF14 15/16 (specialist arable) farms are used to produce the GLOBIOM cost estimates in step 05_3, and farms with more than 5 distinct crop activities are excluded as an implausibility filter — both choices narrow the effective sample and could exclude legitimately diversified farms.
- **Labour cost policy.** The choice between paid-labour-only, opportunity-cost, or no labour cost is a modelling decision (`CONFIG$labour_type`) that materially changes cost totals, and is not itself empirically validated.
- **Historical projection is a scaling assumption, not a re-estimation.** The 2000 and 2010 estimates are derived by scaling the 2020 estimates using the GLOBIOM output-value index, rather than by independently re-estimating the HPD model for those years.
- **Rule-based corrections.** The ordering, output-value-cap, and EU-range-cap corrections in 05_3 use fixed, calibration-chosen parameters (`max_ratio_across_eu = 5`, the `croptech_ratios`) rather than statistically fitted values.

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

### Annex D — Diagnostic Tables

Excel diagnostic workbooks produced along the pipeline (sheet names as they appear in the workbooks):

- **`_report.xlsx`** (05_1): `CROP LVST ALLOCATION table` (crop/animal cost ratios by NUTS0×ESC6×cost), `CROP LVST ALLOCATION bench` (MED-allocated cost/unit vs. a direct single-sector benchmark, by quantile and median).
- **`_collected_results.xlsx`** (05_3): `COST_RESULTS` (distribution of cost/ha by crop), `FADN_OUTVAL`, `GLOBIOM_OUTVAL` (GLOBIOM vs. FADN output value comparison), `GLOBIOM_COSTS_2020`, `GLOBIOM_COSTS`, `GLOBIOM_COSTS_SHIFTED_1` (ordering checks), `GLOBIOM_COSTS_SHIFTED_2` (output-value cap checks), `GLOBIOM_COSTS_SHIFTED_3` (EU-range cap checks), `GLOBIOM_COSTS_FINAL` (category-share checks).
- **`_validation_report.xlsx`** (05_4): `VALIDATION_DATA` (matched benchmark records), `VALIDATION metrics` (ME/MAE/RMSE/MAPE/NRMSE/correlation/R² by cost category), `VALIDATION results NUTS0` (estimate vs. benchmark ranges).
- **`validation_maps/*.png`** (05_4): NUTS2 choropleth maps, classed by ratio to facet median (see Section 8).

### Annex E — File Inventory

| Script | Reads | Writes | Key outputs |
|---|---|---|---|
| `01_import_fadn_data.R` | Raw FADN CSVs matching `fadn_import_regex` in `fadn_raw_CSV_dir` (one per country-year) | `01_fadn_rds/` | One RDS per input CSV, `_report.xlsx` |
| `02_convert_to_tables.R` | `01_fadn_rds/*.rds` (hardcoded, not a CONFIG key); `external_data/raw_data_codes.inc.2020.R` (sourced); `external_data/dictionary.xlsx` sheet `CROPS` | `02_convert_to_tables/` | `TABLE_AB.RDS`, `TABLE_C.RDS`, `TABLE_D.RDS`, `TABLE_H.RDS`, `TABLE_I.RDS`, `TABLE_M.RDS`, `TABLE_SE.RDS`, `_report.xlsx` |
| `03_outliers.R` | `02_convert_to_tables/TABLE_AB.RDS`, `TABLE_I.RDS`, `TABLE_H.RDS` (re-filters `TABLE_C/D/SE/M.RDS` at save time) | `03_outliers/` | `TABLE_I.RDS` (YIELD/PRICE outliers set to `NA`); `TABLE_AB/C/D/SE/H/M.RDS` filtered to non-outlier farm-years; `_report.xlsx` |
| `04_impute.R` | `03_outliers/TABLE_AB.RDS`, `TABLE_I.RDS`; `external_data/capri_data/capreg2016/Capreg_tseries/*.gdx`; `external_data/IFMCAP_CAPRI_mappings.xlsx` sheet `NUTS0`; requires a GAMS install (`gams_executable`) for `gdxrrw::igdx()` | `04_impute/` | `TABLE_I.RDS` (imputed/rebalanced); `TABLE_AB/C/D/SE/H/M.RDS` (unchanged copies); `_report.xlsx` |
| `05_1_cost_allocation_prepare_data.R` | `04_impute/` | `05_cost_allocation/` + `05_cost_allocation/hpd/` | `hpd_input_data.gdx`, carried-forward FADN tables, `_report.xlsx` |
| `05_2_cost_allocation_hpd.gms` (via `05_2_cost_allocation_runner.bat`) | `05_cost_allocation/hpd/hpd_input_data.gdx` | `05_cost_allocation/hpd/` | `results.<NUTS0>.<YEAR>.gdx` |
| `05_3_collect_results_and_compute_globiom_costs.R` | `05_cost_allocation/hpd/*.gdx` | `05_cost_allocation/` | `COST_RESULTS.RDS`, `COST_ESTIMATES.RDS`, **`GLOBIOM_COSTS.RDS`**, `_collected_results.xlsx` |
| `05_4_cost_allocation_validation.R` | `05_cost_allocation/GLOBIOM_COSTS.RDS` | `05_cost_allocation/` | `_validation_report.xlsx`, `05_cost_allocation/validation_maps/*.png` |
| `06_irrigation.R` | *(not implemented — absent from the repository and its full git history; mentioned only as a planned step in `CLAUDE.md`, presumably to consume `04_impute/TABLE_I.RDS`'s `IRA` column and external irrigated-area references)* | — | — |

Configuration precedence for every script (highest to lowest): environment variables → command-line arguments → `database/config.ini` (generated by `install.bat`) → the script's own `CONFIG` list defaults.

### Annex F — Repository Structure, Configuration, and Execution

#### F.1 Script Organization: the “R Flow” Convention

Every R script in the repository (`01_import_fadn_data.R` through `05_4_cost_allocation_validation.R`) follows a consistent internal structure. This convention improves traceability and facilitates navigation across the full codebase:

- **Task-based blocks.** Each logical step is delimited by an RStudio section marker, `## Task Name ----`, which also makes the script navigable via RStudio's outline/section-folding sidebar.
- **ALL-CAPS deliverables.** Each block produces one main output object, named in ALL CAPS (e.g. `TABLE_AB`, `COST_RESULTS`, `GLOBIOM_COSTS_FINAL`). These are the variables that matter; everything else inside a block is disposable working data.
- **`tmp1`, `tmp2`, … scratch variables.** Intermediate steps within a block use numbered temporary variables, which are overwritten freely and not intended for inspection after the block finishes — only the final ALL-CAPS object is.
- **Fixed script skeleton**, in order: header (purpose/author) → Setup (libraries, the `CONFIG` list) → directory creation → Load data blocks → Processing blocks → Deliverables (Excel/GDX/CSV/RDS saves) → a closing `METADATA` block recording the run date, script name, and the `CONFIG` used.
- **Accumulator lists.** Diagnostic tables, GDX symbols, and plots are pushed into `EXCEL.list`, `GDX.list`, and `PLOT.list` as the script runs, and written to disk once, at the very end — so a script can be read top-to-bottom to see everything it will eventually report, without needing to trace multiple scattered write calls.

This convention allows the functional role of each script to be inferred by examining the ALL-CAPS deliverables and the blocks that produce them, rather than by reviewing the complete script line by line.

#### F.2 The `CONFIG` List

At the top of every script, within the “Setup” block, a single `CONFIG` list stores **the parameters that control script behaviour**: folder locations, thresholds, ratios, year definitions, mapping tables, policy switches, and related settings. This design centralises configuration and reduces the need to modify processing logic directly. Examples already referenced throughout this note: `CONFIG$labour_type`, `CONFIG$costs_groups`, `CONFIG$croptech_ratios`, `CONFIG$max_ratio_across_eu`, `CONFIG$maps_globiomT_to_fadnQ`, `CONFIG$bivariate_sd_max`, `CONFIG$iqr_coeff`.

`CONFIG` values are resolved through a four-tier precedence, highest to lowest:

1. **Environment variables** (e.g. `IIASA_FADN_DATABASE_DIR`) — for machine-level settings that rarely change.
2. **Command-line arguments** (e.g. `Rscript 04_impute.R load_folder="03_outliers"`) — for overriding a specific run.
3. **`database/config.ini`** — generated once by `install.bat`, holding installation-wide paths (`database_dir`, `external_data_dir`, `gams_executable`, …).
4. **The script's own `CONFIG` list defaults** — the fallback values hard-coded in the script itself.

A `CONFIG` entry can also reference another `CONFIG` entry using `%element_name%` placeholders (e.g. `validation_path = "%external_data_dir%/validation_data_v2.xlsx"`), resolved after all four tiers have been merged — so a single change to `external_data_dir` propagates to every path built from it.

#### F.3 The `external_data/` Folder

`external_data/` contains the reference and lookup data consumed by the pipeline but not produced by it. These data are exogenous to the workflow and are supplied once by IIASA rather than generated by the scripts. In the recommended repository layout, this folder is placed alongside `code/` and `database/` (`E:\iiasa_fadn\external_data`). Unlike `database/`, its contents are manually curated and are not cleared, regenerated, or overwritten when the pipeline is re-run. The folder is also excluded from git because it is large, externally supplied, and not generated or owned by the codebase.

Contents referenced throughout this note include: `dictionary.xlsx` (FADN code dictionaries — TF14, ESC, TABLE_H, CROPS, INPUT, ORGANIC, …), `FADN_GLOBIOM_mappings.xlsx` (crop, NUTS2 and NUTS0 crosswalks between FADN and GLOBIOM nomenclature), `IFMCAP_CAPRI_mappings.xlsx` and the CAPRI GDX series (used for grassland yield imputation in Step 4), `raw_data_codes.inc.2020.R` (raw FADN column/code definitions used in Step 2), GLOBIOM's own area/production/price reference data (used in Step 5.3 to build `GLOBIOM_OUTVAL`), the `gis/` NUTS boundary shapefiles (used for the validation choropleth maps), and `validation_data_v2.xlsx` (the independent benchmark used in Step 5.4). Every script accesses this folder exclusively through `CONFIG$external_data_dir` — never a hard-coded path — so relocating it only requires updating `config.ini`.

#### F.4 Script Execution

Each script can be run in two ways:

- **Externally, via `Rscript`** — either directly from a terminal (`Rscript 03_outliers.R database_dir="E:\iiasa_fadn\database" load_folder="02_convert_to_tables" save_folder="03_outliers"`), or through a batch file such as `run_all.bat` (which chains steps 1–5.2) or `05_2_cost_allocation_runner.bat` (which distributes step 5.2 across NUTS0×period). This is the appropriate execution mode for unattended, end-to-end, or parallelised production runs, and it is the mechanism through which command-line arguments are passed to the `CONFIG` system (tier 2 of `CONFIG` precedence; §G.2).
- **Interactively, from within an R session such as RStudio** — by opening the script and running it block by block. This is the recommended mode for debugging and development. Because of the task-based block structure (§G.1), the analyst can execute one `## Task Name ----` section at a time and inspect the resulting ALL-CAPS object, or any `tmpN` scratch variable, directly in the environment. In an interactive session, `commandArgs()` does not provide command-line overrides; consequently, tier 2 of the `CONFIG` precedence is skipped. In this mode, `CONFIG$database_dir` and any other overrides should be set directly at the top of the script, or inherited from `database/config.ini`, before subsequent sections are executed.

### Annex G — Installation

The recommended Windows installation procedure is as follows:

**A. Create an `E:` drive**, using the following procedure:

1. Create a `.reg` file. Open Notepad and enter the following content:

   ```text
   Windows Registry Editor Version 5.00

   [HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\DOS Devices]
   "E:"="\\??\\C:\\Path\\To\\Your\\Folder"
   ```

2. Apply the registry file:
   - Right-click the `.reg` file and select **Merge**.
   - If prompted by **User Account Control (UAC)**, click **Yes**.
   - Click **OK** after the registry file has been merged successfully.
   - **Restart the computer** to apply the changes.

**B.** Create the folder `E:\iiasa_fadn` and the subfolders `code`, `database`, and `external_data`.

**C.** Clone the GitHub repository `https://github.com/dkremmydas/iiasa_fadn` into `code`.

**D.** Copy the IIASA-provided `external_data` folder into `E:\iiasa_fadn\external_data` — see Annex F.3 for what this folder contains.

**E.** Run `E:\iiasa_fadn\code\install.bat` to set up the required paths and the R environment. This generates `database\config.ini` (see Annex F.2) and ensures that the required R packages are installed and configured correctly.
