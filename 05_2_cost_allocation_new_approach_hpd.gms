$ONTEXT

@Purpose:   Estimate the technological input-output coefficients with HPD

@Details:

This GAMS script estimates technological input-output coefficients by allocating
observed farm-level input costs to crop activities. The model uses the
Highest Posterior Density (HPD) logic to recover crop-specific cost-per-hectare
estimates while respecting observed farm totals, output-value shares, crop-cost
precedence rules, yield-intensity assumptions, and agronomic restrictions.

The objective minimizes the distance between the estimated crop cost share and
the observed crop output-value share.

The connstraints are:
-  Farm-Level Cost Recovery:  For each farm and input category, the sum of
estimated crop-level costs must equal the observed farm-level cost

- Cost Cannot Exceed Output Value: For each farm and crop, total estimated
input cost should not exceed the crop output value

- Cost Precedence Constraint: If crop i1 belongs to a higher cost group than
crop i2, its estimated cost per hectare must be higher

- Crop Intensity Constraint: For selected input categories, higher-yield farms
must have higher estimated cost per hectare than lower-yield farms for the
same crop

- Rainfed Water-Cost Constraint: Rainfed activities should not receive
irrigation water costs


The script is designed to run for a selected year, NUTS0 country, and optionally
a specific NUTS2 region. If no NUTS2 region is specified, the script loops over
all NUTS2 regions available for the selected country and year.


@Author:    Dimitrios Kremmydas

@Creation:  22/Apr/2026

$OFFTEXT


* @ Control script externaly
*----------------------------------------------------------------------------------------------------------

$IFTHENI.controlled NOT %CONTROLLED% == "1"

*  The script loops over all NUTS2 combinations for a NUTS0 and a YEAR
*  If you explictly define a RUN_NUTS2, it will run only for this NUTS2

* The NUTS0 to run
$  SET RUN_NUTS0 "EL"

*  If you want to run for a specific running cell, define it here. Otherwise, the script will loop over all RCELLS of the selected NUTS0 and YEAR
$  SET RUN_CELL "2020_EL64_tf8=1"

*  Which year to run.
$  SET RUN_YEAR  "2020"

*  The distance type, L1 or L2 for the objective function
$  SET DIST_TYPE "L2"

*  the path to the input data gdx file (prepared by 05_1_cost_allocation_new_approach_prepare_data.R)
$  SET HPD_DATA_GDX "E:\iiasa_fadn\database\05_cost_allocation\hpd_input_data_new_approach.gdx"

*  the path to the output gdx file (results). better name it with the year and the NUTS0 and NUTS2 (if defined)
$  SET OUTPUT_GDX "E:\iiasa_fadn\database\05_cost_allocation\results_test.EL41.2020.L1.gdx"


$ENDIF.controlled



$SET  TRANS_EXP_COEF -1

$SET  WEIGHT_DIST 10
$SET  WEIGHT_INTENSITY 0.01
$SET  WEIGHT_RAINFED 0.01
$SET  WEIGHT_UPPER 0.01
$SET  WEIGHT_OUTVAL 0.01
$SET  WEIGHT_PRECENDENCE 0.01




$GDXIN "%HPD_DATA_GDX%"

Sets
    year /%RUN_YEAR%/

    nuts0 /%RUN_NUTS0%/

    f(*)   "farms"

    rf(f)  "the farms of the current run"
;
alias(f,f1,f2);
alias(rf,rf1,rf2);




*-------------------------------
$ifThen.r NOT set RUN_CELL

SETs rcell(*);


$     onEmbeddedCode  Python:
         input_file = r"%HPD_DATA_GDX%".replace("\\","/")
         ws = GamsWorkspace()
         dbin = ws.add_database_from_gdx(input_file)
         year_nuts0_rcell_f = [ [rec.keys[0],rec.keys[1],rec.keys[2],rec.keys[3]] for rec in dbin["year_nuts0_rcell_f"]  ]

         rcell = list(set(t[2] for t in year_nuts0_rcell_f if t[0]=='%RUN_YEAR%' and t[1]=='%RUN_NUTS0%'))
         f = list(set(t[3] for t in year_nuts0_rcell_f if t[0]=='%RUN_YEAR%' and t[1]=='%RUN_NUTS0%'))

         gams.set("rcell",rcell);
         gams.set("f",f);
$     offEmbeddedCode rcell f

