import os
import pandas as pd
import numpy as np

os.chdir(os.path.dirname(os.path.abspath(__file__)))

sf_df = pd.read_csv("salesforce_orders.csv")
ns_df = pd.read_csv("netsuite_invoices.csv")
st_df = pd.read_csv("stripe_payouts.csv")

#1. Extract and normalize IDs

def string_cleanup(col):
    return (
        col.astype("string")
        .str.strip()
        .str.upper()
        .str.replace("-", "")
        .str.replace("_", "")
    )

sf_df["clean_sf_order_id"] = string_cleanup(sf_df["sf_order_id"])

ns_df["clean_ns_invoice_id"] = string_cleanup(ns_df["ns_invoice_id"])
ns_df["clean_sf_order_ref"] = string_cleanup(ns_df["sf_order_ref"])

st_df["clean_stripe_charge_id"] = string_cleanup(st_df["stripe_charge_id"])
st_df["clean_ns_invoice_ref"] = string_cleanup(st_df["ns_invoice_ref"])

sf_df["sf_net_amount"] = sf_df["gross_amount"].fillna(0) - sf_df["discount_amount"].fillna(0)

#2. Deduplicate and Aggregate Stripe Payouts 

st_dedup = (
    st_df.sort_values("charge_date")
    .drop_duplicates(subset=["clean_stripe_charge_id"], keep="first")
)

st_agg = (
    st_dedup.groupby("clean_ns_invoice_ref", as_index=False)
    .agg(
        payment_count=("clean_stripe_charge_id", "count"),
        charge_date=("charge_date", "min"),
        deposit_date=("deposit_date", "max"),
        st_gross_payout=("gross_amount", "sum"),
        total_st_fee=("stripe_fee", "sum"),
        net_st_payout=("net_payout", "sum")
    )
)

#3. Three-Way Outer Join & Variance Audit

sf_ns = pd.merge(
    sf_df,
    ns_df,
    left_on="clean_sf_order_id",
    right_on="clean_sf_order_ref",
    how="outer",
)

merged_df = pd.merge(
    sf_ns,
    st_agg,
    left_on="clean_ns_invoice_id",
    right_on="clean_ns_invoice_ref",
    how="outer",
)

sf_net = merged_df["sf_net_amount"].fillna(0)
ns_inv = merged_df["invoice_amount"].fillna(0)
st_gross = merged_df["st_gross_payout"].fillna(0)

ns_month = merged_df["invoice_date"].astype("string").str.slice(0, 7)
st_month = merged_df["deposit_date"].astype("string").str.slice(0, 7)

conditions = [
    merged_df["clean_sf_order_id"].isna(),
    merged_df["clean_ns_invoice_id"].isna(),
    merged_df["payment_count"].isna(),
    (sf_net - ns_inv).abs().round(2) > 0.01,
    (ns_inv - st_gross).abs().round(2) > 0.01,
    (ns_month != st_month).fillna(False),
]

choices = [
    "Missing Sales Order",
    "Missing NS Invoice",
    "Missing Stripe Payout",
    "SF/NS Amount Variance",
    "NS/Stripe Amount Variance",
    "Month End Timing Delay",
]

recon_df = pd.DataFrame({
    "salesforce_order_id": merged_df["clean_sf_order_id"].fillna("Missing Sales Order"),
    "stripe_payment_ct": merged_df["payment_count"].fillna(0).astype(int),
    "netsuite_invoice_id": merged_df["clean_ns_invoice_id"].fillna("Missing NS Invoice"),
    "sf_gross_sale_amount": merged_df["gross_amount"].fillna(0),
    "sf_discount_amount": merged_df["discount_amount"].fillna(0),
    "sf_net_amount": sf_net,
    "ns_invoice_amount": ns_inv,
    "st_gross_payout": st_gross,
    "total_st_fee": merged_df["total_st_fee"].fillna(0),
    "net_st_payout": merged_df["net_st_payout"].fillna(0),
    "sf_st_variance": sf_net - st_gross,
    "ns_st_variance": ns_inv - st_gross,
    "ns_sf_variance": ns_inv - sf_net,
    "recon_status": np.select(conditions, choices, default="Reconciled In Period"),
})

#4. Executive Summary & CSV Export
summary_df = (
    recon_df.groupby("recon_status", as_index=False)
    .agg(
        transaction_count=("recon_status", "count"),
        total_sf_gross=("sf_gross_sale_amount", "sum"),
        total_sf_discount=("sf_discount_amount", "sum"),
        total_sf_net=("sf_net_amount", "sum"),
        total_ns_invoiced=("ns_invoice_amount", "sum"),
        total_st_gross=("st_gross_payout", "sum"),
        total_st_fees=("total_st_fee", "sum"),
        total_st_net_cash=("net_st_payout", "sum"),
        total_sf_st_variance=("sf_st_variance", "sum"),
        total_ns_st_variance=("ns_st_variance", "sum"),
        total_ns_sf_variance=("ns_sf_variance", "sum"),
    )
    .sort_values(
        by=["transaction_count", "total_sf_net"],
        ascending=[False, False],
    )
)

recon_df.to_csv("o2c_reconciliation_detail.csv", index=False)
summary_df.to_csv("o2c_reconciliation_summary.csv", index=False)
