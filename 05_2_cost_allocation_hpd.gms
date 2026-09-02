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

*  The script loops over all TF14-NUTS2 combinations for a NUTS0 and a YEAR

* NUTS2, NUTS3
$  SET RUN_NUTS0 "HU"

*$  SET RUN_YEAR  "2020"
$  SET RUN_YEAR  "2014-2020"

*   If you define RUN_NUTS2, define also RUN_TF14
*$  SET RUN_NUTS2 "BG42"
*$  SET RUN_TF14  "16"

$  SET HPD_DATA_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd\hpd_input_data.gdx"

$  SET OUTPUT_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd\results.HU.2014-2020.gdx"
*$  SET OUTPUT_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd\results.BG.2020.gdx"

$ENDIF.controlled


$GDXIN "%HPD_DATA_GDX%"

Sets
    year /%RUN_YEAR%/

    nuts0 /%RUN_NUTS0%/

    f(*)   farms
;


*-------------------------------
$ifThen.r NOT set RUN_NUTS2

SETs nuts2(*)
    tf14(*)
$   LOAD tf14
;

$     onEmbeddedCode  Python:
         input_file = r"%HPD_DATA_GDX%".replace("\\","/")
         ws = GamsWorkspace()
         dbin = ws.add_database_from_gdx(input_file)
         year_nuts0_nuts2 = [ [rec.keys[0],rec.keys[1],rec.keys[2]] for rec in dbin["year_nuts0_nuts2"]  ]
         year_f_nuts0 = [ [rec.keys[0],rec.keys[1],rec.keys[2]] for rec in dbin["year_f_nuts0"]  ]

         nuts2 = [t[2] for t in year_nuts0_nuts2 if t[0]=='%RUN_YEAR%' and t[1]=='%RUN_NUTS0%']
         f = [t[1] for t in year_f_nuts0 if t[0]=='%RUN_YEAR%' and t[2]=='%RUN_NUTS0%']

         gams.set("nuts2",nuts2);
         gams.set("f",f);
$     offEmbeddedCode nuts2 f

*In this case we are not debugging, so no need to show many things in the lst
*option limrow=0, limcol=0;



*----------------------------------------------
$Else.r

$if not set RUN_TF14
$abort You need to define both RUN_NUTS2 and RUN_TF14

SET  nuts2 /%RUN_NUTS2%/;
SET  tf14 /%RUN_TF14%/;

$     onEmbeddedCode  Python:
         input_file = r"%HPD_DATA_GDX%".replace("\\","/")
         ws = GamsWorkspace()
         dbin = ws.add_database_from_gdx(input_file)
         year_f_nuts2 = [ [rec.keys[0],rec.keys[1],rec.keys[2]] for rec in dbin["year_f_nuts2"]  ]

         f = [t[1] for t in year_f_nuts2 if t[0]=='%RUN_YEAR%' and t[2]=='%RUN_NUTS2%']

         gams.set("f",f);
$     offEmbeddedCode f


option limrow=999, limcol=999;

$endif.r




SET rf(f) 'the farms to run';


SETS


    k   input categories including value added\
$   LOAD k

    i   production activities
$   LOAD i

    year_nuts0_nuts2_tf14(year,nuts0,nuts2,tf14)
$   LOAD year_nuts0_nuts2_tf14

    year_f_nuts0_nuts2_tf14(year,f,nuts0,nuts2,tf14)
$   LOAD year_f_nuts0_nuts2_tf14

    year_f_nuts2(year,f,nuts2)
$   LOAD year_f_nuts2


;


* --- NUTS0-wide run: one solve per (year,nuts0,tf14), beta estimated per nuts2 ---
SET  yn0_tf14(year,nuts0,tf14)  'the tf14 values to loop over for this nuts0 / year';
yn0_tf14(year,nuts0,tf14)$[ SUM(nuts2, year_nuts0_nuts2_tf14(year,nuts0,nuts2,tf14)) ] = YES;

SET  fn2(f,nuts2)        'farm -> its nuts2 (rebuilt each tf14 iteration)';
SET  nuts2_run(nuts2)    'nuts2 that have farms in the current (year,nuts0,tf14) solve';




Parameters
    y_file(year,f,i)          "output value of activity i on farm f"
$   LOAD y_file=y

    c_file(year,f,k)          "observed farm-level cost for input category k"
