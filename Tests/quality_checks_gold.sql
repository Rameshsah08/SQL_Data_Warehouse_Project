
/*
===============================================================================
Quality Checks — 🥇 Gold Layer
===============================================================================
Script Purpose:
    This script performs quality checks to validate the integrity, consistency,
    and accuracy of the Gold Layer. These checks ensure:
    - Uniqueness of surrogate keys in dimension tables.
    - Referential integrity between fact and dimension tables.
    - Validation of relationships in the data model for analytical purposes.
    - Fact table has valid date logic and no broken KPI calculations.
    - All foreign keys in the fact table resolve to valid dimension records.

Usage Notes:
    - Run these checks AFTER loading data into the Gold Layer.
    - Investigate and resolve any discrepancies found during the checks.
    - Expectation for most checks: No rows returned = ✅ Data is clean.
===============================================================================
*/


-- ====================================================================
-- Checking 'gold.dim_customers'
-- ====================================================================

-- Check for Uniqueness of Customer Key in gold.dim_customers
-- Duplicate surrogate keys would break joins with the fact table
-- Expectation: No Results
SELECT 
    customer_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;

-- Check for NULL values in critical customer dimension fields
-- NULL customer keys or names would cause broken joins and reporting gaps
-- Expectation: No Results
SELECT *
FROM gold.dim_customers
WHERE customer_key IS NULL
   OR customer_id  IS NULL
   OR first_name   IS NULL
   OR last_name    IS NULL;

-- Check for Data Standardization & Consistency in gender field
-- Expectation: Only 'Male', 'Female', 'N/A'
SELECT DISTINCT gender
FROM gold.dim_customers
ORDER BY gender;

-- Check for Data Standardization & Consistency in country field
-- Expectation: Only full country names (e.g. 'Germany', 'United States', 'N/A')
SELECT DISTINCT country
FROM gold.dim_customers
ORDER BY country;

-- Full view of the customer dimension for manual spot-check
-- Verify: all attributes are populated and correctly formatted
SELECT * FROM gold.dim_customers;


-- ====================================================================
-- Checking 'gold.dim_products'
-- ====================================================================

-- Check for Uniqueness of Product Key in gold.dim_products
-- Duplicate surrogate keys would break joins with the fact table
-- Expectation: No Results
SELECT 
    product_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;

-- Check for NULL values in critical product dimension fields
-- NULL product keys or names would cause broken joins and missing reports
-- Expectation: No Results
SELECT *
FROM gold.dim_products
WHERE product_key  IS NULL
   OR product_id   IS NULL
   OR product_name IS NULL;

-- Check for negative or NULL product costs (invalid pricing data)
-- Expectation: No Results
SELECT *
FROM gold.dim_products
WHERE product_cost < 0
   OR product_cost IS NULL;

-- Check for Data Standardization & Consistency in product line field
-- Expectation: Only known, clean product line values
SELECT DISTINCT product_line
FROM gold.dim_products
ORDER BY product_line;

-- Check for Data Standardization & Consistency in category field
-- Expectation: Only known, clean category values
SELECT DISTINCT category
FROM gold.dim_products
ORDER BY category;

-- Full view of the product dimension for manual spot-check
-- Verify: categories, costs, and line values are present and accurate
SELECT * FROM gold.dim_products;


-- ====================================================================
-- Checking 'gold.fact_sales'
-- ====================================================================

-- Full view of the fact table for manual spot-check
SELECT * FROM gold.fact_sales;

-- Check for NULL values in key fact table fields
-- NULL keys would break joins; NULL measures would break aggregations
-- Expectation: No Results
SELECT *
FROM gold.fact_sales
WHERE customer_key IS NULL
   OR product_key  IS NULL
   OR order_date   IS NULL
   OR sales_amount IS NULL
   OR quantity     IS NULL
   OR price        IS NULL;

-- Check for illogical date order: order date should never be after shipping date
-- Expectation: No Results
SELECT *
FROM gold.fact_sales
WHERE order_date > shipping_date;

-- Check for illogical date order: order date should never be after due date
-- Expectation: No Results
SELECT *
FROM gold.fact_sales
WHERE order_date > due_date;

-- Validate core sales KPI: sales amount must equal quantity × price
-- Any mismatch indicates a calculation error upstream in the pipeline
-- Expectation: No Results
SELECT *
FROM gold.fact_sales
WHERE sales_amount != quantity * price
   OR sales_amount IS NULL
   OR sales_amount <= 0;

-- Check for non-positive quantity or price values in the fact table
-- Expectation: No Results
SELECT *
FROM gold.fact_sales
WHERE quantity <= 0
   OR price    <= 0;


-- ====================================================================
-- Referential Integrity: fact_sales → dim_customers & dim_products
-- ====================================================================

-- Check the data model connectivity between fact and both dimensions
-- Orphaned records (NULL after LEFT JOIN) = broken foreign key relationship
-- This would cause missing data in dashboards and aggregated reports
-- Expectation: No Results
SELECT *
FROM gold.fact_sales AS f
LEFT JOIN gold.dim_customers AS c
    ON c.customer_key = f.customer_key
LEFT JOIN gold.dim_products AS p
    ON p.product_key  = f.product_key
WHERE p.product_key  IS NULL
   OR c.customer_key IS NULL;

-- Separate check: sales records with no matching customer
-- Expectation: No Results
SELECT *
FROM gold.fact_sales AS f
LEFT JOIN gold.dim_customers AS c
    ON c.customer_key = f.customer_key
WHERE c.customer_key IS NULL;

-- Separate check: sales records with no matching product
-- Expectation: No Results
SELECT *
FROM gold.fact_sales AS f
LEFT JOIN gold.dim_products AS p
    ON p.product_key = f.product_key
WHERE p.product_key IS NULL;
