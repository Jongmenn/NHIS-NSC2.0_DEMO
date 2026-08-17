/*NHIS-NSC ver2.0 Demo data*/
/*Inpatient/outpatient episode consolidation and daily count output code */

/* --- Jenner bundle note ---
   The original script builds M20 / BND / BNC via PROC IMPORT from three
   Excel workbooks shipped in the repo (NSC2_M20_1000.xlsx, NSC2_BND_1000.xlsx,
   NSC2_BNC_1000.xlsx) at a hardcoded Windows path (D:\EUMC\...). Those
   workbooks hold the NHIS-NSC2.0 sample-cohort demo extract, which is
   restricted research data and is not something we can re-upload here.
   Below we build M20 / BND / BNC directly with DATA steps instead of
   PROC IMPORT, using the exact same column names/types the workbooks
   have (confirmed by opening the shipped .xlsx files), populated with
   fabricated beneficiary IDs, dates and ICD-10 codes -- not real NHIS
   records. From here down the code is exactly what the repo has. */

DATA M20;
  INFILE DATALINES DSD DLM='|' MISSOVER;
  INPUT RN_INDI MDCARE_STRT_DT :$8. FORM_CD :$2. SICK_SYM1 :$5. MDCARE_DD_CNT VSHSP_DD_CNT TOT_PRSC_DD_CNT FST_HSPTZ_DT :$8.;
  DATALINES;
1001|20020115|02|I10|3|3|0|
1001|20020117|02|I10|3|2|0|
1001|20020305|03|J069|1|1|0|
1002|20020210|02|I639|10|10|0|
1002|20020212|02|I639|10|8|0|
1002|20020630|02|I251|5|5|0|
1003|20020410|03|N_|1|1|0|
1004|20020522|02|I119|2|2|0|
1004|20020524|02|I119|2|1|0|19990104
1005|20020118|02|I841|4|4|0|
1005|20020701|02|I841|6|6|0|
1006|20020815|03|L20|1|1|0|
1007|20020920|02|I10|1|1|0|
1007|20020922|02|I10|1|1|0|
1008|20021005|02|I639|20|4|0|
1009|20020212|02|I251|3|3|0|
1010|20020318|03|J304|1|1|0|
;
RUN;

DATA BND;
  INFILE DATALINES DSD DLM='|' MISSOVER;
  INPUT RN_INDI BTH_YYYY :$4. DTH_YYYYMM :$6. COD1 :$4. COD2 :$4.;
  DATALINES;
1001|1959||
1002|1971||
1003|1960||
1004|1948||
1005|1975||
1006|1990||
1007|1965||
1008|1954||
1009|1980||
1010|1998||
;
RUN;

DATA BNC;
  INFILE DATALINES DSD DLM='|' MISSOVER;
  INPUT RN_INDI STD_YYYY :$4. SEX :$1. SGG :$5. GAIBJA_TYPE :$1. CTRB_Q10 DSB_SVRT_CD :$2. DSB_TYPE_CD :$2. G1E_OBJ_YN :$1. SMPL_TYPE_CD :$1.;
  DATALINES;
1001|2002|1|41111|2|8|||1
1002|2002|2|42110|1|5|||1
1003|2002|1|11110|2|4|||1
1004|2002|2|11215|1|6|||1
1005|2002|1|26320|2|7|||1
1006|2002|2|29155|1|3|||1
1007|2002|1|30140|2|9|||1
1008|2002|2|31710|1|2|||1
1009|2002|1|41135|2|8|||1
1010|2002|2|41173|1|5|||1
;
RUN;

DATA M20_R; set M20;
KEEP RN_INDI MDCARE_STRT_DT FORM_CD SICK_SYM1 MDCARE_DD_CNT VSHSP_DD_CNT TOT_PRSC_DD_CNT FST_HSPTZ_DT; RUN;

/*BNC demo data: eligibility info, ID, base year, sex, sigungu, subscriber type, contribution, other */
/*BND demo data: birth, death info (n=1,000)  */
DATA BNC_R ; set BNC;
SIDO = SUBSTR(SGG,1,2);
KEEP RN_INDI STD_YYYY SEX SGG SIDO ; RUN;

PROC SQL; CREATE TABLE JK AS SELECT * FROM BNC_R AS A LEFT JOIN BND AS B ON A.RN_INDI =B.RN_INDI; QUIT;

