$ONTEXT

@Purpose:   Estimate the technological input-output coefficients with HPD

@Details:


- linear Leontief technology for intermediate inputs
- Bayesian / HPD objective with priors on input-output coefficients
- adding a residual 'value added' category so that coefficients sum to 1 by activity
- post-estimation correction so estimated farm-level costs match accounting costs exactly

   The objective is implemented as a quadratic program (QCP/NLP style), which is the
   practical GAMS counterpart of the normal-prior / least-squares HPD formulation.


@Author:    Dimitrios Kremmydas

@Creation:  22/Apr/2026

$OFFTEXT


* @ Control script externaly
*----------------------------------------------------------------------------------------------------------

$IFTHENI.controlled NOT %CONTROLLED% == "1"

*  Defining which NUTS2 region(s) to run

* NUTS2, NUTS3
$  SET RUN_NUTS0 "EL"

$  SET RUN_TF14  "15"

$  SET RUN_YEAR  2020

$  SET HPD_DATA_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd_input_data.gdx"


$ENDIF.controlled


$GDXIN "%HPD_DATA_GDX%"

Sets
    year /%RUN_YEAR%/

    f   farms
$   LOAD f < year_f

    k   input categories including value added\
$   LOAD k

    i   production activities
$   LOAD i

    nuts0
$   LOAD nuts0

    nuts2
$   LOAD nuts2

    year_nuts0_nuts2(year,nuts0,nuts2)
$   LOAD year_nuts0_nuts2


    f_nuts2(f,nuts2)
$   LOAD f_nuts2 < year_f_nuts2