*In this case we are not debugging, so no need to show many things in the lst
option limrow=0, limcol=0;



*----------------------------------------------
$Else.r

SET  rcell /"%RUN_CELL%"/;

$     onEmbeddedCode  Python:
         input_file = r"%HPD_DATA_GDX%".replace("\\","/")
         ws = GamsWorkspace()
         dbin = ws.add_database_from_gdx(input_file)
         year_nuts0_rcell_f = [ [rec.keys[0],rec.keys[1],rec.keys[2],rec.keys[3]] for rec in dbin["year_nuts0_rcell_f"]  ]

         f = [t[3] for t in year_nuts0_rcell_f if t[2]=='%RUN_CELL%']

         gams.set("f",f);
$     offEmbeddedCode f


option limrow=999, limcol=999;

$endif.r




SET rf(f) 'the farms to run';


SETS


    k   "input categories"
$   LOAD k

    i   "crops"
$   LOAD i

    i_hfuels(i) "crops under glass"
$   LOAD i_hfuels

    rainfed_file(year,f,i) "farms-activities that are rainfed"
$   LOAD rainfed_file


    year_rcell(year,rcell)
$   LOAD year_rcell

    year_nuts0_rcell(year,nuts0,rcell)
$   LOAD year_nuts0_rcell

    year_rcell_f(year,rcell,f)
$   LOAD year_rcell_f

    year_nuts0_rcell_f(year,nuts0,rcell,f)
$   LOAD year_nuts0_rcell_f

    cost_group_q "the quantiles of the cost groups"
$   LOAD cost_group_q
;

   alias(cost_group_q,cost_group_q1,cost_group_q2);
   alias (i,i1,i2);


Parameters
    obs_outval_file(year,f,i)      "output value of activity i on farm f"
$   LOAD obs_outval_file

    obs_cost_file(year,f,k)        "observed farm-level cost for input category k"
$   LOAD obs_cost_file

    obs_actlvl_file(year,f,i)    "observed activity level (ha)"
$   LOAD obs_actlvl_file

    upper_bound_cost_ha(f)   "the upper bound on the cost per hectare"
$   LOAD upper_bound_cost_ha

*    trans_outval_share_file(year,f,i) "The transformed outval share)"
*$   LOAD trans_outval_share_file
;

*tmp1[,TO.share.trans.exp:=1-exp(CONFIG$trans_exp_param*TO.share)]
*tmp1[,TO.share.trans:=TO.share.trans.exp/sum(TO.share.trans.exp), by=.(ID, YEAR)]

PARAMETER obs_outval_share_file(year,f,i);
obs_outval_share_file(year,f,i) = obs_outval_file(year,f,i)/SUM{i1,obs_outval_file(year,f,i1)} ;


PARAMETER trans_outval_share_file_1(year,f,i);
trans_outval_share_file_1(year,f,i)$[obs_outval_file(year,f,i)] =
         1 - exp{ %TRANS_EXP_COEF%*obs_outval_share_file(year,f,i)  } ;

PARAMETER trans_outval_share_file(year,f,i);
trans_outval_share_file(year,f,i)$[trans_outval_share_file_1(year,f,i)] =
         trans_outval_share_file_1(year,f,i)/SUM{i1,trans_outval_share_file_1(year,f,i1)};




SET cost_precedence_file(year,f,i,k,cost_group_q) ;
$   LOAD cost_precedence_file


SET crop_intensity_ks(k) "The costs that ar relevant for crop intensity";
$   LOAD crop_intensity_ks


SET yield_q;
$   LOAD yield_q

alias(yield_q,yield_q1,yield_q2);

SET crop_intensity_file(year,f,rcell,i,k,yield_q);
$   LOAD crop_intensity_file






* Example input categories:
*   seed, nitf, plap, cspe, wgss, cntr, fuls, lvoth, lvet, valueAdded

Parameters
    obs_cost(f,k)       "observed farm-level cost for input category k"
    obs_actlvl(f,i)     "observed activity level (ha, head, etc.) for unit cost recovery"
    obs_outval(f,i)     "observed output value (eur) for crop-i"
    trans_outval_share(f,i) "The transformed outval share"

    cost_precedence(f,k,i1,i2)  "At least x% higher the cost/ha of crop-i1 than crop-i2. This is because we assume that for certain cost categories, some crops are more intensive than for others. We apply this only to crops of same intensity"

    crop_intensity(f1,f2,k,i)  "At least x% higher the cost /ha of farm1 than farm2. This is becuase farm1 belongs to a higher yield class than farm2 for the same crop-i"