/*STEP 0. clean eligibility data */
DATA JK; SET JK;
AGE=STD_YYYY-BTH_YYYY;
PKEY=COMPRESS(STD_YYYY)||("-")||COMPRESS(RN_INDI);
IF RN_INDI ="" THEN DELETE;
IF SEX IN ("1","2");
IF SIDO =" " THEN DELETE;
IF AGE =" " THEN DELETE;
RUN;

PROC SORT DATA=JK; BY RN_INDI STD_YYYY; RUN;

/*STEP 1. extract disease of interest -> example: all cardiovascular (ICD-10: all I codes)*/
/*demo data has sickness codes up to primary/first co-morbid, but with only 1,000 subjects only primary is used*/
DATA CVD; SET M20_R;
IF SUBSTR(SICK_SYM1,1,1)="I";
YY=SUBSTR(MDCARE_STRT_DT,1,4);
MM=SUBSTR(MDCARE_STRT_DT,5,2);
DD=SUBSTR(MDCARE_STRT_DT,7,2);
PKEY=COMPRESS(YY)||("-")||COMPRESS(RN_INDI); /*build year-level ID data (for merge with eligibility data)*/
RUN;

PROC SQL; SELECT COUNT(DISTINCT RN_INDI) AS CNT FROM CVD; QUIT;

/*STEP 2. merge disease-of-interest data + eligibility data*/
PROC SQL; CREATE TABLE CVD2 AS SELECT * FROM CVD AS A LEFT JOIN JK AS B ON A.PKEY = B.PKEY; QUIT;

/*review match results -> some records do not match on sex, sido */
PROC FREQ DATA=CVD2; TABLES SEX; RUN;
PROC FREQ DATA=CVD2; TABLES SIDO; RUN;
PROC FREQ DATA=CVD2; TABLES AGE; RUN;

/*STEP 3. data cleaning  */
DATA CVD3; SET CVD2;
/*inpatient (medical) only */
IF FORM_CD IN ("02");
/*exclude invalid dates */
IF '1899' <=SUBSTR(FST_HSPTZ_DT,1,4) <="2021" and "01" <= substr(FST_HSPTZ_DT,5,2)<="12" AND
"01" <= SUBSTR(FST_HSPTZ_DT,7,2) <= "31" THEN FST_HSPTZ_DT=FST_HSPTZ_DT; ELSE FST_HSPTZ_DT="";

IF SEX IN ("1","2");
IF SIDO =" " THEN DELETE;
IF AGE =" " THEN DELETE;

/*exclude when valid admission day count is missing */
IF VSHSP_DD_CNT="" THEN DELETE;
/*if admission day count is 0 but the record indicates the patient was admitted, treat 0 -> 1 */
IF VSHSP_DD_CNT=0 THEN VSHSP_DD_CNT=1;
RUN;

/*STEP 4. preprocess dates and compute admission day count fields  */
DATA CVD4; SET CVD3;
FORMAT RECU FST RECU_DATE FST_DATE DATE1 yymmdd10.;
/*claim start date*/
RECU=MDY(MM,DD,YY);

/*for records with first admission date, the admission start date */
FST=MDY(substr(FST_HSPTZ_DT,5,2),SUBSTR(FST_HSPTZ_DT,7,2),SUBSTR(FST_HSPTZ_DT,1,4));

/*1 if a first-admission date exists, else 0*/
IF FST^=" " THEN FST_STATUS=1; ELSE FST_STATUS=0;

/*determine the earliest date*/
IF RECU=" " THEN RECU_DATE=FST; ELSE RECU_DATE=RECU; /*if RECU is missing, use FST, otherwise use RECU*/
IF FST  ^=" " THEN FST_DATE=FST;                     /*if FST (first admission date) isn't missing, use FST_DATE, else use RECU*/
DATE1=min(FST_DATE,RECU_DATE);      /*take the earlier of the claim date and the first admission date from the raw data*/
DIFF_PLUS=RECU_DATE-DATE1;          /*days between claim date and the earliest admission date*/
CNT_DD=DIFF_PLUS+VSHSP_DD_CNT;  /*(claim date - earliest admission date) + admission day count => the total span covered by this claim*/

/*add a new KEY from claim date + subscriber ID (to dedup multiple claims a patient can generate on the same admission day)*/
/*primary/co-morbid dx both flagged as I, or admission day counts differing (not addressed by the demo data) */
DKEY=COMPRESS(MDCARE_STRT_DT)||("-")||COMPRESS(RN_INDI); RUN;