$   LOAD c_file=c

    beta0_file(year,nuts2,tf14,k,i)      "prior mean of input-output coefficient"
$   LOAD beta0_file=beta0

    sd0_file(year,nuts2,tf14,k,i)        "prior standard deviation of coefficient"
$   LOAD sd0_file=sd0

    w_file(year,f)            "farm sampling weight"
$   LOAD w_file=w

    actlvl_file(year,f,i)     "observed activity level (ha, head, etc.) for unit cost recovery"
$   LOAD actlvl_file=actlvl
;



Alias (i,j);




* Example input categories:
*   seed, nitf, plap, cspe, wgss, cntr, fuls, lvoth, lvet, valueAdded

Parameters
    y(f,i)          "output value of activity i on farm f"
    c(f,k)          "observed farm-level cost for input category k"
    beta0(year,nuts2,tf14,k,i)      "prior mean of input-output coefficient"
    beta0_cur(nuts2,k,i)
    sd0(year,nuts2,tf14,k,i)        "prior standard deviation of coefficient"
    sd0_cur(nuts2,k,i)
    w(f)            "farm sampling weight"
    actlvl(f,i)     "observed activity level (ha, head, etc.) for unit cost recovery"
    cScale(f)       "per-farm cost scale (total cost incl. value added) used to floor the fit denominator"
;

    y(f,i) = SUM{year,y_file(year,f,i)};
    c(f,k) = SUM{year,c_file(year,f,k)};
    beta0(year,nuts2,tf14,k,i) = beta0_file(year,nuts2,tf14,k,i) ;
    sd0(year,nuts2,tf14,k,i) =  sd0_file(year,nuts2,tf14,k,i);
    w(f) = SUM{year,w_file(year,f) };
    actlvl(f,i) = SUM{year,actlvl_file(year,f,i) };
    cScale(f) = SUM{k, c(f,k)};

Scalar
    lambdaFit       "relative weight on data-fit term" /0.5/
    epsDiv          "small positive number to avoid division by zero" /1e-9/
;




* ------------------------------------------------------------
*   Safety defaults (can be overwritten by data input)
* ------------------------------------------------------------
    w(f)$(w(f)=0) = 1;
    sd0(year,nuts2,tf14,k,i)$(sd0(year,nuts2,tf14,k,i)=0) = 1;


* ------------------------------------------------------------
* Variables
* ------------------------------------------------------------
Positive Variables
    beta(nuts2,k,i)  "estimated input-output coefficients, per nuts2"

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
    coeffSum(nuts2,i)   "sum of coefficients equals 1 due to value-added residual (per nuts2)"
    objPrior            "prior component of HPD objective"
    objFit             "data-fit component of HPD objective"
    objTotal            "total objective"
;

* Equation (45): c_fk = sum_i y_fi * beta_(nuts2(f))ki + e_fk
defCost(rf,k)$[c(rf,k)]..
    c(rf,k) =E= sum{ (i,nuts2)$[y(rf,i) and beta0_cur(nuts2,k,i) and fn2(rf,nuts2)],
                     y(rf,i)*beta(nuts2,k,i) } + e(rf,k);


* Equation (46): for each nuts2 x activity, all cost shares incl. value added sum to 1
coeffSum(nuts2,i)$[ nuts2_run(nuts2) AND SUM{k$beta0_cur(nuts2,k,i),1} ]..
    sum(k$[beta0_cur(nuts2,k,i)], beta(nuts2,k,i)) =E= 1;

* HPD / normal prior penalty: minimize squared normalized deviation from prior means
objPrior..
    zPrior =E= sum((nuts2,k,i)$[nuts2_run(nuts2) AND beta0_cur(nuts2,k,i)],
        sqr((beta(nuts2,k,i) - beta0_cur(nuts2,k,i)) / (2*sd0_cur(nuts2,k,i) + epsDiv)));

* Data fit penalty (weighted least squares on residuals)
*objFit..
*    zFit =E= sum((rf,k)$[c(rf,k)], w(rf)*e(rf,k) );

* The fit residual is normalised by the observed cost. Some cost categories are
* tiny (< EUR 1) while others / the farm output are in the millions, so a bare
* c(rf,k) denominator lets a single residual blow zFit past the CONOPT overflow
* limit. Floor the denominator at 0.1% of the farm's total cost.
objFit..
    zFit =E= sum((rf,k)$[c(rf,k)],
        w(rf)*sqr(e(rf,k) / (c(rf,k) + 0.001*cScale(rf) + epsDiv))
    );


