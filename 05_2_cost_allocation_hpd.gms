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
$  SET RUN_NUTS0 "EL"

$  SET RUN_YEAR  2020

$  SET RUN_NUTS2 "EL64"

$  SET RUN_TF14  "16"

$  SET HPD_DATA_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd_input_data.gdx"

$  SET OUTPUT_GDX "E:\iiasa_fadn\database\05_cost_allocation\results.EL.gdx"


$ENDIF.controlled


$GDXIN "%HPD_DATA_GDX%"

Sets
    year /%RUN_YEAR%/

    nuts0 /%RUN_NUTS0%/

    f(*)   farms
;


*-------------------------------
$ifThen.r NOT set RUN_NUTS2 AND not set RUN_TF14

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
option limrow=0, limcol=0;



*----------------------------------------------
$Else.r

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
    beta0_cur(k,i)
    sd0(year,nuts2,tf14,k,i)        "prior standard deviation of coefficient"
    sd0_cur(k,i)
    w(f)            "farm sampling weight"
    actlvl(f,i)     "observed activity level (ha, head, etc.) for unit cost recovery"
;

    y(f,i) = SUM{year,y_file(year,f,i)};
    c(f,k) = SUM{year,c_file(year,f,k)};
    beta0(year,nuts2,tf14,k,i) = beta0_file(year,nuts2,tf14,k,i) ;
    sd0(year,nuts2,tf14,k,i) =  sd0_file(year,nuts2,tf14,k,i);
    w(f) = SUM{year,w_file(year,f) };
    actlvl(f,i) = SUM{year,actlvl_file(year,f,i) };

Scalar
    lambdaFit       "relative weight on data-fit term" /0.0001/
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
    beta(k,i)       "estimated input-output coefficients"
    e_plus(f,k)          "equation residual"
    e_minus(f,k)
*    chat(f,k)       "estimated farm-level cost by input category"
*    unitCost(f,k,i) "estimated input cost per activity level"
*    betaCorr(f,k,i) "post-correction coefficient, farm specific"
*    unitCostCorr(f,k,i) "corrected unit input cost per activity level"
;

Variables
    zPrior          "prior penalty"
    zFit            "fit penalty"
    z               "total objective"
;

* ------------------------------------------------------------
* Equations
* ------------------------------------------------------------
Equations
    defCost(f,k)        "Leontief technology in value terms"
*    defChat(f,k)        "definition of estimated cost"
    coeffSum(i)         "sum of coefficients equals 1 due to value-added residual"
    objPrior            "prior component of HPD objective"
    objFit              "data-fit component of HPD objective"
    objTotal            "total objective"
*    defUnitCost(f,k,i)  "recover unit input cost per activity level"
;

* Equation (45): c_fk = sum_i y_fi * beta_ki + e_fk
defCost(rf,k)$[c(rf,k)]..
    c(rf,k) =E= sum{i$[y(rf,i) and beta0_cur(k,i)], y(rf,i)*beta(k,i)} + e_plus(rf,k) - e_minus(rf,k);

* Useful accounting identity for reported model outputs
*defChat(rf,k)$[c(rf,k)]..
*    chat(rf,k) =E= sum(i$[y(rf,i)], y(rf,i)*beta(k,i));

* Equation (46): for each activity, all cost shares incl. value added sum to 1
coeffSum(i)$[SUM{k$beta0_cur(k,i),1}]..
    sum(k$[beta0_cur(k,i)], beta(k,i)) =E= 1;

* HPD / normal prior penalty: minimize squared normalized deviation from prior means
objPrior..
    zPrior =E= sum((k,i)$[beta0_cur(k,i)], sqr((beta(k,i) - beta0_cur(k,i)) / (2*sd0_cur(k,i) + epsDiv)));

* Data fit penalty (weighted least squares on residuals)
objFit..
    zFit =E= sum((rf,k)$[c(rf,k)], w(rf)*{e_plus(rf,k) + e_minus(rf,k)});

objTotal..
    z =E= zPrior + lambdaFit*zFit;

* Equation (47): unit input cost per activity level
* xhat_fki = beta_ki * ( y_fi / activityLevel_fi )
*defUnitCost(rf,k,i)$(actlvl(rf,i) > 0)..
*    unitCost(rf,k,i) =E= beta(k,i) * y(rf,i) / actlvl(rf,i);

Model HPD_InputAllocation /
    defCost,
*    defChat,
    coeffSum,
    objPrior,
    objFit,
    objTotal,
*    defUnitCost
/;

* ------------------------------------------------------------
* Reporting
* ------------------------------------------------------------
Parameters
    report_cell(year,nuts0,nuts2,tf14,*,*,*) "report for the cell"
    report_farm(f,*,*,*) "report for the farm"

;


* ------------------------------------------------------------
* Solver notes
* ------------------------------------------------------------
* The model is quadratic and smooth. QCP may work when the generated form is recognized
* as convex by the solver. Otherwise use NLP. CONOPT/IPOPT are typical choices.
* If you prefer, you can estimate beta first and compute correction afterwards in a
* second step from saved beta.l values.


LOOP{ year_nuts0_nuts2_tf14(year,nuts0,nuts2,tf14),



    put_utility 'log' /
        'Solving HPD_InputAllocation for year=' year.tl
        ', nuts0=' nuts0.tl
        ', nuts2=' nuts2.tl
        ', tf14=' tf14.tl;



    rf(f)$[year_f_nuts0_nuts2_tf14(year,f,nuts0,nuts2,tf14)] = YES;
    beta0_cur(k,i)   = beta0(year,nuts2,tf14,k,i);
    sd0_cur(k,i) = sd0(year,nuts2,tf14,k,i);

    option kill = defCost;  option kill = coeffSum;
    option kill = objPrior;  option kill = objFit;  option kill = objTotal;

    option kill = beta;  option kill = e_plus;  option kill = e_minus;
    option kill = zPrior;  option kill = zFit;  option kill = z;


    beta.L(k,i) = beta0_cur(k,i) ;

    solve HPD_InputAllocation using nlp minimizing z;



    report_cell(year,nuts0,nuts2,tf14,"beta0",k,i)  = beta0_cur(k,i);
    report_cell(year,nuts0,nuts2,tf14,"beta",k,i)  = beta.l(k,i);

    report_farm(rf,"beta",k,i) = beta.l(k,i);

*   Recommended robust correction after estimation using beta.l
    report_farm(rf,"beta_corr",k,i)$((sum(j, y(rf,j)*beta.l(k,j))) > 0) =
       beta.l(k,i) * c(rf,k) / (sum(j, y(rf,j)*beta.l(k,j)) + epsDiv);

    report_farm(rf,"unit_cost",k,i)$[actlvl(rf,i)]     = beta.l(k,i) * y(rf,i) / actlvl(rf,i);
    report_farm(rf,"unit_cost_corr",k,i)$[actlvl(rf,i)]     = report_farm(rf,"beta_corr",k,i)* y(rf,i) / actlvl(rf,i);

*    report_farm(rf,"residual",k,"-")   = e.l(rf,k);




};


* @ Exporting results to a gdx file (outside the LOOP)
*----------------------------------------------------------------------------------------------------------
EXECUTE_UNLOAD "%OUTPUT_GDX%",
      report_cell,report_farm
  ;


