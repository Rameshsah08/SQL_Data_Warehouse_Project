/*
===============================================================================
Quality Checks — 🥉 Bronze Layer
===============================================================================
Script Purpose:
    This script inspects raw data as-is from source systems (CRM and ERP).
    These checks identify dirty data BEFORE transformation, helping you
    understand what needs to be fixed during the Silver layer load process.
    No transformations have been applied here — this is purely diagnostic.

Usage Notes:
    - Run these checks BEFORE loading data into the Silver Layer.
    - Investigate and resolve any discrepancies found during the checks.
    - Expectation for most checks: No rows returned = ✅ Data is clean.
===============================================================================
*/


-- ============================================================
-- Checking 'bronze_crm_sales_details'
-- ============================================================

-- Check for leading/trailing whitespace in sales order numbers
-- Expectation: No Results
SELECT * 
FROM bronze_crm_sales_details
WHERE sls_ord_num != TRIM(sls_ord_num);

-- Check for invalid combinations of sales, quantity, and price
-- Flags rows where formula (sales = quantity × price) breaks down
-- or where any key numeric field is NULL or zero/negative
-- Expectation: No Results
SELECT DISTINCT *
FROM bronze_crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_price IS NULL OR sls_quantity IS NULL OR sls_price IS NULL
   OR sls_sales <= 0 OR sls_quantity <= 0 OR sls_price <= 0
ORDER BY sls_sales, sls_quantity, sls_price;

-- Preview date conversion logic for order, ship, and due dates
-- Converts integer format (YYYYMMDD) to proper DATE type
-- Nullifies invalid or zero values before transformation
SELECT
    CASE WHEN sls_order_dt = 0 OR LENGTH(sls_order_dt) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_order_dt AS CHAR), '%Y%m%d')
    END AS sls_order_dt,
    CASE WHEN sls_ship_dt = 0 OR LENGTH(sls_ship_dt) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_ship_dt AS CHAR), '%Y%m%d')
    END AS sls_ship_dt,
    CASE WHEN sls_due_dt = 0 OR LENGTH(sls_due_dt) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_due_dt AS CHAR), '%Y%m%d')
    END AS sls_due_dt
FROM bronze_crm_sales_details;

-- Full transformation preview: fix dates, price, and sales amount together
-- sls_price is resolved first to avoid circular dependency with sls_sales
-- sls_sales is recalculated if NULL, zero/negative, or inconsistent
SELECT
    sls_ord_num,
    sls_prd_key,
    sls_cust_id,
    CASE WHEN sls_order_dt = 0 OR LENGTH(CAST(sls_order_dt AS CHAR)) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_order_dt AS CHAR), '%Y%m%d')
    END AS sls_order_dt,
    CASE WHEN sls_ship_dt = 0 OR LENGTH(CAST(sls_ship_dt AS CHAR)) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_ship_dt AS CHAR), '%Y%m%d')
    END AS sls_ship_dt,
    CASE WHEN sls_due_dt = 0 OR LENGTH(CAST(sls_due_dt AS CHAR)) != 8 THEN NULL
         ELSE STR_TO_DATE(CAST(sls_due_dt AS CHAR), '%Y%m%d')
    END AS sls_due_dt,
    -- Fix price first (NULL if invalid) to avoid circular dependency
    CASE WHEN sls_price IS NULL OR sls_price <= 0 THEN NULL
         ELSE sls_price
    END AS sls_price,
    sls_quantity,
    -- Recalculate sales using ABS(price) to handle sign errors
    CASE WHEN sls_sales IS NULL OR sls_sales <= 0
              OR sls_sales != sls_quantity * ABS(sls_price)
         THEN sls_quantity * ABS(sls_price)
         ELSE sls_sales
    END AS sls_sales
FROM bronze_crm_sales_details;

