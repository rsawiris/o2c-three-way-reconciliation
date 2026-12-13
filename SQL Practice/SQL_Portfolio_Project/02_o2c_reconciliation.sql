DROP VIEW IF EXISTS v_o2c_reconciliation;

CREATE VIEW v_o2c_reconciliation AS
-- 1. Clean & Normalize Keys (Salesforce & NetSuite)
WITH salesforce_orders_clean AS (
  SELECT 
    sf_order_id                                              AS sf_raw_order_id,
    REPLACE(UPPER(TRIM(sf_order_id)), '-', '')               AS sf_clean_order_id,
    customer_name,
    close_date,
    COALESCE(gross_amount, 0)                                AS gross_amount,
    COALESCE(discount_amount, 0)                             AS discount_amount,
    COALESCE(gross_amount, 0) - COALESCE(discount_amount, 0) AS net_amount
  FROM salesforce_orders
),

netsuite_invoices_clean AS (
  SELECT
    ns_invoice_id,
    REPLACE(UPPER(TRIM(ns_invoice_id)), '-', '') AS ns_clean_id,
    REPLACE(UPPER(TRIM(sf_order_ref)), '-', '')  AS sf_clean_order_ref,
    invoice_date,
    posting_period,
    COALESCE(invoice_amount, 0)                  AS invoice_amount,
    status
  FROM netsuite_invoices
),

-- 2. Deduplicate Stripe Webhooks & Aggregate Split Payments
stripe_dedup AS (
  SELECT 
    stripe_charge_id                                AS stripe_raw_charge_id,
    REPLACE(UPPER(TRIM(stripe_charge_id)), '_', '') AS stripe_charge_id_clean,
    REPLACE(UPPER(TRIM(ns_invoice_ref)), '-', '')   AS ns_clean_invoice_ref,
    charge_date,
    deposit_date,
    gross_amount,
    stripe_fee,
    net_payout,
    payout_status, 
    ROW_NUMBER() OVER (
    PARTITION BY REPLACE(UPPER(TRIM(stripe_charge_id)), '_', '') 
      ORDER BY charge_date
    ) AS row_num
  FROM stripe_payouts
),

stripe_agg AS (
  SELECT 
    ns_clean_invoice_ref,
    COUNT(stripe_charge_id_clean)  AS payment_count,
    MIN(charge_date)               AS charge_date,
    MAX(deposit_date)              AS deposit_date,
    SUM(COALESCE(gross_amount, 0)) AS gross_amount,
    SUM(COALESCE(stripe_fee, 0))   AS stripe_fee,
    SUM(COALESCE(net_payout, 0))   AS net_payout
  FROM stripe_dedup
  WHERE row_num = 1
  GROUP BY ns_clean_invoice_ref
)

-- 3. Three-Way Full Outer Join, Variance Calculations & Status Flags
SELECT 
  COALESCE(sf.sf_clean_order_id, 'Missing Sales Order') AS salesforce_order_id,
  COALESCE(st.payment_count, 0)                         AS stripe_payment_ct,
  COALESCE(ns.ns_clean_id, 'Missing NS Invoice')        AS netsuite_invoice_id,

  COALESCE(sf.gross_amount, 0)                          AS sf_gross_sale_amount,
  COALESCE(sf.discount_amount, 0)                       AS sf_discount_amount,
  COALESCE(sf.net_amount, 0)                            AS sf_net_amount,

  COALESCE(ns.invoice_amount, 0)                        AS ns_invoice_amount,

  COALESCE(st.gross_amount, 0)                          AS st_gross_payout,
  COALESCE(st.stripe_fee, 0)                            AS total_st_fee,
  COALESCE(st.net_payout, 0)                            AS net_st_payout,

  COALESCE(sf.net_amount, 0) - COALESCE(st.gross_amount, 0)     AS sf_st_variance,
  COALESCE(ns.invoice_amount, 0) - COALESCE(st.gross_amount, 0) AS ns_st_variance,
  COALESCE(ns.invoice_amount, 0) - COALESCE(sf.net_amount, 0)   AS ns_sf_variance,

  CASE 
    WHEN sf.sf_clean_order_id IS NULL THEN 'Missing Sales Order'
    WHEN ns.ns_clean_id       IS NULL THEN 'Missing NS Invoice'
    WHEN st.payment_count     IS NULL THEN 'Missing Stripe Payout'
    WHEN ROUND(ABS(COALESCE(sf.net_amount, 0) - COALESCE(ns.invoice_amount, 0)), 2) > 0.01
      THEN 'SF/NS Amount Variance'
    WHEN ROUND(ABS(COALESCE(ns.invoice_amount, 0) - COALESCE(st.gross_amount, 0)), 2) > 0.01
      THEN 'NS/Stripe Amount Variance'
    WHEN STRFTIME('%Y-%m', ns.invoice_date) <> STRFTIME('%Y-%m', st.deposit_date) 
      THEN 'Month End Timing Delay'
    ELSE 'Reconciled In Period'
  END AS recon_status
FROM salesforce_orders_clean AS sf
FULL OUTER JOIN netsuite_invoices_clean AS ns 
  ON sf.sf_clean_order_id = ns.sf_clean_order_ref
FULL OUTER JOIN stripe_agg AS st
  ON st.ns_clean_invoice_ref = ns.ns_clean_id;

-- 4. Executive Summary Grouped by Reconciliation Status
SELECT 
  recon_status,
  COUNT(*)                  AS transaction_count,
  SUM(sf_gross_sale_amount) AS total_sf_gross,
  SUM(sf_discount_amount)   AS total_sf_discount,
  SUM(sf_net_amount)        AS total_sf_net,
  SUM(ns_invoice_amount)    AS total_ns_invoiced,
  SUM(st_gross_payout)      AS total_st_gross,
  SUM(total_st_fee)         AS total_st_fees, 
  SUM(net_st_payout)        AS total_st_net_cash, 
  SUM(sf_st_variance)       AS total_sf_st_variance,
  SUM(ns_st_variance)       AS total_ns_st_variance,
  SUM(ns_sf_variance)       AS total_ns_sf_variance
FROM v_o2c_reconciliation
GROUP BY recon_status
ORDER BY transaction_count DESC, total_sf_net DESC
;