;

Set    rainfed(f,i)   "rainfed activities per farm"  ;



    obs_outval(f,i) = SUM{year,obs_outval_file(year,f,i)};
    obs_cost(f,k) = SUM{year,obs_cost_file(year,f,k)};
    obs_actlvl(f,i) = SUM{year,obs_actlvl_file(year,f,i) };
    trans_outval_share(f,i) = SUM{year,trans_outval_share_file(year,f,i)};

    rainfed(f,i)$[sum{year,rainfed_file(year,f,i)}] = YES;


SCALAR cost_precedence_differential_1 "The differential when the cost groups have one group distance" /1.1/;
SCALAR cost_precedence_differential_2 "The differential when the cost groups have two groups distance"  /1.3/;

    LOOP{ [year,cost_group_q1,cost_group_q2]$[{ord(cost_group_q2)-ord(cost_group_q1)}=1],

        cost_precedence(f,k,i1,i2)$[

           cost_precedence_file(year,f,i1,k,cost_group_q1)
           AND
           cost_precedence_file(year,f,i2,k,cost_group_q2)
           AND
           ord(i2)>ord(i1)

        ] = cost_precedence_differential_1;

    };

    LOOP{ [year,cost_group_q1,cost_group_q2]$[{ord(cost_group_q2)-ord(cost_group_q1)}=2],

        cost_precedence(f,k,i1,i2)$[

           cost_precedence_file(year,f,i1,k,cost_group_q1)
           AND
           cost_precedence_file(year,f,i2,k,cost_group_q2)
           AND
           ord(i2)>ord(i1)

        ] = cost_precedence_differential_2;

    };



SCALAR crop_intensity_differential_1 "the differential when the crops differ by one yield quantile" /1.1/;
SCALAR crop_intensity_differential_2 "the differential when the crops differ by two yield quantile" /1.3/;

    LOOP{ [year,rcell,yield_q1,yield_q2]$[{ord(yield_q2)-ord(yield_q1)}=1],

        crop_intensity(f1,f2,k,i)$[

           crop_intensity_file(year,f1,rcell,i,k,yield_q1)
           AND
           crop_intensity_file(year,f2,rcell,i,k,yield_q2)
*           AND
*           ord(f1)>ord(f2)

        ] = crop_intensity_differential_1;

    } ;

    LOOP{ [year,rcell,yield_q1,yield_q2]$[{ord(yield_q2)-ord(yield_q1)}=2],

        crop_intensity(f1,f2,k,i)$[

           crop_intensity_file(year,f1,rcell,i,k,yield_q1)
           AND
           crop_intensity_file(year,f2,rcell,i,k,yield_q2)
*           AND
*           ord(f1)>ord(f2)

        ] = crop_intensity_differential_2;

    } ;






* ------------------------------------------------------------
* Variables
* ------------------------------------------------------------
Positive Variables

    v_cost_ha(k,i)                  "estimated cost per hectare of farm-f for cost category-k for crop-i (eur/ha)"
 
*   residuals
    v_crop_intensity_slack(f1,f2,k,i) "the allowed slack for the crop intesntiy constraint"

    v_cost_precedence_slack(f,k,i1,i2) "the allowed slack for the crop precedence constraint"

    v_rainfed_slack(f,i)  "The allowed slack for the rainfed constraint"

    v_cost_ha_slack(f,i,k)  "The allowed slack of the upper bound"

    v_cost_less_outval_slack(f,i) "The allowed slack for the output value"

$   iftheni.dist %DIST_TYPE%=="L1"

    v_cost_ha_res_up(f,k,i)            "the residual of the cost per hectare  in the farm level"
    v_cost_ha_res_down(f,k,i)            "the residual of the cost per hectare  in the farm level"

$   endif.dist


;

Variables
    v_obj                             "the value of the objective"
    v_obj_f(f)                        "the value of the objective for each farm"
    v_dist_cost_value_share(f,i)      "for crop-i: the distance of the total cost share from the output value share"


$   iftheni.dist %DIST_TYPE%=="L2"

    v_cost_ha_res(f,k,i)            "the residual of the cost per hectare  in the farm level"

$   endif.dist


;

