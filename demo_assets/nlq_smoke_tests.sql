-- nlq_smoke_tests.sql: lakeshore_county_budget (Snowflake SQL)
-- One banner per hero question in the SML repo's context/nlqs.md (NLQ 1 to NLQ 8, numbered as there),
-- plus two contrast checks (CHECK A: the naive raw-SQL readings of NLQ 3 and NLQ 4).
-- Each query is the SQL a semantic layer should generate for the question, written against the RAW
-- tables, not the AtScale model, and following the model's own metric definitions:
--   Adjusted Budget  = SUM(ALLOTMENT_AMOUNT + AMENDMENT_AMOUNT)     (every variance is against it)
--   Budget Variance  = Adjusted Budget - SUM(EXPENDITURE_AMOUNT)    (negative = over budget)
--   Percent of Budget Spent = SUM(EXPENDITURE_AMOUNT) / Adjusted Budget  (ratio of sums)
--   Positions (BUDGETED_FTE, FILLED_FTE, VACANT_FTE) = the LAST month-end in the period, never a sum
--   Vacancy Rate = SUM(VACANT_FTE) / SUM(BUDGETED_FTE) at that one month-end
--
-- Names: LITERAL fully-qualified names, LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.<table>, as provided
-- by the SE. Paste into a Snowflake worksheet and run; no substitution needed.
--
-- EXECUTED 2026-11-28 against Snowflake (read-only, one statement at a time): 13 of 13 statements returned rows,
-- and every checkable result matches its Expect: line. Every Expect: line carries the answer the AtScale demo2 model
-- (atscale_catalogs.lakeshore_county_budget_catalog.lakeshore_county_budget) returned through the
-- AtScale MCP server on 2026-11-26, and agrees with context/nlqs.md unless a line says otherwise.
--
-- Time: data is as of 2026-10-31 = FY2026 M11 (fiscal month 11 of 12). The fiscal year runs
-- 1 December to 30 November and is named for the year it ends in: FY2026 = 2025-12-01..2026-11-30.
-- "FY2026" / "fiscal year to date" = FY2026 M01..M11 = 2025-12-01..2026-10-31 (DIM_DATE.FISCAL_YEAR_KEY
-- = 2026; facts hold no November 2026 rows). Prior FYTD = FY2025 M01..M11 = 2024-12-01..2025-10-31.
-- "As of October 2026" for positions = DATE_KEY 20261031. Share of FY2026 elapsed = 11/12 = 91.7%.
-- Facts join DIM_DATE on DATE_KEY (always a month-end day, YYYYMMDD).

-- ============================================================
-- NLQ 1: "How much has the General Fund spent in FY2026, and how does that compare to budget?"
-- Metrics: Expenditures; Adopted Budget; Adjusted Budget; Percent of Budget Spent. Fund = General Fund.
-- Time: FY2026 through October 2026 (FYTD).
-- Expect: AtScale demo2 model, 2026-11-26: Expenditures $1,563,534,724.83; Adopted Budget (FYTD
--         allotment) $1,590,909,737.76; Adjusted Budget $1,590,909,737.76 (no amendments); Budget
--         Variance +$27,375,012.93; Percent of Budget Spent 98.28%. nlqs.md also cites 90.1% of a
--         $1,735.5M full-year adopted budget: the facts hold no FY2026 M12 allotment row, so that
--         full-year figure is not in the data (1,590.9M x 12 / 11 = 1,735.5M).
-- ============================================================
SELECT
  f.FUND_NAME,
  SUM(b.EXPENDITURE_AMOUNT)                                   AS expenditures,
  SUM(b.ALLOTMENT_AMOUNT)                                     AS adopted_budget_fytd,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT)                AS adjusted_budget_fytd,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT - b.EXPENDITURE_AMOUNT) AS budget_variance,
  SUM(b.EXPENDITURE_AMOUNT)
    / NULLIF(SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT), 0) AS pct_of_budget_spent
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_FUND f ON f.FUND_KEY = b.FUND_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND f.FUND_NAME = 'General Fund'
GROUP BY f.FUND_NAME;

