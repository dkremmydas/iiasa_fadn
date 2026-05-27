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

*  The script loops over all NUTS2 combinations for a NUTS0 and a YEAR
*  If you explictly define a RUN_NUTS2, it will run only for this NUTS2

* NUTS2, NUTS3
$  SET RUN_NUTS0 "EL"

*$  SET RUN_NUTS2 "EL61"

$  SET RUN_YEAR  "2020"

$  SET HPD_DATA_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd_input_data_new_approach.gdx"

$  SET OUTPUT_GDX "E:\iiasa_fadn\database\05_cost_allocation\results_new_approach.EL.gdx"


$ENDIF.controlled


$GDXIN "%HPD_DATA_GDX%"

Sets
    year /%RUN_YEAR%/

    nuts0 /%RUN_NUTS0%/

    f(*)   farms
;

alias(f,f1,f2);


*-------------------------------
$ifThen.r NOT set RUN_NUTS2

SETs nuts2(*);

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


    k   "input categories"
$   LOAD k

    k_yield(k) "the input categories that are relevant for yield intensity"
$   LOAD k_yield

    i   "crops"
$   LOAD i

    year_nuts0_nuts2_tf14(year,nuts0,nuts2,tf14)
$   LOAD year_nuts0_nuts2_tf14

    year_f_nuts0_nuts2_tf14(year,f,nuts0,nuts2,tf14)
$   LOAD year_f_nuts0_nuts2_tf14

    year_f_nuts2(year,f,nuts2)
$   LOAD year_f_nuts2
;


Alias (i,i1,i2);


Parameters
    y_file(year,f,i)          "output value of activity i on farm f"
$   LOAD y_file=y

    c_file(year,f,k)          "observed farm-level cost for input category k"
$   LOAD c_file=c

    output_value_file(year,f,i)     "observed output value (eur.)"
$   LOAD output_value_file=output_value
;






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
    lambdaFit       "relative weight on data-fit term" /0.000/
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
    v_cost_ha(f,k,i)                  "estimated cost per hectare of farm-f for cost category-k for crop-i (eur/ha)"

;

Variables
    v_obj                             "the value of the objective"
    v_obj_f                           "the value of the objective for each farm"
    v_dist_cost_value_share(f,i)      "for crop-i: the distance of the total cost share from the output value share"
;

* ------------------------------------------------------------
* Equations
* ------------------------------------------------------------
Equations
    e_obj                             "The objective function"
    e_obj_f(f)                        "The objective function for each farm"
    e_cost_precedence(f,k,i1,i2)      "The ratio of costs per ha for crop1 and crop2 (when these two crops belong to a different cost precedence) have a threshold"      
    e_fadn_obs_cost(f,k)              "The constraint that the observed cost must equal the estimated"
    e_crop_intensity(f1,f2,k,q1,q2)   "The constraint that crops of higher yield should have higher cost per hectare (for certain cost categories)"
    e_cost_less_outval(f,i)           "The constraint that for each crop, the estimated total cost cannot be higher than the output value (we have already removed observations that this is not the case)"
;



Model HPD_InputAllocation;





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

    option kill = beta;  option kill = e;
    option kill = zPrior;  option kill = zFit;  option kill = z;


    beta.L(k,i) = beta0_cur(k,i) ;

    solve HPD_InputAllocation using nlp minimizing z;



    report_cell(year,nuts0,nuts2,tf14,"beta0",k,i)  = beta0_cur(k,i);
    report_cell(year,nuts0,nuts2,tf14,"beta",k,i)  = beta.l(k,i);

    report_farm(rf,"beta","%RUN_YEAR%",k,i)$(actlvl(rf,i) and (sum(j, y(rf,j)*beta.l(k,j))) > 0) = beta.l(k,i);

*   Recommended robust correction after estimation using beta.l
    report_farm(rf,"beta_corr","%RUN_YEAR%",k,i)$(actlvl(rf,i) and (sum(j, y(rf,j)*beta.l(k,j))) > 0) =
       beta.l(k,i) * c(rf,k) / (sum(j, y(rf,j)*beta.l(k,j)) + epsDiv);

    report_farm(rf,"unit_cost","%RUN_YEAR%",k,i)$[actlvl(rf,i)]     = report_cell(year,nuts0,nuts2,tf14,"beta",k,i) * y(rf,i) / actlvl(rf,i);
    report_farm(rf,"unit_cost_corr","%RUN_YEAR%",k,i)$[actlvl(rf,i)]     = report_farm(rf,"beta_corr","%RUN_YEAR%",k,i)* y(rf,i) / actlvl(rf,i);

    report_farm(rf,"residual","%RUN_YEAR%",k,"-")   = e.l(rf,k);




};


* @ Exporting results to a gdx file (outside the LOOP)
*----------------------------------------------------------------------------------------------------------
EXECUTE_UNLOAD "%OUTPUT_GDX%",
      report_cell,report_farm
  ;