;

    nuts0_nuts2(nuts0,nuts2)
    nuts0_nuts2(nuts0,nuts2)$SUM[ =



display nuts0_nuts2;

$STOP

Alias (i,j);

* Example input categories:
*   seed, nitf, plap, cspe, wgss, cntr, fuls, lvoth, lvet, valueAdded

Parameters
    y(f,i)          "output value of activity i on farm f"
    c(f,k)          "observed farm-level cost for input category k"
    beta0(k,i)      "prior mean of input-output coefficient"
    sd0(k,i)        "prior standard deviation of coefficient"
    w(f)            "farm sampling weight"
    actlvl(f,i)     "observed activity level (ha, head, etc.) for unit cost recovery"
;

Scalar
    lambdaFit       "relative weight on data-fit term" /1/
    epsDiv          "small positive number to avoid division by zero" /1e-9/
;

* ------------------------------------------------------------
* Safety defaults (can be overwritten by data input)
* ------------------------------------------------------------
w(f)$(w(f)=0) = 1;
sd0(k,i)$(sd0(k,i)=0) = 1;

* ------------------------------------------------------------
* Variables
* ------------------------------------------------------------
Positive Variables
    beta(k,i)       "estimated input-output coefficients"
    chat(f,k)       "estimated farm-level cost by input category"
    unitCost(f,k,i) "estimated input cost per activity level"
    betaCorr(f,k,i) "post-correction coefficient, farm specific"
    unitCostCorr(f,k,i) "corrected unit input cost per activity level"
;

Variables
    e(f,k)          "equation residual"
    zPrior          "prior penalty"
    zFit            "fit penalty"
    z               "total objective"
;

* ------------------------------------------------------------
* Equations
* ------------------------------------------------------------
Equations
    defCost(f,k)        "Leontief technology in value terms"
    defChat(f,k)        "definition of estimated cost"
    coeffSum(i)         "sum of coefficients equals 1 due to value-added residual"
    objPrior            "prior component of HPD objective"
    objFit              "data-fit component of HPD objective"
    objTotal            "total objective"
    defUnitCost(f,k,i)  "recover unit input cost per activity level"
;

* Equation (45): c_fk = sum_i y_fi * beta_ki + e_fk

defCost(f,k)..
    c(f,k) =E= sum(i, y(f,i)*beta(k,i)) + e(f,k);

* Useful accounting identity for reported model outputs

defChat(f,k)..
    chat(f,k) =E= sum(i, y(f,i)*beta(k,i));

* Equation (46): for each activity, all cost shares incl. value added sum to 1
coeffSum(i)..
    sum(k, beta(k,i)) =E= 1;

* HPD / normal prior penalty: minimize squared normalized deviation from prior means
objPrior..
    zPrior =E= sum((k,i), sqr((beta(k,i) - beta0(k,i)) / (2*sd0(k,i) + epsDiv)));

* Data fit penalty (weighted least squares on residuals)
objFit..
    zFit =E= sum((f,k), w(f)*sqr(e(f,k)));

objTotal..
    z =E= zPrior + lambdaFit*zFit;

* Equation (47): unit input cost per activity level
* xhat_fki = beta_ki * ( y_fi / activityLevel_fi )
defUnitCost(f,k,i)$(actlvl(f,i) > 0)..
    unitCost(f,k,i) =E= beta(k,i) * y(f,i) / actlvl(f,i);

Model HPD_InputAllocation /
    defCost,
    defChat,
    coeffSum,
    objPrior,
    objFit,
    objTotal,
    defUnitCost
/;

* ------------------------------------------------------------
* Solver notes
* ------------------------------------------------------------
* The model is quadratic and smooth. QCP may work when the generated form is recognized
* as convex by the solver. Otherwise use NLP. CONOPT/IPOPT are typical choices.
* If you prefer, you can estimate beta first and compute correction afterwards in a
* second step from saved beta.l values.

option limrow=0, limcol=0;
option solprint=on;

solve HPD_InputAllocation using nlp minimizing z;

* ------------------------------------------------------------
* Reporting
* ------------------------------------------------------------
Parameters
    reportBeta(k,i)          "estimated coefficients"
    reportFarmFit(f,k)       "estimated category cost"
    reportResidual(f,k)      "residuals"
    reportUnitCost(f,k,i)    "unit input cost"
    reportBetaCorr(f,k,i)    "corrected coefficients"
    reportUnitCostCorr(f,k,i) "corrected unit input cost"
;

reportBeta(k,i)           = beta.l(k,i);
reportFarmFit(f,k)        = chat.l(f,k);
reportResidual(f,k)       = e.l(f,k);
reportUnitCost(f,k,i)     = unitCost.l(f,k,i);
reportBetaCorr(f,k,i)     = 0;
reportUnitCostCorr(f,k,i) = 0;

* Recommended robust correction after estimation using beta.l
reportBetaCorr(f,k,i)$((sum(j, y(f,j)*beta.l(k,j))) > 0) =
    beta.l(k,i) * c(f,k) / (sum(j, y(f,j)*beta.l(k,j)) + epsDiv);

reportUnitCostCorr(f,k,i)$(actlvl(f,i) > 0) =
    reportBetaCorr(f,k,i) * y(f,i) / actlvl(f,i);

Display reportBeta, reportFarmFit, reportResidual, reportUnitCost, reportBetaCorr, reportUnitCostCorr;

* ------------------------------------------------------------
* Skeleton for prior construction from farm ratios (Equations 50-51)
* ------------------------------------------------------------
$ontext
To compute priors outside or before estimation:

1. Build farm-level ratios for each relevant input category k:
     ratio(f,k) = c(f,k) / relevantOutput(f,k)

2. Assign the same farm-level ratio to all relevant activities i for that category.

3. Aggregate by the estimation subgroup (for example NUTS2 x TF14) with sampling weights:
     beta0(k,i) = sum(f in subgroup, w(f)*ratio(f,k)) / sum(f in subgroup, w(f))

4. Set sd0(k,i) from the weighted standard deviation of those farm-level ratios,
   then use the HPD variance scaling described in the text through (2*sd0)^2.

In practice, for categories such as seeds you would exclude permanent crops from the
relevant activities if seeds are assumed zero there, exactly as described in the note.
$offtext