-- ============================================================
-- NLQ 2: "Which departments are over budget fiscal year to date?"
-- Definition: over budget = Budget Variance < 0, against the ADJUSTED budget, FY2026 M01..M11.
-- Expect: AtScale demo2 model, 2026-11-26: exactly four rows: Corrections -$15,927,227.45 (105.0%),
--         Facilities Management -$3,148,941.17 (104.4%), Public Defender -$2,498,024.77 (102.9%),
--         Juvenile Detention Center -$1,897,218.92 (103.6%). Debt Service is exactly 0 (100%).
-- ============================================================
SELECT
  dp.DEPARTMENT_NAME,
  SUM(b.EXPENDITURE_AMOUNT)                                   AS expenditures,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT)                AS adjusted_budget,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT - b.EXPENDITURE_AMOUNT) AS budget_variance,
  SUM(b.EXPENDITURE_AMOUNT)
    / NULLIF(SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT), 0) AS pct_of_budget_spent
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
GROUP BY dp.DEPARTMENT_NAME
HAVING SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT - b.EXPENDITURE_AMOUNT) < 0
ORDER BY budget_variance;

-- ============================================================
-- NLQ 3: "How much debt service did the county pay in 2026?"
-- Definition: "2026" = FISCAL year 2026 (budget reporting is fiscal). Debt service = expense type
--             Debt Service (object 700, category Fixed Charges), paid 1 Dec 2025 and 1 Jun 2026.
-- Expect: AtScale demo2 model, 2026-11-26: $250,445,088.00 = $126,988,156.37 (FY2026 M01, Dec 2025)
--         + $123,456,931.63 (FY2026 M07, Jun 2026). The calendar-2026 reading is CHECK A.
-- ============================================================
SELECT
  d.FISCAL_MONTH_NAME,
  SUM(b.EXPENDITURE_AMOUNT) AS debt_service_paid
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_EXPENSE_TYPE e ON e.EXPENSE_TYPE_KEY = b.EXPENSE_TYPE_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND e.EXPENSE_TYPE_NAME = 'Debt Service'
GROUP BY ROLLUP (d.FISCAL_MONTH_NAME)
HAVING SUM(b.EXPENDITURE_AMOUNT) <> 0
ORDER BY d.FISCAL_MONTH_NAME NULLS LAST;

-- ============================================================
-- NLQ 4: "How many budgeted positions does the Sheriff have in FY2026, and how many are filled?"
-- Definition: positions are month-end balances; the FY2026 value is the LAST month-end with data,
--             2026-10-31 (DATE_KEY 20261031). Sheriff = BUREAU_NAME 'Sheriff' (Police Services,
--             Corrections, Court Services, Electronic Monitoring).
-- Expect: AtScale demo2 model, 2026-11-26: Budgeted 5,338.1; Filled 4,471.7; Vacant 866.4;
--         Vacancy Rate 16.23%. The naive sum over months is CHECK A.
-- ============================================================
SELECT
  dp.BUREAU_NAME,
  SUM(p.BUDGETED_FTE)                                 AS budgeted_positions,
  SUM(p.FILLED_FTE)                                   AS filled_positions,
  SUM(p.VACANT_FTE)                                   AS vacant_positions,
  SUM(p.VACANT_FTE) / NULLIF(SUM(p.BUDGETED_FTE), 0)  AS vacancy_rate
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_POSITION_SNAPSHOT p
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = p.DEPARTMENT_KEY
WHERE p.DATE_KEY = (SELECT MAX(p2.DATE_KEY)
                    FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_POSITION_SNAPSHOT p2
                    JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d2 ON d2.DATE_KEY = p2.DATE_KEY
                    WHERE d2.FISCAL_YEAR_KEY = 2026)          -- = 20261031
  AND dp.BUREAU_NAME = 'Sheriff'
GROUP BY dp.BUREAU_NAME;

-- ============================================================
-- NLQ 5: "Corrections is over budget. What is driving it, and how does its vacancy rate compare to
--         the county?"
-- Metrics: Expenditures, Adjusted Budget, Budget Variance by expense type (FY2026 FYTD); Expenditures
--          Fiscal YTD Prior Year for overtime (FY2025 M01..M11); Vacancy Rate at 2026-10-31.
-- Expect: AtScale demo2 model, 2026-11-26:
--   5a  Corrections Overtime: spent $38,731,459.84 on $22,196,531.86 adjusted (174.5%, variance
--       -$16,534,927.98); Salaries & Wages: $170,649,059.62 on $177,572,254.86 (under by $6,923,195.24).
--   5b  Overtime FYTD prior year (FY2025 through Oct 2025) $35,796,720.54 -> +8.2%.
--   5c  Vacancy at 2026-10-31: Corrections 21.53% (639.8 of 2,971.4), the highest of any department;
--       county 10.61% (2,205.1 of 20,783.4).
-- ============================================================
-- 5a: Corrections by expense type, FY2026 FYTD
SELECT
  e.EXPENSE_TYPE_NAME,
  SUM(b.EXPENDITURE_AMOUNT)                                   AS expenditures,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT)                AS adjusted_budget,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT - b.EXPENDITURE_AMOUNT) AS budget_variance,
  SUM(b.EXPENDITURE_AMOUNT)
    / NULLIF(SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT), 0) AS pct_of_budget_spent
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_EXPENSE_TYPE e ON e.EXPENSE_TYPE_KEY = b.EXPENSE_TYPE_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND dp.DEPARTMENT_NAME = 'Corrections'
GROUP BY e.EXPENSE_TYPE_NAME
ORDER BY budget_variance;