* ------------------------------------------------------------
* Equations
* ------------------------------------------------------------
Equations
    e_obj                             "The objective function"
    e_obj_f(f)                        "The objective function for each farm"
    e_dist_cost_value_share(f,i)      "for crop-i: the distance of the total cost share from the output value share"
    e_fadn_obs_cost(f,k)              "The constraint that the observed cost must equal the estimated"
    e_cost_precedence(f,k,i1,i2)      "The ratio of costs per ha for crop1 and crop2 (when these two crops belong to a different cost precedence) have a threshold"
    e_crop_intensity(f1,f2,k,i)       "The constraint for any pair of farms, the crop of one farm that belongs to a higher yield group should have higher cost per hectare than the farm for which the same cr pbelongs to a lower yield group. This is applied only to certain cost categories."
    e_cost_less_outval(f,i)           "The constraint that for each crop, the estimated total cost cannot be higher than the output value (we have already removed observations that this is not the case)"
    e_rainfed(f,i)                    "Non-irrigated arable crops should not have water costs"
    e_ug_hfuels(f)                    "If there are crops under glass, they take all the hfuels cost"
    e_upper_cost_ha(f,i,k)            "The upper bound of the cost per hectare"
;



$  iftheni.dist %DIST_TYPE%=="L2"

         e_dist_cost_value_share(rf,i)$[obs_actlvl(rf,i)]..   v_dist_cost_value_share(rf,i)
                                 =E=
                                 [SUM{k$[obs_cost(rf,k)], obs_actlvl(rf,i)*v_cost_ha(rf,k,i)}/SUM{k, obs_cost(rf,k)}] - trans_outval_share(rf,i)  ;

         e_obj_f(rf).. v_obj_f(rf) =E= SUM(i$[obs_actlvl(rf,i)], power(v_dist_cost_value_share(rf,i),2));

$  elseif.dist %DIST_TYPE%=="L1"

        e_dist_cost_value_share(rf,i)$[obs_actlvl(rf,i)]..   v_dist_up(rf,i)-v_dist_down(rf,i)
                                 =E=
                                 [SUM{k$[obs_cost(rf,k)], obs_actlvl(rf,i)*v_cost_ha(rf,k,i)}/SUM{k, obs_cost(rf,k)}] - trans_outval_share(rf,i)  ;

        e_obj_f(rf).. v_obj_f(rf) =E= SUM(i$[obs_actlvl(rf,i)], v_dist_up(rf,i)+v_dist_down(rf,i));

$  else.dist

$ abort "Invalid distance type. Please set DIST_TYPE to either L1 or L2"

$  endif.dist




e_obj.. v_obj =e=    %WEIGHT_DIST%*SUM{rf, v_obj_f(rf)}
                  +  %WEIGHT_INTENSITY%*SUM{[rf1,rf2,k,i]$crop_intensity(rf1,rf2,k,i),v_crop_intensity_slack(rf1,rf2,k,i)}/SUM{[rf1,rf2,k,i]$crop_intensity(rf1,rf2,k,i),1}
                  +  %WEIGHT_RAINFED%*SUM{[rf,i]$[obs_actlvl(rf,i)], v_rainfed_slack(rf,i)}
                  +  %WEIGHT_UPPER%*SUM{[rf,i,k]$[obs_cost(rf,k) AND obs_actlvl(rf,i) ],v_cost_ha_slack(rf,i,k) }
                  +  %WEIGHT_OUTVAL%*SUM{[rf,i]$[obs_actlvl(rf,i)],v_cost_less_outval_slack(rf,i)}
                  +  %WEIGHT_PRECENDENCE%*SUM{[rf,k,i1,i2]$[cost_precedence(rf,k,i1,i2)], v_cost_precedence_slack(rf,k,i1,i2)}
;

e_fadn_obs_cost(rf,k)..   SUM{i, obs_actlvl(rf,i)*v_cost_ha(rf,k,i)} =E= obs_cost(rf,k);

e_cost_precedence(rf,k,i1,i2)$[ cost_precedence(rf,k,i1,i2) ]..

         v_cost_ha(rf,k,i2)  =G= cost_precedence(rf,k,i1,i2)* v_cost_ha(rf,k,i1) - v_cost_precedence_slack(rf,k,i1,i2)
;

