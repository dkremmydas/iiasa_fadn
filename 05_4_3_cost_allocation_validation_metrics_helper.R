#' ------------------------------------------------------------------------------
#' Recompute helper for comparison.md sections 4.1-4.4 and 4.6. Reads the
#' _report_5_4_3_compare_all_methods.xlsx workbook written by 05_4_3 and prints the
#' cross-method agreement metrics (median ratio, median |log ratio|, within 2x,
#' Pearson-log / Spearman, ratio-to-Wheat structure). Writes nothing.
#'
#' Run from code/ with no arguments; override with database_dir=... /
#' load_folder=05_cost_allocation.0N for a baseline run, or pass the workbook path
#' as a bare argument.
#'
#' Author: Dimitrios Kremmydas
#' ------------------------------------------------------------------------------

suppressMessages({ library(data.table); library(ifmcapRtools) })
options(width = 230, scipen = 999)

CONFIG = list(
  database_dir = "E:/iiasa_fadn/database",
  load_folder  = "05_cost_allocation",
  report_file  = "validation/_report_5_4_3_compare_all_methods.xlsx"
)
CONFIG = ifmcapRtools::resolve_config(CONFIG, env_vars = list(database_dir = "IIASA_FADN_DATABASE_DIR"))

rep = file.path(CONFIG$database_dir, CONFIG$load_folder, CONFIG$report_file)
pos_args = commandArgs(TRUE)[!grepl("=", commandArgs(TRUE))]   # back-compat: bare workbook-path arg
if (length(pos_args)) rep = pos_args[1]
cat("REPORT:", rep, "\n\n")

grab <- function(sheet, title) {
  m <- as.matrix(openxlsx::read.xlsx(rep, sheet=sheet, colNames=FALSE, skipEmptyRows=FALSE))
  s <- which(!is.na(m[,1]) & m[,1]==title); hdr <- m[s+1,]; keep <- which(!is.na(hdr)); i <- s+2; out <- list()
  while (i<=nrow(m)) { r <- m[i,keep]; if (all(is.na(r)|r=="")) break; out[[length(out)+1]] <- r; i <- i+1 }
  d <- as.data.table(do.call(rbind,out)); setnames(d, as.character(hdr[keep])); d[] }
num <- function(x) suppressWarnings(as.numeric(x))
N0 <- grab("COMPARISON","Per NUTS0 (mean of quantiles)"); EU <- grab("COMPARISON","EU level (mean of quantiles)")
RAW <- grab("COMPARISON","Raw data"); RAW[, cost.ha := num(cost.ha)]
for (m in c("benchmark","chatgpt2020","chatgpt2024","felicity","hpd","outval.share")) { N0[,(m):=num(get(m))]; EU[,(m):=num(get(m))] }

ag <- function(D, est, ref, by="input.txt") {
  d <- D[is.finite(get(est)) & is.finite(get(ref)) & get(est)>0 & get(ref)>0]
  d[, `:=`(r=get(est)/get(ref), le=log(get(est)/get(ref)))]
  f <- function(sd) list(n=nrow(sd), med_ratio=round(median(sd$r),2), med_abs_lerr=round(median(abs(sd$le)),2),
      w2x=round(mean(sd$r>0.5 & sd$r<2),2),
      pearson_log=if (nrow(sd)>3 && sd(log(sd[[est]]))>0 && sd(log(sd[[ref]]))>0) round(cor(log(sd[[est]]),log(sd[[ref]])),2) else NA_real_,
      spearman=if (nrow(sd)>3) round(suppressWarnings(cor(sd[[est]],sd[[ref]],method="spearman")),2) else NA_real_)
  if (length(by)) d[, c(list(est=est,ref=ref), f(.SD)), by=by] else d[, c(list(est=est,ref=ref), f(.SD))]
}
sh <- function(D, ref, lbl) {
  cat("\n=====", lbl, "=====\n- by input:\n")
  print(rbindlist(lapply(c("hpd","felicity","outval.share"), function(m) ag(D,m,ref)), fill=TRUE))
  cat("- pooled (3 inputs, excl total):\n")
  D2 <- D[input.txt != "All estimated costs"]
  print(rbindlist(lapply(c("hpd","felicity","outval.share"), function(m) ag(D2,m,ref,by=NULL)), fill=TRUE))
}
sh(N0,"benchmark","LEVELS vs BENCHMARK -- NUTS0")
sh(N0,"chatgpt2020","LEVELS vs CHATGPT-2020 -- NUTS0 (primary)")
sh(N0,"chatgpt2024","LEVELS vs CHATGPT-2024 -- NUTS0 (secondary, post-inflation)")
cat("\n===== BENCHMARK vs CHATGPT-2020 -- NUTS0 =====\n"); print(ag(N0,"chatgpt2020","benchmark"))
cat("\n===== BENCHMARK vs CHATGPT-2024 -- NUTS0 =====\n"); print(ag(N0,"chatgpt2024","benchmark"))
cat("\n===== CHATGPT-2024 vs CHATGPT-2020 -- NUTS0 (the 2020->2024 cost drift) =====\n"); print(ag(N0,"chatgpt2024","chatgpt2020"))

