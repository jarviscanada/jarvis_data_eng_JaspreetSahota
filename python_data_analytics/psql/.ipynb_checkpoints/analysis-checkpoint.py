import pandas as pd
import numpy as np

# Analysis (Pandas + NumPy)
# Reads CSV exports from psql and generates chart-ready outputs

# Helpers
def pct(x):
    """Format decimal as percent string (e.g., 0.123 -> '12.3%')."""
    return f"{x:.1%}"

def money(x):
    """Format numeric as money-like string with commas and 2 decimals."""
    return f"{x:,.2f}"

# Output directory for generated chart/KPI CSVs
OUT_DIR = "."  # change to "exports_clean" if you want

# A1. Customer revenue concentration (top customers + Pareto)

# A1.1 Load customer revenue export
cust = pd.read_csv("customer_revenue.csv")

# A1.2 Clean + enforce numeric
cust = cust.dropna(subset=["customer_revenue"])
cust["customer_revenue"] = pd.to_numeric(cust["customer_revenue"], errors="coerce")
cust = cust.dropna(subset=["customer_revenue"])

# A1.3 Sort descending revenue for top-customer analysis
cust = cust.sort_values("customer_revenue", ascending=False).reset_index(drop=True)

# A1.4 Compute concentration metrics (top 5% / top 10% revenue share)
total_rev = cust["customer_revenue"].sum()
n = len(cust)

top5_n = max(1, int(np.ceil(n * 0.05)))
top10_n = max(1, int(np.ceil(n * 0.10)))

top5_share = cust.loc[:top5_n-1, "customer_revenue"].sum() / total_rev
top10_share = cust.loc[:top10_n-1, "customer_revenue"].sum() / total_rev

print("\n=== Customer Revenue Concentration ===")
print(f"Total revenue-generating customers: {n}")
print(f"Top 5% customers revenue share:  {pct(top5_share)}")
print(f"Top 10% customers revenue share: {pct(top10_share)}")

# A1.5 Export top customers table (bar chart)
TOP_N_CUSTOMERS = 10
cust_top = cust.head(TOP_N_CUSTOMERS)[["customer_id", "customer_revenue"]]
cust_top.to_csv(f"{OUT_DIR}/chart_top_customers.csv", index=False)

# A1.6 Export Pareto curve table (line chart)
cust_pareto = pd.read_csv("customer_pareto.csv")
cust_pareto = cust_pareto[["customer_share", "cum_revenue_share"]].copy()
cust_pareto.to_csv(f"{OUT_DIR}/chart_customer_pareto.csv", index=False)

# A2. SKU / product analysis (revenue vs volume + Pareto)

# A2.1 Top 10 SKUs by revenue (with description)
top_skus_rev = pd.read_csv("top10_skus_with_description.csv")
top_skus_rev["sku_revenue"] = pd.to_numeric(top_skus_rev["sku_revenue"], errors="coerce")
top_skus_rev = top_skus_rev.dropna(subset=["sku_revenue"])
top_skus_rev.to_csv(f"{OUT_DIR}/chart_top10_skus_revenue_with_desc.csv", index=False)

# A2.2 Top 10 SKUs by quantity sold (with description)
top_skus_qty = pd.read_csv("top10_skus_by_quantity_with_description.csv")
top_skus_qty["total_quantity_sold"] = pd.to_numeric(top_skus_qty["total_quantity_sold"], errors="coerce")
top_skus_qty = top_skus_qty.dropna(subset=["total_quantity_sold"])
top_skus_qty.to_csv(f"{OUT_DIR}/chart_top10_skus_quantity_with_desc.csv", index=False)

# A2.3 SKU Pareto curve + concentration metric (top 10% SKUs revenue share)
sku_pareto = pd.read_csv("sku_pareto.csv")
sku_pareto["sku_revenue"] = pd.to_numeric(sku_pareto["sku_revenue"], errors="coerce")
sku_pareto = sku_pareto.dropna(subset=["sku_revenue"]).sort_values("rn")