-- 5b: Corrections overtime, FYTD this year vs the same eleven fiscal months last year
SELECT
  d.FISCAL_YEAR_NAME,
  SUM(b.EXPENDITURE_AMOUNT) AS overtime_fytd
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_EXPENSE_TYPE e ON e.EXPENSE_TYPE_KEY = b.EXPENSE_TYPE_KEY
WHERE d.FISCAL_YEAR_KEY IN (2025, 2026)
  AND d.FISCAL_MONTH_OF_YEAR <= 11
  AND dp.DEPARTMENT_NAME = 'Corrections'
  AND e.EXPENSE_TYPE_NAME = 'Overtime'
GROUP BY d.FISCAL_YEAR_NAME
ORDER BY d.FISCAL_YEAR_NAME;

-- 5c: vacancy rate at 2026-10-31, every department plus the county total (NULL department row)
SELECT
  dp.DEPARTMENT_NAME,
  SUM(p.VACANT_FTE)                                   AS vacant_positions,
  SUM(p.BUDGETED_FTE)                                 AS budgeted_positions,
  SUM(p.VACANT_FTE) / NULLIF(SUM(p.BUDGETED_FTE), 0)  AS vacancy_rate
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_POSITION_SNAPSHOT p
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = p.DEPARTMENT_KEY
WHERE p.DATE_KEY = 20261031
GROUP BY ROLLUP (dp.DEPARTMENT_NAME)
ORDER BY vacancy_rate DESC;

-- ============================================================
-- NLQ 6: "Behavioral Health looks 18% over its adopted budget. Is it actually over budget?"
-- Definition: compare against the ADJUSTED budget (adopted + amendments), FY2026 FYTD.
-- Expect: AtScale demo2 model, 2026-11-26: Behavioral Health Services spent $85,042,209.89 against
--         $72,117,991.15 adopted (117.9%) but $90,117,991.15 adjusted (94.37%): under budget. The
--         $18,000,000.00 amendment is on the Grants Fund (FY2026 M05, April 2026).
-- ============================================================
SELECT
  dp.DEPARTMENT_NAME,
  SUM(b.EXPENDITURE_AMOUNT)                                   AS expenditures,
  SUM(b.ALLOTMENT_AMOUNT)                                     AS adopted_budget,
  SUM(b.AMENDMENT_AMOUNT)                                     AS budget_amendments,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT)                AS adjusted_budget,
  SUM(b.EXPENDITURE_AMOUNT) / NULLIF(SUM(b.ALLOTMENT_AMOUNT), 0) AS pct_of_adopted_spent,
  SUM(b.EXPENDITURE_AMOUNT)
    / NULLIF(SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT), 0) AS pct_of_budget_spent
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND dp.DEPARTMENT_NAME = 'Behavioral Health Services'
GROUP BY dp.DEPARTMENT_NAME;

-- NLQ 6 detail: where and when the amendment landed.
-- Expect: one row, Grants Fund, FY2026 M05 (Apr 2026), 18,000,000.00.
SELECT
  f.FUND_NAME,
  d.FISCAL_MONTH_NAME,
  SUM(b.AMENDMENT_AMOUNT) AS budget_amendments
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_FUND f ON f.FUND_KEY = b.FUND_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND dp.DEPARTMENT_NAME = 'Behavioral Health Services'
  AND b.AMENDMENT_AMOUNT <> 0
GROUP BY f.FUND_NAME, d.FISCAL_MONTH_NAME;