## structure
r2w <- function(D) {
  L <- melt(D, id.vars=c("NUTS0","crop.txt","input.txt"),
            measure.vars=intersect(c("benchmark","chatgpt2020","chatgpt2024","hpd","felicity","outval.share"), names(D)),
            variable.name="method", value.name="v")[is.finite(v) & v>0]
  W <- L[crop.txt=="Wheat", .(NUTS0,input.txt,method,vw=v)]
  merge(L[crop.txt!="Wheat"], W, by=c("NUTS0","input.txt","method"))[, rr:=v/vw] }
RR <- dcast(r2w(N0), NUTS0+input.txt+crop.txt ~ method, value.var="rr")
sa <- function(est, ref, D=RR) { d <- D[is.finite(get(est)) & is.finite(get(ref)) & get(est)>0 & get(ref)>0]; d[, le:=log(get(est)/get(ref))]
  data.table(pair=paste(est,"vs",ref), n=nrow(d), med_abs_lerr=round(median(abs(d$le)),2),
             w1.5x=round(mean(exp(d$le)>1/1.5 & exp(d$le)<1.5),2), corr=round(cor(log(d[[est]]),log(d[[ref]])),2)) }
cat("\n===== STRUCTURE (ratio-to-Wheat) pooled =====\n")
print(rbindlist(list(sa("hpd","benchmark"),sa("felicity","benchmark"),sa("outval.share","benchmark"),
                     sa("hpd","chatgpt2020"),sa("felicity","chatgpt2020"),sa("outval.share","chatgpt2020"),
                     sa("hpd","chatgpt2024"),
                     sa("chatgpt2020","benchmark"),sa("chatgpt2024","benchmark"))))

cat("\n===== RANGE OVERLAP (pooled) =====\n"); print(grab("COST_RANGES","Range overlap by method pair (pooled over inputs)"))

cat("\n===== coverage: n non-zero cells by input x method =====\n")
print(dcast(RAW[is.finite(cost.ha) & cost.ha>0], input.txt ~ method, fun.aggregate=length))
cat("\ncountries per method:\n")
for (mm in c("benchmark","chatgpt2020","chatgpt2024","hpd","felicity","outval.share"))
  cat(sprintf("  %-13s %d\n", mm, uniqueN(substr(RAW[method==mm & is.finite(cost.ha) & cost.ha>0]$NUTS2,1,2))))

cat("\n===== EU all-estimated-costs =====\n")
print(EU[input.txt=="All estimated costs", .(crop.txt, chatgpt2020=round(chatgpt2020), chatgpt2024=round(chatgpt2024), hpd=round(hpd), felicity=round(felicity))])
cat("\n===== EU by category (Fertilizers/Seeds/Crop protection) =====\n")
print(EU[input.txt %in% c("Fertilizers","Seeds","Crop protection"),
  .(input.txt, crop.txt, benchmark=round(benchmark), chatgpt2020=round(chatgpt2020), chatgpt2024=round(chatgpt2024), hpd=round(hpd), felicity=round(felicity), outval=round(outval.share))][order(input.txt,crop.txt)], nrow=60)


## ---- benchmark aggregated to NUTS0 (native NUTS0 rows, else NUTS2 mean) : feeds comparison.md section 4.6 ----
cat("\n\n######### BENCHMARK AGGREGATED TO NUTS0 (comparison.md 4.6) #########\n")
BN0 <- grab("COMPARISON","Per NUTS0 - benchmark aggregated to NUTS0")
for (m in c("benchmark","benchmark_blended","chatgpt2020","chatgpt2024","felicity","hpd","outval.share"))
  if (m %in% names(BN0)) BN0[,(m):=num(get(m))]

sh(BN0, "benchmark", "LEVELS vs BENCHMARK -- aggregated to NUTS0")

cat("\n===== benchmark aggregated-to-NUTS0 vs the blended benchmark (how far the roll-up moved it) =====\n")
print(ag(BN0, "benchmark", "benchmark_blended"))

cat("\n===== STRUCTURE (ratio-to-Wheat) vs benchmark aggregated to NUTS0 =====\n")
RRN0 <- dcast(r2w(BN0), NUTS0+input.txt+crop.txt ~ method, value.var="rr")
print(rbindlist(list(sa("hpd","benchmark",RRN0), sa("felicity","benchmark",RRN0), sa("outval.share","benchmark",RRN0))))
