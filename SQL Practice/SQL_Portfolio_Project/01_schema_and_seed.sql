-- ============================================================================
-- 01_schema_and_seed.sql
-- Three-Way Order-to-Cash (O2C) Reconciliation: Staging Tables & Sample Data
-- ============================================================================

DROP TABLE IF EXISTS salesforce_orders;
DROP TABLE IF EXISTS netsuite_invoices;
DROP TABLE IF EXISTS stripe_payouts;

-- 1. Upstream CRM: Salesforce Closed-Won Opportunities
CREATE TABLE salesforce_orders (
    sf_order_id      VARCHAR(50),
    customer_name    VARCHAR(100),
    close_date       DATE,
    gross_amount     DECIMAL(12, 2),
    discount_amount  DECIMAL(12, 2),
    stage            VARCHAR(50)
);

-- 2. ERP General Ledger Subledger: NetSuite Customer Invoices
CREATE TABLE netsuite_invoices (
    ns_invoice_id    VARCHAR(50),
    sf_order_ref     VARCHAR(50),
    invoice_date     DATE,
    posting_period   VARCHAR(20),
    invoice_amount   DECIMAL(12, 2),
    status           VARCHAR(50)
);

-- 3. Payment Gateway: Stripe Charges & Bank Payouts
CREATE TABLE stripe_payouts (
    stripe_charge_id VARCHAR(50),
    ns_invoice_ref   VARCHAR(50),
    charge_date      DATE,
    deposit_date     DATE,
    gross_amount     DECIMAL(12, 2),
    stripe_fee       DECIMAL(12, 2),
    net_payout       DECIMAL(12, 2),
    payout_status    VARCHAR(50)
);

-- ============================================================================
-- Seed Data (Includes real-world dirty keys, duplicates, splits, & cutoffs)
-- ============================================================================

INSERT INTO salesforce_orders VALUES
('SF-1001', 'Acme Corp',         '2026-11-03',  5000.00,   0.00, 'Closed Won'),
(' sf-1002 ', 'Globex Inc',      '2026-11-05',  3200.00, 200.00, 'Closed Won'),
('SF1003',  'Initech',           '2026-11-10',  4500.00,   0.00, 'Closed Won'),
('SF-1004', 'Umbrella Corp',     '2026-11-12',  8000.00, 500.00, 'Closed Won'),
('sf-1005', 'Stark Industries',  '2026-11-15', 12000.00,   0.00, 'Closed Won'),
('SF-1006', 'Wayne Enterprises', '2026-11-18',  6500.00, 500.00, 'Closed Won'),
('SF-1007', 'Cyberdyne Systems', '2026-11-22',  2500.00,   0.00, 'Closed Won'),
('SF-1008', 'Soylent Corp',      '2026-11-25',  4000.00,   0.00, 'Closed Won'),
('SF-1009', 'Massive Dynamic',   '2026-11-30',  9000.00,   0.00, 'Closed Won'),
('SF-1010', 'Hooli',             '2026-11-30',  3500.00,   0.00, 'Closed Won');

INSERT INTO netsuite_invoices VALUES
('INV-2001', 'SF-1001',   '2026-11-03', 'Nov 2026',  5000.00, 'Paid In Full'),
('INV-2002', 'SF1002',    '2026-11-05', 'Nov 2026',  3000.00, 'Paid In Full'),
('INV-2003', 'sf-1003 ',  '2026-11-10', 'Nov 2026',  4500.00, 'Paid In Full'),
('INV-2004', 'SF-1004',   '2026-11-12', 'Nov 2026',  7250.00, 'Paid In Full'),
('INV-2005', 'SF-1005',   '2026-11-15', 'Nov 2026', 12000.00, 'Paid In Full'),
('INV-2006', 'SF-1006',   '2026-11-18', 'Nov 2026',  6000.00, 'Paid In Full'),
('INV-2007', 'SF-1007',   '2026-11-22', 'Nov 2026',  2500.00, 'Open'),
('INV-2008', 'SF-1008',   '2026-11-25', 'Nov 2026',  4000.00, 'Paid In Full'),
('INV-2009', 'SF-1009',   '2026-11-30', 'Nov 2026',  9000.00, 'Paid In Full'),
('INV-2011', NULL,        '2026-11-28', 'Nov 2026',  1800.00, 'Paid In Full');

INSERT INTO stripe_payouts VALUES
('ch_001',  'INV-2001',  '2026-11-03', '2026-11-05', 5000.00, 145.30, 4854.70, 'paid'),
('ch_002',  'inv-2002 ', '2026-11-05', '2026-11-07', 3000.00,  87.30, 2912.70, 'paid'),
('ch_003',  'INV2003',   '2026-11-10', '2026-11-12', 4500.00, 130.80, 4369.20, 'paid'),
('ch_004',  'INV-2004',  '2026-11-12', '2026-11-14', 7250.00, 210.55, 7039.45, 'paid'),
('ch_005a', 'INV-2005',  '2026-11-15', '2026-11-17', 7000.00, 203.30, 6796.70, 'paid'),
('ch_005b', 'INV-2005',  '2026-11-15', '2026-11-17', 5000.00, 145.30, 4854.70, 'paid'),
('ch_006',  'INV-2006',  '2026-11-18', '2026-11-20', 6000.00, 174.30, 5825.70, 'paid'),
('ch_008',  'INV-2008',  '2026-11-25', '2026-11-27', 4000.00, 116.30, 3883.70, 'paid'),
('ch_008',  'INV-2008',  '2026-11-25', '2026-11-27', 4000.00, 116.30, 3883.70, 'paid'),
('ch_009',  'INV-2009',  '2026-11-30', '2026-12-02', 9000.00, 261.30, 8738.70, 'paid'),
('ch_011',  'INV-2011',  '2026-11-28', '2026-11-30', 1800.00,  52.50, 1747.50, 'paid');
