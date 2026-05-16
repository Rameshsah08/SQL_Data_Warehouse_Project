
/*
===============================================================================
Quality Checks — 🥈 Silver Layer
===============================================================================
Script Purpose:
    This script validates that all transformations were correctly applied
    during the Bronze → Silver load. These checks confirm:
      - No duplicate or NULL primary keys remain.
      - String fields are properly trimmed and standardized.
      - Dates are in valid ranges and logical order.
      - Business rules (e.g. sales = quantity × price) are enforced.
      - Gender and country values are normalized consistently.

Usage Notes:
    - Run these checks AFTER loading data into the Silver Layer.
    - Investigate and resolve any discrepancies found during the checks.
    - Expectation for most checks: No rows returned = ✅ Data is clean.
===============================================================================
*/


-- ============================================================
-- Checking 'silver_crm_cust_info'
-- ============================================================

-- Check for duplicate or NULL customer first/last names
-- Expectation: No Results
SELECT
    cst_firstname, COUNT(cst_firstname),
    cst_lastname,  COUNT(cst_lastname)
FROM silver_crm_cust_info
GROUP BY cst_firstname, cst_lastname
HAVING COUNT(cst_firstname) > 1 OR cst_firstname IS NULL OR cst_firstname = ''
    OR COUNT(cst_lastname)  > 1 OR cst_lastname  IS NULL OR cst_lastname  = '';

-- Check for unwanted whitespace in last name field
-- Expectation: No Results
SELECT cst_lastname
FROM silver_crm_cust_info
WHERE cst_lastname != TRIM(cst_lastname);

-- Inspect distinct gender values to confirm standardization
-- Expectation: Only 'Male', 'Female', 'N/A'
SELECT DISTINCT cst_gndr FROM silver_crm_cust_info;


-- ============================================================
-- Checking 'silver_crm_prd_info'
-- ============================================================

-- Check for duplicate or NULL product IDs (primary key integrity)
-- Expectation: No Results
SELECT prd_id, COUNT(*)
FROM silver_crm_prd_info
GROUP BY prd_id
HAVING COUNT(*) > 1 OR prd_id IS NULL;

-- Check for unwanted whitespace in product names
-- Expectation: No Results
SELECT prd_nm
FROM silver_crm_prd_info
WHERE prd_nm != TRIM(prd_nm);

-- Check for negative or NULL product costs (invalid pricing)
-- Expectation: No Results
SELECT prd_cost
FROM silver_crm_prd_info
WHERE prd_cost < 0 OR prd_cost IS NULL;

-- Inspect distinct product line values for standardization
-- Expectation: Only known, clean product line values
SELECT DISTINCT prd_line FROM silver_crm_prd_info;

-- Check for invalid date ranges: end date cannot precede start date
-- Expectation: No Results
SELECT *
FROM silver_crm_prd_info
WHERE prd_end_dt < prd_start_dt;

-- Full view for manual spot-check
SELECT * FROM silver_crm_prd_info;


-- ============================================================
-- Checking 'silver_crm_sales_details'
-- ============================================================

-- Check that order date does not come after shipping or due dates
-- Expectation: No Results
SELECT *
FROM silver_crm_sales_details
WHERE sls_order_dt > sls_ship_dt OR sls_order_dt > sls_due_dt;

-- Check that sales amount equals quantity × price (core business rule)
-- Also checks for NULL or non-positive values in key fields
-- Expectation: No Results
SELECT DISTINCT *
FROM silver_crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_price IS NULL OR sls_quantity IS NULL
   OR sls_sales <= 0 OR sls_quantity <= 0 OR sls_price <= 0
ORDER BY sls_sales, sls_quantity, sls_price;

-- Final integrity check: cross-validate price derivation (price = sales / quantity)
-- Expectation: No Results
SELECT *
FROM silver_crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales <= 0 OR sls_sales IS NULL
   OR sls_price != sls_sales / sls_quantity
   OR sls_price <= 0 OR sls_price IS NULL;


-- ============================================================
-- Checking 'silver_erp_cust_az12'
-- ============================================================

-- Confirm no future birthdates or NAS-prefixed IDs remain after cleaning
-- Expectation: No Results
SELECT * FROM silver_erp_cust_az12
WHERE bdate > CURDATE() OR cid LIKE 'NAS%';

-- Full view for manual spot-check
SELECT * FROM silver_erp_cust_az12;


-- ============================================================
-- Checking 'silver_erp_loc_a101'
-- ============================================================

-- Inspect all distinct customer IDs for format consistency
-- Expectation: No dashes, no NAS prefix
SELECT DISTINCT cid FROM silver_erp_loc_a101;

-- Full view for manual spot-check
SELECT * FROM silver_erp_loc_a101;


-- ============================================================
-- Checking 'silver_erp_px_cat_g1v2'
-- ============================================================

-- Check for unwanted whitespace in category, subcategory, and maintenance fields
-- Expectation: No Results
SELECT *
FROM silver_erp_px_cat_g1v2
WHERE cat != TRIM(cat)
   OR subcat != TRIM(subcat)
   OR maintenance != TRIM(maintenance);

-- Inspect distinct categories to confirm standardization
SELECT DISTINCT cat FROM silver_erp_px_cat_g1v2;

-- Full view for manual spot-check
SELECT * FROM silver_erp_px_cat_g1v2;


-- ============================================================
-- Cross-Table: Gender Reconciliation (CRM + ERP)
-- ============================================================
-- CRM (cst_gndr) is the master source for gender.
-- ERP (gen) is used as a fallback only when CRM value is 'N/A'.
-- ============================================================

-- Preview final gender decision logic before loading into Gold
-- Expectation: Only 'Male', 'Female', 'N/A' in the gender column
SELECT DISTINCT
    ca.gen          AS erp_gender,
    ci.cst_gndr     AS crm_gender,
    CASE WHEN ci.cst_gndr != 'N/A' THEN ci.cst_gndr  -- CRM is master
         ELSE COALESCE(ca.gen, 'N/A')                 -- ERP as fallback
    END AS gender
FROM silver_crm_cust_info AS ci
LEFT JOIN silver_erp_cust_az12 AS ca ON ci.cst_key = ca.cid
LEFT JOIN silver_erp_loc_a101  AS la ON ci.cst_key = la.cid;

-- Count product-to-category join matches
-- Expectation: Count should match total product records (no unmatched products)
SELECT COUNT(pr.prd_start_dt)
FROM silver_crm_prd_info AS pr
LEFT JOIN silver_erp_px_cat_g1v2 AS ct ON pr.cat_id = ct.id;