e_crop_intensity(rf1,rf2,k,i)$[  crop_intensity(rf1,rf2,k,i) ]..

         v_cost_ha(rf1,k,i)  =G=  crop_intensity(rf1,rf2,k,i)* v_cost_ha(rf2,k,i) -  v_crop_intensity_slack(rf1,rf2,k,i)

;



e_cost_less_outval(rf,i)$[ obs_actlvl(rf,i) ]..

       obs_actlvl(rf,i)*SUM{k$[obs_cost(rf,k)],v_cost_ha(rf,k,i)} =L= obs_outval(rf,i) + v_cost_less_outval_slack(rf,i)

;


e_upper_cost_ha(rf,i,k)$[obs_cost(rf,k) AND obs_actlvl(rf,i) ]..

   v_cost_ha(rf,k,i) =L= upper_bound_cost_ha(rf) + v_cost_ha_slack(rf,i,k)
;


e_rainfed(rf,i)$[rainfed(rf,i) AND obs_actlvl(rf,i) ]..

   v_cost_ha(rf,'IWATR_V',i) =L= 0 + v_rainfed_slack(rf,i)
;



e_ug_hfuels(rf)$[obs_cost(rf,'IHFULS_V') AND SUM{i_hfuels,obs_actlvl(rf,i_hfuels)}]..

   SUM{i_hfuels$[ obs_actlvl(rf,i_hfuels)],
    obs_actlvl(rf,i_hfuels)*v_cost_ha(rf,'IHFULS_V',i_hfuels)
   }
   =G=
   obs_cost(rf,'IHFULS_V')


;


Model HPD_InputAllocation /
         e_obj
         e_obj_f
         e_dist_cost_value_share
         e_fadn_obs_cost
         e_cost_precedence
         e_crop_intensity
         e_cost_less_outval
         e_upper_cost_ha
         e_rainfed
         e_ug_hfuels
/;




* ------------------------------------------------------------
* Solving
* ------------------------------------------------------------
Parameters
    report_farm(f,year,*,*,*,*) "farm-level report"
    report_model(year,rcell,*) "model-level diagnostics"
;

option lp=cplex;
option nlp=conopt4;
option qcp=conopt4;


* ------------------------------------------------------------
* Solver notes
* ------------------------------------------------------------
* The model is quadratic and smooth. QCP may work when the generated form is recognized
* as convex by the solver. Otherwise use NLP. CONOPT/IPOPT are typical choices.
* If you prefer, you can estimate beta first and compute correction afterwards in a
* second step from saved beta.l values.


display year_rcell;

