"""
Step 1 of 2: clean the raw KoDes CSV.

Removes the rows that are not customer transactions (rules R1-R4) and fixes the
values that break the business rules (corrections C1-C7). The result is one clean
flat file with the raw CSV's 8 columns, in the same order, plus two new ones:

    data/clean/online_retail_clean.csv.gz
    Invoice, LineNo, StockCode, Description, Quantity, InvoiceDate, Price,
    Customer ID, Country, IsGuest

- LineNo: position of the line on its invoice, so (Invoice, LineNo) identifies a row
- IsGuest: 1 when the line had no customer ID and now belongs to the guest account

Every removed row is written to data/clean/rejected_rows.csv.gz with the rule that
removed it, and every step is counted in data/clean/cleaning_report.json, so the
full dataset is accounted for (kept + rejected = raw).

Step 2, scripts/build_tables.py, checks the clean file and splits it into the 3NF
tables for the database.

Usage:  python3 scripts/clean_data.py data/raw/online_retail_data.csv.gz
"""
import gzip
import json
import sys
from decimal import Decimal
from pathlib import Path

import numpy as np
import pandas as pd

RAW = Path(sys.argv[1] if len(sys.argv) > 1 else "data/raw/online_retail_data.csv.gz")
OUT = Path("data/clean")
OUT.mkdir(parents=True, exist_ok=True)
CLEAN_CSV = OUT / "online_retail_clean.csv.gz"

SRC_COLS = ["Invoice", "StockCode", "Description", "Quantity", "InvoiceDate", "Price", "Customer ID", "Country"]
CLEAN_COLS = ["Invoice", "LineNo", "StockCode", "Description", "Quantity", "InvoiceDate", "Price",
              "Customer ID", "Country", "IsGuest"]

# Codes that are bookkeeping or test entries, not customer transactions
INTERNAL_CODES = {"B", "TEST001", "TEST002", "AMAZONFEE", "CRUK", "ADJUST", "ADJUST2"}
COUNTRY_RENAMES = {"EIRE": "Ireland", "RSA": "South Africa", "USA": "United States"}
# Guest checkouts share one account. Real customer IDs start at 12346 and new customers
# continue from the auto_increment counter (18288), so ID 1 never collides
GUEST_ID = 1

raw = pd.read_csv(RAW, dtype=str, keep_default_na=False)
raw.insert(0, "source_line", np.arange(2, len(raw) + 2))  # Line number in the CSV (header is line 1)

steps, fixes, rejected = [], [], []  # Removal rules R1-R4, corrections C1-C7


def revenue(frame: pd.DataFrame) -> Decimal:
    return sum((Decimal(q) * Decimal(p) for q, p in zip(frame["Quantity"], frame["Price"])), Decimal("0"))


def drop(frame: pd.DataFrame, mask: pd.Series, step: str, reason: str) -> pd.DataFrame:
    removed = frame[mask]
    if len(removed):
        rejected.append(removed[["source_line"] + SRC_COLS].assign(reason=reason))
    steps.append({
        "step": step,
        "rule": reason,
        "rows_removed": int(mask.sum()),
        "rows_remaining": int((~mask).sum()),
        "examples": removed[SRC_COLS].head(3).to_dict(orient="records"),
    })
    return frame[~mask].copy()


def price_text(p: str) -> str:
    """Two decimals, or three when the price needs them (0.001)"""
    d = Decimal(p)
    return f"{d:.2f}" if d == d.quantize(Decimal("0.01")) else f"{d:.3f}"


def write_csv_gz(frame: pd.DataFrame, path: Path) -> None:
    """CSV inside gzip with a fixed timestamp, so the same data always gives the same file"""
    text = frame.to_csv(index=False, lineterminator="\n")
    with open(path, "wb") as f, gzip.GzipFile(filename="", mode="wb", fileobj=f, mtime=0, compresslevel=9) as gz:
        gz.write(text.encode("utf-8"))