-- Side-by-side comparison: old vs corrected sales and price values
-- Useful for auditing the impact of transformation rules
SELECT DISTINCT
    sls_sales    AS old_sls_sales,
    sls_quantity,
    sls_price    AS old_sls_price,
    CASE WHEN sls_sales IS NULL OR sls_sales <= 0
              OR sls_sales != sls_quantity * ABS(sls_price)
         THEN sls_quantity * ABS(sls_price)
         ELSE sls_sales
    END AS sls_sales,
    CASE WHEN sls_price IS NULL OR sls_price <= 0
         THEN sls_sales / NULLIF(sls_quantity, 0)
         ELSE sls_price
    END AS sls_price
FROM bronze_crm_sales_details
WHERE sls_quantity IS NULL OR sls_quantity <= 0
   OR sls_sales IS NULL    OR sls_sales <= 0
   OR sls_price IS NULL    OR sls_price <= 0
   OR sls_sales != sls_quantity * sls_price;

-- CTE validation: verify corrected price is always valid
-- Should return 0 rows if all corrections are working correctly
-- Expectation: No Results
WITH corrected_price AS (
    SELECT
        sls_sales, sls_quantity, sls_price,
        CASE WHEN sls_price IS NULL OR sls_price <= 0
             THEN sls_sales / NULLIF(sls_quantity, 0)
             ELSE sls_price
        END AS new_sls_price
    FROM bronze_crm_sales_details
)
SELECT *
FROM corrected_price
WHERE new_sls_price IS NULL
   OR new_sls_price <= 0
   OR sls_quantity <= 0;


-- ============================================================
-- Checking 'bronze_erp_cust_az12'
-- ============================================================

-- Identify customers with future birthdates or very old dates (likely errors)
-- Also previews the fix: strip 'NAS' prefix from customer IDs
SELECT
    CASE WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4, LENGTH(cid))
         ELSE cid
    END AS cid,
    bdate,
    CASE WHEN bdate > CURDATE() THEN NULL
         ELSE bdate
    END AS bdate,
    gen
FROM bronze_erp_cust_az12
WHERE bdate <= '1926-01-01' OR bdate > CURDATE();

-- Inspect all raw gender values before standardization
SELECT DISTINCT gen FROM bronze_erp_cust_az12;

-- Full normalization preview: fix CID prefix, birthdate, and gender
-- Gender mapped to: 'Male', 'Female', or 'N/A'
SELECT
    CASE WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4, LENGTH(cid))
         ELSE cid
    END AS cid,
    CASE WHEN bdate > CURDATE() THEN NULL
         ELSE bdate
    END AS bdate,
    CASE WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
         WHEN UPPER(TRIM(gen)) IN ('M', 'MALE')   THEN 'Male'
         ELSE 'N/A'
    END AS gen
FROM bronze_erp_cust_az12;


-- ============================================================
-- Checking 'bronze_erp_loc_a101'
-- ============================================================

-- Preview country normalization: standardize abbreviations and empty values
SELECT
    REPLACE(cid, '-', '') AS cid,
    CASE WHEN TRIM(cntry) = 'De'               THEN 'Germany'
         WHEN TRIM(cntry) IN ('US', 'USA')     THEN 'United States'
         WHEN TRIM(cntry) = '' OR cntry IS NULL THEN 'N/A'
         ELSE TRIM(cntry)
    END AS cntry
FROM bronze_erp_loc_a101;

-- Inspect all distinct country values after normalization
SELECT DISTINCT
    CASE WHEN TRIM(cntry) = 'De'               THEN 'Germany'
         WHEN TRIM(cntry) IN ('US', 'USA')     THEN 'United States'
         WHEN TRIM(cntry) = '' OR cntry IS NULL THEN 'N/A'
         ELSE TRIM(cntry)
    END AS cntry
FROM bronze_erp_loc_a101;


-- ============================================================
-- Checking 'bronze_erp_px_cat_g1v2'
-- ============================================================

-- View raw product category data before transformation
-- Inspect: id, category, subcategory, maintenance flag
SELECT id, cat, subcat, maintenance
FROM bronze_erp_px_cat_g1v2;