PROC SORT DATA=CVD4; BY DKEY DESCENDING CNT_DD; RUN;

PROC SQL; CREATE TABLE Z AS SELECT DKEY , COUNT(DKEY) AS CNT FROM CVD4 GROUP BY DKEY; QUIT;


/*STEP 5. for duplicated admission-day claims from the same admission episode, keep only the longest-span record */
/*deduplicate patients where the demo data has duplicated claims on the same admission day, keeping only the longest span */
DATA CVD5; SET CVD4;
BY DKEY; IF FIRST.DKEY^=1 THEN DELETE; RUN;

PROC SORT DATA=CVD5; BY RN_INDI RECU_DATE; RUN;

/*STEP 6. consolidate admission episodes */
DATA CVD6; SET CVD5;
FORMAT R START_DATE YYMMDD10.;
RETAIN R D START_DATE ; SET CVD5; BY RN_INDI;

/*if this is both the first and last record for the patient, IKEEP=1*/
IF FIRST.RN_INDI=1 AND LAST.RN_INDI=1 THEN
DO; IKEEP=1;
R=DATE1+CNT_DD-1;
D=CNT_DD;
START_DATE=DATE1;
END; ELSE DO;

IF FIRST.RN_INDI=1 AND LAST.RN_INDI^=1 THEN DO;
IKEEP=1;
R=DATE1+CNT_DD-1;
D=CNT_DD;
START_DATE=DATE1; END;
ELSE DO;

/*gap between the discharge date of the running episode R and the current record's start date*/
/*for the same patient, compare the current record's start date against the running episode end date R*/
/*K captures whether the patient was readmitted while still within a running episode, meaning this claim continues the prior episode rather than starting a new one */

K=DATE1-R;
IF K<=2 THEN DO;

IKEEP=0;
IF DATE1+CNT_DD-1<R then d=D; else do;
R=date1+cnt_dd-1;
D=R-START_DATE+1;

END; END; ELSE DO;
IKEEP=1;
R=DATE1+CNT_DD-1;
D=CNT_DD;
START_DATE=DATE1;END;END;END;
DATE1_DISCHARGEDATE=DATE1+CNT_DD-1;RUN;

PROC SORT DATA=CVD6; BY RN_INDI DESCENDING RECU_DATE DESCENDING CNT_DD; RUN;

/*STEP 7. consolidate admission episodes */
DATA CVD7; SET CVD6;
FORMAT DISCHARGEDATE YYMMDD10.;

/*maximum admission-day count among the running admission episode*/
RETAIN MAXD; SET CVD6; BY RN_INDI;
IF FIRST.RN_INDI=1 AND IKEEP=0 THEN MAXD=D; ELSE DO;
IF FIRST.RN_INDI=1 AND IKEEP=1 THEN MAXD=0; ELSE DO;
IF IKEEP=0 THEN DO; MAXD=MAX(D,MAXD); END; ELSE DO;  MAXD=0; END; END; END;
IKEEP2=LAG(IKEEP);

IF FIRST.RN_INDI=1 THEN ILOGKEEP=2; ELSE DO;
IF IKEEP2=0             THEN ILOGKEEP=1; ELSE ILOGKEEP=2; END;
D2=LAG(MAXD);

IF IKEEP=1 AND ILOGKEEP=2 THEN D=CNT_DD; ELSE DO;
IF IKEEP=1 AND ILOGKEEP=1 THEN D=D2;       END;

DISCHARGEDATE=START_DATE+D-1;
if _n_ in(1) then ikeep2=1;                  /*avoid losing the very first record to the lag() offset*/
IF IKEEP2=1;
run;

/*daily count output data*/

data dat ; set cvd7;
if age <15 then age0014 =1 ; else age0014=0;
if age>=15 & age<=64 then age1564=1; else age1564=0;
if age>=65 then age65=1; else age65=0;
if sex=1 then male=1; else male=0;
if sex=2 then female=1; else female=0;
run;

proc sql; create table daily_count as select start_date as date,sido, count(start_date) as total, sum(age0014) as age0014, sum(age1564) as age1564, sum(age65) as age65, sum(male) as male, sum(female) as female from
dat group by  date, sido; run;

proc sort data= daily_count; by sido  date; run;

proc print data=daily_count; run;