sku_total_rev = sku_pareto["sku_revenue"].sum()
sku_n = int(sku_pareto["total_skus"].max()) if "total_skus" in sku_pareto.columns else len(sku_pareto)

top10pct_skus_n = max(1, int(np.ceil(sku_n * 0.10)))
top10pct_sku_share = sku_pareto.loc[sku_pareto["rn"] <= top10pct_skus_n, "sku_revenue"].sum() / sku_total_rev

print("\n=== SKU Revenue Concentration ===")
print(f"Total revenue-generating SKUs: {sku_n}")
print(f"Top 10% SKUs revenue share: {pct(top10pct_sku_share)}")

# A2.4 Export SKU Pareto curve table (line chart)
sku_pareto_chart = sku_pareto[["sku_share", "cum_revenue_share"]].copy()
sku_pareto_chart.to_csv(f"{OUT_DIR}/chart_sku_pareto.csv", index=False)

# A3. Seasonality (monthly trend + MoM growth + peak month)

# A3.1 Load monthly revenue export
monthly = pd.read_csv("monthly_revenue.csv")
monthly["revenue"] = pd.to_numeric(monthly["revenue"], errors="coerce")
monthly = monthly.dropna(subset=["revenue"])

# A3.2 Convert YYYYMM to datetime for correct chronological sorting
monthly["month"] = pd.to_datetime(monthly["yyyymm"].astype(str) + "01", format="%Y%m%d", errors="coerce")
monthly = monthly.dropna(subset=["month"]).sort_values("month").reset_index(drop=True)

# A3.3 Compute peak month vs average month headline metrics
avg_month = monthly["revenue"].mean()
peak_row = monthly.loc[monthly["revenue"].idxmax()]
peak_month = peak_row["yyyymm"]
peak_rev = peak_row["revenue"]
peak_vs_avg = peak_rev / avg_month if avg_month != 0 else np.nan

print("\n=== Seasonality ===")
print(f"Average monthly revenue: {money(avg_month)}")
print(f"Peak month: {peak_month} with revenue {money(peak_rev)}")
print(f"Peak month vs average multiple: {peak_vs_avg:.2f}x")

# A3.4 Export monthly trend for charting
monthly_chart = monthly[["yyyymm", "revenue"]].copy()
monthly_chart.to_csv(f"{OUT_DIR}/chart_monthly_trend.csv", index=False)

# A3.5 Load + export MoM growth table
mom = pd.read_csv("monthly_revenue_mom.csv")
mom["revenue"] = pd.to_numeric(mom["revenue"], errors="coerce")
mom["mom_growth_rate"] = pd.to_numeric(mom["mom_growth_rate"], errors="coerce")
mom = mom.sort_values("yyyymm")
mom.to_csv(f"{OUT_DIR}/chart_monthly_mom.csv", index=False)

# A3.6 Print best/worst MoM changes (nice slide callouts)
mom_valid = mom.dropna(subset=["mom_growth_rate"]).copy()
if len(mom_valid) > 0:
    best = mom_valid.loc[mom_valid["mom_growth_rate"].idxmax()]
    worst = mom_valid.loc[mom_valid["mom_growth_rate"].idxmin()]
    print(f"Biggest MoM increase: {best['yyyymm']} ({pct(best['mom_growth_rate'])})")
    print(f"Biggest MoM decrease: {worst['yyyymm']} ({pct(worst['mom_growth_rate'])})")

# A4. Geography (revenue + AOV by country)

# A4.1 Load country metrics export
country = pd.read_csv("country_metrics.csv")

# A4.2 Ensure numeric columns are numeric
for col in ["total_revenue", "avg_order_value", "total_invoices"]:
    country[col] = pd.to_numeric(country[col], errors="coerce")

# A4.3 Sort countries by revenue descending
country = (
    country.dropna(subset=["total_revenue"])
           .sort_values("total_revenue", ascending=False)
           .reset_index(drop=True)
)

# A4.4 Headline: top 3 countries share of revenue
country_total_rev = country["total_revenue"].sum()
top_k = 3
top3_share = country.head(top_k)["total_revenue"].sum() / country_total_rev if country_total_rev != 0 else np.nan