LOOP{ year_rcell(year,rcell),



    put_utility 'log' /
        'Solving HPD_InputAllocation for year=' year.tl
        ', rcell=' rcell.tl;


    rf(f) = NO;
    rf(f)$[year_rcell_f(year,rcell,f)] = YES;


    option kill=v_cost_ha; option kill=v_crop_intensity_slack; option kill=v_rainfed_slack;
    option kill=v_cost_ha_slack; option kill=v_cost_less_outval_slack; option kill=v_obj;
    option kill=v_obj_f; option kill=v_dist_cost_value_share; option kill=e_obj;
    option kill=e_obj_f; option kill=e_dist_cost_value_share; option kill=e_fadn_obs_cost;
    option kill=e_cost_precedence; option kill=e_crop_intensity; option kill=e_cost_less_outval;
    option kill=e_rainfed; option kill=e_upper_cost_ha; option kill=e_ug_hfuels;

    v_cost_ha.L(rf,k,i)$[obs_cost(rf,k) AND obs_actlvl(rf,i) ] = obs_cost(rf,k)*trans_outval_share(rf,i) ;

    HPD_InputAllocation.scaleopt = 1;

$  iftheni.dist %DIST_TYPE%=="L2"
        solve HPD_InputAllocation using nlp minimizing v_obj;

$  elseif.dist %DIST_TYPE%=="L1"
        solve HPD_InputAllocation using lp minimizing v_obj;

$  endif.dist




    report_farm(rf,year,k,i,"estimated","cost_ha")$[obs_actlvl(rf,i) AND obs_cost(rf,k)] = v_cost_ha.l(rf,k,i);
    report_farm(rf,year,k,i,"estimated","total_cost")$[obs_actlvl(rf,i) AND obs_cost(rf,k)] = obs_actlvl(rf,i) * v_cost_ha.l(rf,k,i);

    report_farm(rf,year,"all_costs",i,"estimated","total_cost") = SUM{k, obs_actlvl(rf,i) * v_cost_ha.l(rf,k,i)};
    report_farm(rf,year,"all_costs",i,"estimated","total_cost_share") = {SUM{k, obs_actlvl(rf,i) * v_cost_ha.l(rf,k,i)}}/SUM{k,obs_cost(rf,k)};

    report_farm(rf,year,"all costs",i,"observed","activity_level")$obs_actlvl(rf,i) = obs_actlvl(rf,i);
    report_farm(rf,year,"all costs",i,"observed","outval")$obs_outval(rf,i) = obs_outval(rf,i);
    report_farm(rf,year,"all cost",i,"observed","outval_share")$obs_outval(rf,i) = obs_outval(rf,i)/SUM{i1,obs_outval(rf,i1)};

    report_farm(rf,year,"all_costs",i,"diagnostic","trgt_outvalue_share")$obs_outval(rf,i) = trans_outval_share(rf,i);
    report_farm(rf,year,"all_costs",i,"diagnostic","cost_value_share_distance")$obs_actlvl(rf,i) = v_dist_cost_value_share.l(rf,i);

    report_farm(rf,year,k,i,"slack","upper_cost_ha")$[obs_actlvl(rf,i) AND obs_cost(rf,k)] = v_cost_ha_slack.l(rf,i,k);
    report_farm(rf,year,k,i,"slack","cost_less_outval")$obs_actlvl(rf,i) = v_cost_less_outval_slack.l(rf,i);
    report_farm(rf,year,k,i,"slack","rainfed_water")$rainfed(rf,i) = v_rainfed_slack.l(rf,i);
    report_farm(rf,year,k,i,"slack","crop_intensity")$[SUM{rf2,crop_intensity(rf,rf2,k,i)}] = SUM{rf2,v_crop_intensity_slack.L(rf,rf2,k,i)};
    report_farm(rf,year,k,i,"slack","cost_precedence")$[SUM{i2,cost_precedence(rf,k,i,i2)}] = SUM{i2,v_cost_precedence_slack.L(rf,k,i,i2)};


    report_model(year,rcell,"dist_type_%DIST_TYPE%") = 1;
    report_model(year,rcell,"model_status") = HPD_InputAllocation.modelstat;
    report_model(year,rcell,"solve_status") = HPD_InputAllocation.solvestat;
    report_model(year,rcell,"number_of_farms") = SUM{rf,1};
    report_model(year,rcell,"objective_value") = v_obj.l;

    report_model(year,rcell,"obj_dist") = %WEIGHT_DIST%*SUM{rf, v_obj_f.L(rf)}   ;
    report_model(year,rcell,"obj_intensity") = %WEIGHT_INTENSITY%*SUM{[rf1,rf2,k,i]$crop_intensity(rf1,rf2,k,i),v_crop_intensity_slack.L(rf1,rf2,k,i)}  ;
    report_model(year,rcell,"obj_rainfed") = %WEIGHT_RAINFED%*SUM{[rf,i]$[obs_actlvl(rf,i)], v_rainfed_slack.L(rf,i)};
    report_model(year,rcell,"obj_upper") = %WEIGHT_UPPER%*SUM{[rf,i,k]$[obs_cost(rf,k) AND obs_actlvl(rf,i) ],v_cost_ha_slack.L(rf,i,k) } ;
    report_model(year,rcell,"obj_outval") = %WEIGHT_OUTVAL%*SUM{[rf,i]$[obs_actlvl(rf,i)],v_cost_less_outval_slack.L(rf,i)} ;
    report_model(year,rcell,"obj_precedence") = %WEIGHT_PRECENDENCE%*SUM{[rf,k,i1,i2]$[cost_precedence(rf,k,i1,i2)], v_cost_precedence_slack.L(rf,k,i1,i2)}   ;




    report_model(year,rcell,"res_used")       = HPD_InputAllocation.resusd;
    report_model(year,rcell,"iterations")     = HPD_InputAllocation.iterusd;
    report_model(year,rcell,"nodes_used")     = HPD_InputAllocation.nodusd;




};


* @ Exporting results to a gdx file (outside the LOOP)
*----------------------------------------------------------------------------------------------------------
EXECUTE_UNLOAD "%OUTPUT_GDX%",
      report_farm,report_model
      obs_outval_share_file,trans_outval_share,trans_outval_share_file_1,trans_outval_share_file
  ;


