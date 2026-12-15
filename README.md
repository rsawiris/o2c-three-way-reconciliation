# Order-to-Cash (O2C) Three-Way Reconciliation & Controls Suite

End-to-end financial systems portfolio demonstrating **preventive integration controls** and **automated three-way reconciliation** across **Salesforce (CRM)**, **NetSuite (ERP)**, and **Stripe (Payment Processor)**—built with **Workato**, **SQL**, **Python (`pandas` / `NumPy`)**, and **Excel**.

---

## Business Problem & Two-Layer Architecture

In high-volume B2B SaaS environments, revenue data frequently drifts across upstream CRM bookings, ERP billing records, and payment gateway payouts due to inconsistent ID formatting, duplicate webhook retries, split customer payments, and month-end cutoff delays.

This repository implements a **two-layer control framework** across all three systems:

1. **Preventive Integration Controls (`Workato Practice/`):** Real-time HTTP webhook recipe (`O2C_Webhook_Validation_and_Sync`) simulating NetSuite ERP ledger controls via custom Workato Lookup Tables (`NS_O2C_Ledger` and `O2C_Error_Audit_Log`):
   * **ID Normalization:** Standardizes `clean_sf_id`, `clean_inv_id`, and `clean_charge_id` on ingestion.
   * **Completeness Gate:** Blocks payloads missing required Salesforce or NetSuite IDs (catching orphan invoice `INV-2011` / `ch_011`).
   * **Idempotency Gate:** Queries `NS_O2C_Ledger` and blocks duplicate Stripe webhook retries before posting (catching repeated charge `ch_008` on `SF-1008` / `INV-2008`).
   * **Variance Gate:** Evaluates `(sf_net_amt.to_f - ns_inv_amt.to_f).abs > 0.01` to hold mismatched invoices for review (catching the `$250.00` discrepancy on `SF-1004` / `INV-2004`).
   * **Audit Logging & Ledger Sync:** Routes all blocked events to `O2C_Error_Audit_Log` with timestamps and reason codes, while stamping validated `charge_id` values onto `NS_O2C_Ledger`.
2. **Detective Month-End Close Reconciliation (`SQL Practice/`, `Python Practice/`, `Excel Practice/`):** Automated three-way outer join (`Salesforce` ↔ `NetSuite` ↔ `Stripe`) reconciling **11 transactions ($58,200.00 gross / $57,000.00 net bookings)** to the exact penny across all three analytical stacks.

---

## Reconciliation Summary (Nov 2026 Close)

| Reconciliation Status | Txn Count | SF Net Bookings | NS Invoiced | Stripe Gross | Stripe Fees | Stripe Net Cash | SF vs. Stripe Var | NS vs. Stripe Var | NS vs. SF Var |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Reconciled In Period** | 6 | $34,500.00 | $34,500.00 | $34,500.00 | $1,002.60 | $33,497.40 | $0.00 | $0.00 | $0.00 |
| **Month End Timing Delay** | 1 | $9,000.00 | $9,000.00 | $9,000.00 | $261.30 | $8,738.70 | $0.00 | $0.00 | $0.00 |
| **SF/NS Amount Variance** | 1 | $7,500.00 | $7,250.00 | $7,250.00 | $210.55 | $7,039.45 | $250.00 | $0.00 | -$250.00 |
| **Missing NS Invoice** | 1 | $3,500.00 | $0.00 | $0.00 | $0.00 | $0.00 | $3,500.00 | $0.00 | -$3,500.00 |
| **Missing Stripe Payout** | 1 | $2,500.00 | $2,500.00 | $0.00 | $0.00 | $0.00 | $2,500.00 | $2,500.00 | $0.00 |
| **Missing Sales Order** | 1 | $0.00 | $1,800.00 | $1,800.00 | $52.50 | $1,747.50 | -$1,800.00 | $0.00 | $1,800.00 |
| **Grand Total** | **11** | **$57,000.00** | **$55,050.00** | **$52,550.00** | **$1,526.95** | **$51,023.05** | **$4,450.00** | **$2,500.00** | **-$1,950.00** |

### Key Edge Cases & Accounting Controls Handled
* **Split Payments (`SF1005` / `INV2005`):** Collapsed two partial Stripe charges (`ch_005a` + `ch_005b` totaling `$12,000.00`) to invoice grain prior to joining, preventing fan-out duplication.
* **Duplicate Webhook Suppression (`SF1008` / `INV2008`):** Deduplicated repeated Stripe webhook delivery (`ch_008`) via deterministic earliest-charge filtering (`ROW_NUMBER()` in SQL, `.drop_duplicates()` in Python, and `row_num = 1` helper filtering inside `SUMIFS` in Excel).
* **GAAP Cutoff & Timing (`SF1009` / `INV2009`):** Isolated `$9,000.00` invoiced Nov 30 (`2026-11`) and settled Dec 2 (`2026-12`) as a `Month End Timing Delay` rather than a dollar variance.
* **Billing & Completeness Exceptions:** Flagged under-billed invoice `INV2004` (`-$250.00`), unbilled Closed-Won order `SF1010` (`$3,500.00`), unpaid open invoice `INV2007` (`$2,500.00`), and orphan payout `INV2011` (`$1,800.00`).

---

## Visual Previews

### Workato Preventive Controls & Lookup Tables
![Workato Recipe Flow](Workato%20Practice/Workato_Recipe_1.png)
![Workato Variance & Ledger Gate](Workato%20Practice/Workato_Recipe_3.png)
![Simulated NetSuite Ledger After Sync](Workato%20Practice/NS_O2C_Ledger_After.png)
![Error Audit Log Exceptions](Workato%20Practice/Error_Audit_Log_After.png)

### Excel Close Model — Executive Summary & Reconciliation Detail
![Executive Summary Left](Excel%20Practice/executive_summary_01.png)
![Executive Summary Right](Excel%20Practice/executive_summary_02.png)
![Reconciliation Detail Left](Excel%20Practice/recon_01.png)
![Reconciliation Detail Right](Excel%20Practice/recon_02.png)

---

## Repository Structure

* **`Workato Practice/`** — Webhook validation recipe screenshots (`Workato_Recipe_1–3.png`), before/after states of simulated ERP lookup tables (`NS_O2C_Ledger`, `O2C_Error_Audit_Log`), and job execution history (`Job_History.png`).
* **`SQL Practice/SQL_Portfolio_Project/`** — Database DDL/seed script (`01_schema_and_seed.sql`) and multi-CTE reconciliation view (`02_o2c_reconciliation.sql`) using `FULL OUTER JOIN`, `ROW_NUMBER()`, and `CASE WHEN` exception routing.
* **`Python Practice/`** — Vectorized `pandas` and `NumPy` reconciliation pipeline (`o2c_reconciliation.py`), raw CSV inputs, `requirements.txt`, and exported detail/summary CSVs.
* **`Excel Practice/`** — Non-destructive close workbook (`o2c_three_way_reconciliation.xlsx`) built with dynamic arrays (`UNIQUE`, `VSTACK`), `XLOOKUP`, `SUMIFS`, `IFS`, PivotTables, conditional formatting, and executive summary tab screenshots.

---

> *Note: All transaction records, customer IDs, and ledger tables in this repository use synthetic B2B SaaS sample data modeled to replicate real-world Order-to-Cash edge cases.*