print("\n=== Geography ===")
print(f"Top {top_k} countries revenue share: {pct(top3_share)}")

# A4.5 Export top countries table for charting
TOP_N_COUNTRIES = 10
country_top = country.head(TOP_N_COUNTRIES)[["country", "total_revenue", "avg_order_value", "total_invoices"]]
country_top.to_csv(f"{OUT_DIR}/chart_top_countries.csv", index=False)

# A4.6 Export high-AOV markets among top revenue countries (optional table)
aov_median = country_top["avg_order_value"].median()
high_aov = country_top[country_top["avg_order_value"] >= aov_median].copy()
high_aov.to_csv(f"{OUT_DIR}/table_high_aov_markets.csv", index=False)

# A5. Cancellations / revenue leakage (rate, lost revenue, hotspots)

# A5.1 Load cancellation summary (single row)
cxl = pd.read_csv("cancellation_summary.csv")

total_invoices = float(pd.to_numeric(cxl.loc[0, "total_invoices"], errors="coerce"))
cancelled_invoices = float(pd.to_numeric(cxl.loc[0, "cancelled_invoices"], errors="coerce"))
cancel_rate_pct = float(pd.to_numeric(cxl.loc[0, "cancellation_rate_pct"], errors="coerce"))
cancelled_rev_total = float(pd.to_numeric(cxl.loc[0, "cancelled_revenue_total"], errors="coerce"))

print("\n=== Cancellations / Revenue Leakage ===")
print(f"Total invoices: {int(total_invoices)}")
print(f"Cancelled invoices: {int(cancelled_invoices)} ({cancel_rate_pct:.2f}%)")
print(f"Cancelled revenue total (negative): {money(cancelled_rev_total)}")

# A5.2 Export cancellation KPI table (slide tiles)
kpi = pd.DataFrame([{
    "total_invoices": int(total_invoices),
    "cancelled_invoices": int(cancelled_invoices),
    "cancellation_rate_pct": round(cancel_rate_pct, 2),
    "cancelled_revenue_total": cancelled_rev_total
}])
kpi.to_csv(f"{OUT_DIR}/kpi_cancellations.csv", index=False)

# A5.3 Load cancellation-by-country table and export top hotspots
cxl_country = pd.read_csv("cancellation_by_country.csv")
for col in ["invoices", "cancelled_invoices", "cancellation_rate_pct"]:
    cxl_country[col] = pd.to_numeric(cxl_country[col], errors="coerce")

cxl_country = (
    cxl_country.dropna(subset=["cancellation_rate_pct"])
               .sort_values("cancellation_rate_pct", ascending=False)
)

TOP_CXL_COUNTRIES = 10
cxl_country.head(TOP_CXL_COUNTRIES).to_csv(f"{OUT_DIR}/chart_cancellation_by_country.csv", index=False)

print("\nTop cancellation-rate countries (sample):")
print(cxl_country.head(5)[["country", "invoices", "cancelled_invoices", "cancellation_rate_pct"]])

# A6. Gross vs net revenue KPI (overall leakage)

# A6.1 Load gross/net revenue export (single row)
rev = pd.read_csv("revenue_gross_net.csv")

gross = float(pd.to_numeric(rev.loc[0, "gross_revenue"], errors="coerce"))
net = float(pd.to_numeric(rev.loc[0, "net_revenue"], errors="coerce"))
leakage = gross - net

print("\n=== Gross vs Net Revenue ===")
print(f"Gross revenue (positive lines only): {money(gross)}")
print(f"Net revenue (incl returns/cancellations): {money(net)}")
print(f"Revenue leakage (gross - net): {money(leakage)}")

# A6.2 Export KPI table for slide tiles
kpi_rev = pd.DataFrame([{
    "gross_revenue": gross,
    "net_revenue": net,
    "revenue_leakage": leakage,
    "leakage_pct_of_gross": (leakage / gross * 100) if gross else np.nan
}])
kpi_rev.to_csv(f"{OUT_DIR}/kpi_revenue_gross_net.csv", index=False)