df = raw.copy()
summary = {"raw_rows": int(len(raw)), "raw_invoices": int(raw.Invoice.nunique()), "raw_revenue": str(revenue(raw))}

# R1. Exact duplicates: identical in all 8 columns, including the timestamp to the minute
df = drop(df, df.duplicated(subset=SRC_COLS, keep="first"), "r1", "exact duplicate of an earlier row")

# C1, C2. Standardise text (no rows removed)
before_code, before_desc = df["StockCode"].copy(), df["Description"].copy()
for col in ["Invoice", "StockCode", "Description", "Customer ID", "Country"]:
    df[col] = df[col].str.strip()
df["StockCode"] = df["StockCode"].str.upper()
df["Description"] = df["Description"].str.replace(r"\s+", " ", regex=True)
fixes.append({"fix": "c1", "rule": "stock codes trimmed and upper-cased (e.g. 15056bl -> 15056BL)",
              "values_changed": int((before_code != df["StockCode"]).sum())})
fixes.append({"fix": "c2", "rule": "descriptions trimmed and repeated spaces collapsed",
              "values_changed": int((before_desc != df["Description"]).sum())})

prefix = df["Invoice"].str.extract(r"^([A-Z]*)")[0]

# R2. Bookkeeping / test entries (bad-debt adjustments, Amazon fees, charity commission, manual adjustments, test products)
mask = (prefix == "A") | df["StockCode"].isin(INTERNAL_CODES)
df = drop(df, mask, "r2", "internal bookkeeping or test entry, not a customer transaction")

# R3. Price 0 with no customer: warehouse adjustments (damaged, lost, found, '?', blank descriptions)
# and free items on guest orders. Neither has a sale value or a buyer
price = df["Price"].astype(float)
no_customer = df["Customer ID"] == ""
df = drop(df, (price == 0) & no_customer, "r3", "zero-price line with no customer (stock adjustment or free item)")

# R4. Quantity sign must match the document type: 'C' credit notes negative, normal invoices positive
qty = df["Quantity"].astype(int)
is_credit = df["Invoice"].str.startswith("C")
mask = (is_credit & (qty > 0)) | (~is_credit & (qty < 0)) | (qty == 0)
df = drop(df, mask, "r4", "quantity sign does not match the document type")

# Sanity checks after removals
price = df["Price"].astype(float)
assert (df["Description"] != "").all(), "blank descriptions left"
assert (price >= 0).all(), "negative prices left"
assert (df["Price"].str.split(".").str[1].fillna("").str.len() <= 3).all()

# C3. Invoice -> InvoiceDate: a few invoices span 1-9 minutes; use the first timestamp
dates = df.groupby("Invoice")["InvoiceDate"].transform("min")
fixes.append({"fix": "c3", "rule": "invoice date set to the earliest timestamp of the invoice",
              "invoices_changed": int(df.loc[dates != df["InvoiceDate"], "Invoice"].nunique())})
df["InvoiceDate"] = dates

# C4. Standard country names
fixes.append({"fix": "c4", "rule": "country labels standardised: " + ", ".join(f"{k} -> {v}" for k, v in COUNTRY_RENAMES.items()),
              "rows_changed": int(df["Country"].isin(COUNTRY_RENAMES).sum())})
df["Country"] = df["Country"].replace(COUNTRY_RENAMES)

# C5. Every invoice must have exactly one country. A customer may order from several, so the
# country stays on the invoice as recorded and nothing is changed here
by_invoice = df.groupby("Invoice")["Country"].nunique()
if not by_invoice.eq(1).all() or df["Country"].isna().any() or df["Country"].eq("").any():
    raise ValueError("missing or conflicting invoice country")
multi = df.loc[df["Customer ID"] != ""].groupby("Customer ID")["Country"].nunique()
fixes.append({"fix": "c5", "rule": "one country per invoice checked, kept as recorded",
              "invoices_checked": len(by_invoice), "rows_changed": 0,
              "customers_with_multiple_countries": int(multi.gt(1).sum())})