objTotal..
    z =E= zPrior + lambdaFit*zFit;



Model HPD_InputAllocation /
    defCost,
    coeffSum,
    objPrior,
    objFit,
    objTotal,
/;

* ------------------------------------------------------------
* Reporting
* ------------------------------------------------------------
Parameters
    report_cell(year,nuts0,nuts2,tf14,*,*,*) "report for the cell"
    report_farm(f,*,*,*,*) "report for the farm"

;


* ------------------------------------------------------------
* Solver notes
* ------------------------------------------------------------
* The model is quadratic and smooth. QCP may work when the generated form is recognized
* as convex by the solver. Otherwise use NLP. CONOPT/IPOPT are typical choices.
* If you prefer, you can estimate beta first and compute correction afterwards in a
* second step from saved beta.l values.



LOOP{ yn0_tf14(year,nuts0,tf14),



    put_utility 'log' /
        'Solving HPD_InputAllocation for year=' year.tl
        ', nuts0=' nuts0.tl
        ', tf14=' tf14.tl;


    rf(f)=NO;
    rf(f)$[ SUM(nuts2, year_f_nuts0_nuts2_tf14(year,f,nuts0,nuts2,tf14)) ] = YES;

    fn2(f,nuts2) = NO;
    fn2(f,nuts2)$[ year_f_nuts0_nuts2_tf14(year,f,nuts0,nuts2,tf14) ] = YES;

    nuts2_run(nuts2) = NO;
    nuts2_run(nuts2)$[ SUM(rf, fn2(rf,nuts2)) ] = YES;

    beta0_cur(nuts2,k,i) = beta0(year,nuts2,tf14,k,i);
    sd0_cur(nuts2,k,i)   = sd0(year,nuts2,tf14,k,i);

*   Sanitise the prior before it enters objPrior (both guard against CONOPT overflow):
*   - a prior cost share must be in [0,1]; THETA can exceed 1 when a farm's
*     relevant output is near zero (share = cost / relevant-output).
*   - THETA_SD can be ~1e-20 for a cell backed by 1-2 near-identical farms; the
*     term (beta-beta0)^2 / (2*sd)^2 then has a gradient ~1e15.
    beta0_cur(nuts2,k,i)$[ beta0_cur(nuts2,k,i) > 1 ]                          = 1;
    sd0_cur(nuts2,k,i)$[ beta0_cur(nuts2,k,i) AND sd0_cur(nuts2,k,i) < 0.05 ]  = 0.05;

    option kill = defCost;  option kill = coeffSum;
    option kill = objPrior;  option kill = objFit;  option kill = objTotal;

    option kill = beta;  option kill = e;
    option kill = zPrior;  option kill = zFit;  option kill = z;


    beta.L(nuts2,k,i) = beta0_cur(nuts2,k,i) ;

*   coeffSum already implies beta in [0,1]; make it explicit for the solver.
    beta.up(nuts2,k,i) = 1;
*   Implied range of the residual from beta in [0,1] and y >= 0
*   (c - sum_i y_i  <=  e  <=  c). Stating it helps CONOPT and cannot cut off
*   any point that defCost + the beta bounds already allow.
    e.lo(rf,k)$c(rf,k)       = c(rf,k) - SUM(i, y(rf,i));
    e.up(rf,k)$c(rf,k)       = c(rf,k);
    e.fx(rf,k)$[NOT c(rf,k)] = 0;


    solve HPD_InputAllocation using nlp minimizing z;


    report_cell(year,nuts0,nuts2,tf14,"diagnostics","modelStat","-")$nuts2_run(nuts2)
    = HPD_InputAllocation.modelStat;

    report_cell(year,nuts0,nuts2,tf14,"diagnostics","solveStat","-")$nuts2_run(nuts2)
             = HPD_InputAllocation.solveStat;

    report_cell(year,nuts0,nuts2,tf14,"diagnostics","objVal","-")$nuts2_run(nuts2)
             = z.l;

    report_cell(year,nuts0,nuts2,tf14,"diagnostics","zPrior","-")$nuts2_run(nuts2)
             = zPrior.l;

    report_cell(year,nuts0,nuts2,tf14,"diagnostics","zFit","-")$nuts2_run(nuts2)
             = zFit.l;

    report_cell(year,nuts0,nuts2,tf14,"diagnostics","okSolve","-")
             $(
                 nuts2_run(nuts2)
                 and
                 HPD_InputAllocation.solveStat = 1
                 and
                 (
                     HPD_InputAllocation.modelStat = 1
                     or HPD_InputAllocation.modelStat = 2
                 )
             ) = 1;



    report_cell(year,nuts0,nuts2,tf14,"beta0",k,i)$nuts2_run(nuts2)  = beta0_cur(nuts2,k,i);
    report_cell(year,nuts0,nuts2,tf14,"beta",k,i)$nuts2_run(nuts2)   = beta.l(nuts2,k,i);

    report_farm(rf,"beta","%RUN_YEAR%",k,i)$(actlvl(rf,i) ) = SUM(nuts2$fn2(rf,nuts2), beta.l(nuts2,k,i));
*and (sum(j, y(rf,j)*beta.l(k,j))) > 0

*   Recommended robust correction after estimation using beta.l
*and (sum(j, y(rf,j)*beta.l(k,j))
    report_farm(rf,"beta_corr","%RUN_YEAR%",k,i)$(actlvl(rf,i) > 0) =
       SUM(nuts2$fn2(rf,nuts2), beta.l(nuts2,k,i)) * c(rf,k)
       / ( sum(j, y(rf,j) * SUM(nuts2$fn2(rf,nuts2), beta.l(nuts2,k,j))) + epsDiv );

    report_farm(rf,"unit_cost","%RUN_YEAR%",k,i)$[actlvl(rf,i) AND c(rf,k)]     = SUM(nuts2$fn2(rf,nuts2), beta.l(nuts2,k,i)) * y(rf,i) / actlvl(rf,i);

*   We correct so that always the unit_cost times the activity level over all activities equals the observed costs
    report_farm(rf,"unit_cost_corr","%RUN_YEAR%",k,i)$[actlvl(rf,i) AND c(rf,k) AND NOT SAMEAS(k,"VALUE_ADDED") AND [SUM{j,actlvl(rf,j)*report_farm(rf,"unit_cost","%RUN_YEAR%",k,j)}]]     =
         report_farm(rf,"unit_cost","%RUN_YEAR%",k,i)* c(rf,k)/[SUM{j,actlvl(rf,j)*report_farm(rf,"unit_cost","%RUN_YEAR%",k,j)}] ;

    report_farm(rf,"outval","%RUN_YEAR%","all costs",i)$[actlvl(rf,i)]     = y(rf,i) ;
    report_farm(rf,"actlvl","%RUN_YEAR%","all costs",i)$[actlvl(rf,i)]     = actlvl(rf,i) ;
    report_farm(rf,"outval_ha","%RUN_YEAR%","all costs",i)$[actlvl(rf,i)]     = y(rf,i) / actlvl(rf,i);


    report_farm(rf,"residual","%RUN_YEAR%",k,"-")   = e.l(rf,k);


    report_farm(rf,"validation","%RUN_YEAR%",k,"obs_cost") = c(rf,k);
    report_farm(rf,"validation","%RUN_YEAR%","all costs","obs_cost") = SUM{k,c(rf,k)};

    report_farm(rf,"validation","%RUN_YEAR%",k,"est_cost") = SUM{i$actlvl(rf,i), actlvl(rf,i)*report_farm(rf,"unit_cost_corr","%RUN_YEAR%",k,i)} ;
    report_farm(rf,"validation","%RUN_YEAR%","all costs","est_cost") = SUM{[i,k]$[actlvl(rf,i) AND c(rf,k)], actlvl(rf,i)*report_farm(rf,"unit_cost_corr","%RUN_YEAR%",k,i)};


    report_farm(rf,"diagnostics","%RUN_YEAR%","all costs","okSolve") = 0;

    report_farm(rf,"diagnostics","%RUN_YEAR%","all costs","okSolve")
             $(
                 HPD_InputAllocation.solveStat = 1
                 and
                 (
                     HPD_InputAllocation.modelStat = 1
                     or HPD_InputAllocation.modelStat = 2
                 )
             ) = 1;




};


* @ Exporting results to a gdx file (outside the LOOP)
*----------------------------------------------------------------------------------------------------------
EXECUTE_UNLOAD "%OUTPUT_GDX%",
      report_cell,report_farm
  ;