-- ============================================================
-- NLQ 7: "Which function area grew spending the most versus last fiscal year, year to date?"
-- Definition: Expenditure Growth Fiscal YTD vs Prior Year = (FYTD - prior FYTD) / prior FYTD, where
--             FYTD = FY2026 M01..M11 and prior FYTD = FY2025 M01..M11 (like for like).
-- Expect: AtScale demo2 model, 2026-11-26: Property & Taxation +8.55% (97,300,089.13 vs 89,638,799.98),
--         Health +6.68%, Economic Development +5.04%, Public Safety +3.77%, Finance & Administration
--         +2.49%, General Government +1.08% (slowest).
-- ============================================================
SELECT
  dp.FUNCTION_AREA,
  SUM(CASE WHEN d.FISCAL_YEAR_KEY = 2026 THEN b.EXPENDITURE_AMOUNT END) AS expenditures_fytd,
  SUM(CASE WHEN d.FISCAL_YEAR_KEY = 2025 THEN b.EXPENDITURE_AMOUNT END) AS expenditures_fytd_prior_year,
  SUM(CASE WHEN d.FISCAL_YEAR_KEY = 2026 THEN b.EXPENDITURE_AMOUNT END)
    / NULLIF(SUM(CASE WHEN d.FISCAL_YEAR_KEY = 2025 THEN b.EXPENDITURE_AMOUNT END), 0) - 1 AS growth_fytd
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY IN (2025, 2026)
  AND d.FISCAL_MONTH_OF_YEAR <= 11
GROUP BY dp.FUNCTION_AREA
ORDER BY growth_fytd DESC;

-- ============================================================
-- NLQ 8: "Show percent of budget spent by bureau, FY2026, next to the share of the year elapsed."
-- Definition: Percent of Budget Spent = Expenditures / Adjusted Budget, FY2026 FYTD (so 100% = on pace);
--             share of year elapsed = 11 / 12 = 91.7%.
-- Expect: AtScale demo2 model, 2026-11-26: 19 bureaus; top Public Defender 102.87%, Sheriff 101.22%,
--         Debt Management 100.00%, Chief Judge 98.89%, County Health System 98.53%; bottom Bureau of
--         Finance 89.38%, Bureau of Asset Management 85.54%. nlqs.md's full-year figures (Sheriff 92.8%,
--         Asset Management 78.4% of the full-year adjusted budget) cannot be reproduced: the facts hold
--         no FY2026 M12 allotment row.
-- ============================================================
SELECT
  dp.BUREAU_NAME,
  SUM(b.EXPENDITURE_AMOUNT)                                   AS expenditures,
  SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT)                AS adjusted_budget_fytd,
  SUM(b.EXPENDITURE_AMOUNT)
    / NULLIF(SUM(b.ALLOTMENT_AMOUNT + b.AMENDMENT_AMOUNT), 0) AS pct_of_budget_spent,
  11 / 12.0                                                   AS share_of_year_elapsed
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = b.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
GROUP BY dp.BUREAU_NAME
ORDER BY pct_of_budget_spent DESC;

-- ============================================================
-- CHECK A: the two raw-SQL traps (nlqs.md, "The two raw-SQL contrast questions"). These are the
--          WRONG answers an agent writing its own SQL gives; they must differ from NLQ 3 and NLQ 4.
-- Expect: AtScale demo2 model, 2026-11-26 (Expenditures by calendar Year = 2026, Debt Service):
--         $123,456,931.63, half of the fiscal answer. nlqs.md: summing the Sheriff's budgeted
--         positions over FY2026's months gives 58,719 (use_case.md: 58,719.1); not run on demo2,
--         because the model never sums positions over time.
-- ============================================================
SELECT SUM(b.EXPENDITURE_AMOUNT) AS debt_service_calendar_2026_WRONG
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_BUDGET_ACTUAL b
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = b.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_EXPENSE_TYPE e ON e.EXPENSE_TYPE_KEY = b.EXPENSE_TYPE_KEY
WHERE d.YEAR_KEY = 2026
  AND e.EXPENSE_TYPE_NAME = 'Debt Service';

SELECT SUM(p.BUDGETED_FTE) AS sheriff_budgeted_summed_over_months_WRONG
FROM LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.FACT_POSITION_SNAPSHOT p
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DATE d ON d.DATE_KEY = p.DATE_KEY
JOIN LAKESHORE_COUNTY_BUDGET_DEMO.COUNTY_BUDGET.DIM_DEPARTMENT dp ON dp.DEPARTMENT_KEY = p.DEPARTMENT_KEY
WHERE d.FISCAL_YEAR_KEY = 2026
  AND dp.BUREAU_NAME = 'Sheriff';