# C6. StockCode -> Description: one canonical description per stock code (most frequent, tie: most recent)
desc = (df.groupby(["StockCode", "Description"]).agg(n=("Invoice", "size"), last=("InvoiceDate", "max")).reset_index()
        .sort_values(["StockCode", "n", "last"], ascending=[True, False, False]).drop_duplicates("StockCode")
        .set_index("StockCode")["Description"])
n_desc = df.groupby("StockCode")["Description"].nunique()
fixes.append({"fix": "c6", "rule": "one canonical description per stock code (most frequent, tie: most recent)",
              "products_changed": int((n_desc > 1).sum()),
              "rows_changed": int((df["Description"] != df["StockCode"].map(desc)).sum())})
df["Description"] = df["StockCode"].map(desc)

# C7. Guest checkouts: rows without a customer ID go to the guest account. The invoice keeps
# its country, so one account covers every country
is_guest = df["Customer ID"] == ""
guest_invoices = int(df.loc[is_guest, "Invoice"].nunique())
fixes.append({"fix": "c7", "rule": f"rows without Customer ID assigned to the guest account (id {GUEST_ID})",
              "rows_changed": int(is_guest.sum()), "invoices_changed": guest_invoices})
df["Customer ID"] = np.where(is_guest, str(GUEST_ID),
                             df["Customer ID"].str.replace(r"\.0$", "", regex=True))  # 13085.0 -> 13085
df["IsGuest"] = is_guest.astype(int)

# Line number inside each invoice, in the order of the source file
df["LineNo"] = df.groupby("Invoice").cumcount() + 1
df["Price"] = df["Price"].map(price_text)

# Lines that differ only by LineNo once the fixes are applied (a minute apart, or a
# spelling variant of the description): separate lines in the raw file, kept as such
same = df.duplicated(subset=SRC_COLS, keep=False)

# ---------------------------------------------------------------- Write
write_csv_gz(df[CLEAN_COLS], CLEAN_CSV)
rej = pd.concat(rejected)
write_csv_gz(rej, OUT / "rejected_rows.csv.gz")

summary.update({
    "kept_rows": int(len(df)),
    "rejected_rows": int(len(rej)),
    "kept_plus_rejected_equals_raw": int(len(df) + len(rej)) == int(len(raw)),
    "kept_invoices": int(df.Invoice.nunique()),
    "kept_revenue": str(revenue(df)),
    "clean_csv": str(CLEAN_CSV),
    "clean_columns": CLEAN_COLS,
    "registered_customers": int(df.loc[df.IsGuest == 0, "Customer ID"].nunique()),
    "guest_invoices": guest_invoices,
    "stock_codes": int(df.StockCode.nunique()),
    "countries": int(df.Country.nunique()),
    "zero_price_lines_kept": int((df.Price.astype(float) == 0).sum()),
    "lines_identical_except_line_no": int(same.sum()),
})
fixes.sort(key=lambda f: f["fix"])
report = {"summary": summary, "removal_rules": steps, "corrections": fixes,
          "rejected_by_reason": rej["reason"].value_counts().to_dict(),
          "lines_identical_except_line_no": df.loc[same, CLEAN_COLS].to_dict(orient="records")}
(OUT / "cleaning_report.json").write_text(json.dumps(report, indent=2, default=str))
print(json.dumps({"summary": {k: v for k, v in summary.items() if k != "clean_columns"},
                  "rejected_by_reason": report["rejected_by_reason"]}, indent=2))
for s in steps:
    print(f"rule {s['step']}: {s['rule']}\n"
          f"    {s['rows_removed']:,} row{'' if s['rows_removed'] == 1 else 's'} removed, {s['rows_remaining']:,} left")
for f in fixes:
    print(f"correction {f['fix']}: {f['rule']}\n    "
          + ", ".join(f"{v:,} {k.replace('_', ' ')}" for k, v in f.items() if k not in ("fix", "rule")))
print(f"clean csv: {CLEAN_CSV}, {len(df):,} rows\n    {', '.join(CLEAN_COLS)}")
