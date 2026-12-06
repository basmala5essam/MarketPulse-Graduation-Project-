"""
Load CSV files into the SQL Server staging tables, uploading only the NEW rows.

How it decides what is new:
  For each file it asks bronze which keys it already has (for example ticker + date), and uploads only the CSV rows
  whose key is not there yet. Staging is emptied first, so the bronze step (INSERT ... EXCEPT) only sees the new rows.

How to use:
1. Change USERNAME (and DATA_DIR if your folder is different) in the settings below.
2. Run:
      python load_to_sql.py                      new rows of every file
      python load_to_sql.py market news_tickers  only these staging tables
      python load_to_sql.py --dry-run            show how many new rows each file has, change nothing
      python load_to_sql.py --full               upload every row (use it when old rows were corrected in the CSV)
3. Type the SQL password when asked (it will not show on screen, that is normal).

Note: a row whose key already exists in bronze is skipped even if its values changed. Use --full for that case:
bronze keeps the changed row as a new version and silver takes the latest one.
"""
import os
import sys
import getpass
import urllib.parse

import pandas as pd
from sqlalchemy import create_engine, text

# ---------------- Settings ----------------
SERVER = "196.221.145.204,1433"
DATABASE = "MarketPulseDW"
USERNAME = "R5"                      # <-- change this (copy it from your current script)
DRIVER = "ODBC Driver 18 for SQL Server"

STAGING_SCHEMA = "staging"
DATA_DIR = r"C:\Users\Lenovo\Desktop\MarketPulse-Graduation-Project-\data\processed"

# table  = staging table name      file = CSV file name
# bronze = bronze table that already holds the data      keys = CSV columns that identify a row (same names as in bronze)
# mode="full" marks small summary tables whose rows change every time new data arrives (one row per company, month or portfolio):
# they are always uploaded in full, bronze keeps only the rows that really changed.
# The first six files are the ones I have seen. For the others I assumed the file name is the table name: rename if yours differ.
JOBS = [
    dict(table="market",                  file="market_clean.csv",                bronze="bronze.market",            keys=["ticker", "date"]),
    dict(table="news_articles_sentiment", file="news_articles_sentiment.csv",     bronze="bronze.artcl_senti",       keys=["article_id"]),
    dict(table="news_tickers",            file="news_tickers.csv",                bronze="bronze.news_tickers",      keys=["article_id", "ticker"]),
    dict(table="companies",               file="companies.csv",                   bronze="bronze.companies",         keys=["ticker"], mode="full"),
    dict(table="market_features",         file="market_features.csv",             bronze="bronze.market_features",   keys=["ticker", "date"]),
    dict(table="risk_metrics",            file="risk_metrics.csv",                bronze="bronze.risk_metrics",      keys=["ticker"], mode="full"),
    dict(table="monthly_risk",            file="risk_monthly.csv",                bronze="bronze.monthly_risk",      keys=["ticker", "month_end"], mode="full"),
    dict(table="risk_daily",              file="risk_daily.csv",                  bronze="bronze.risk_daily",        keys=["ticker", "date"]),
    dict(table="event_study",             file="event_study.csv",                 bronze="bronze.event_study",       keys=["event_id"]),
    dict(table="correlation_pairs",       file="correlation_pairs.csv",           bronze="bronze.correlation_pairs", keys=["ticker_a", "ticker_b", "window_type", "as_of_date"]),
    dict(table="portfolio_daily",         file="portfolio_daily.csv",             bronze="bronze.portfolio_daily",   keys=["portfolio_id", "date"]),
    dict(table="portfolio_metrics",       file="portfolio_metrics.csv",           bronze="bronze.portfolio_metrics", keys=["portfolio_id"], mode="full"),
    dict(table="portfolio_weights",       file="portfolio_weights.csv",           bronze="bronze.portfolio_weights", keys=["portfolio_id", "ticker"], mode="full"),
    dict(table="events",                  file="events_clean.csv",                      bronze="bronze.events",            keys=["event_id"]),
    dict(table="fundamentals",            file="fundamentals_clean.csv",                bronze="bronze.fundamentals",      keys=["ticker", "period_end"], mode="full"),
    dict(table="benchmark_prices",        file="benchmark_prices.csv",            bronze="bronze.benchmark_prices",  keys=["symbol", "date"]),
]

CHUNKSIZE = 1000
FAST_EXECUTEMANY = True   # much faster; if you get a memory/truncation error on a news table, set this to False
# ------------------------------------------


def odbc_escape(value):
    """Wrap a value in braces so characters like ; { } = in a password do not break the connection string."""
    return "{" + value.replace("}", "}}") + "}"


def quote_name(name):
    """Safe SQL Server identifier: [name]"""
    return "[" + str(name).replace("]", "]]") + "]"


def sql_type(longest):
    """Pick a text type that fits the longest value in the column."""
    if longest <= 255:
        return "NVARCHAR(255)"
    if longest <= 4000:
        return "NVARCHAR(4000)"
    return "NVARCHAR(MAX)"


def build_create_sql(schema, table, df):
    """CREATE TABLE statement with one text column per CSV column."""
    lines = []
    for col in df.columns:
        longest = df[col].dropna().astype(str).str.len().max()
        longest = 0 if pd.isna(longest) else int(longest)
        lines.append(f"    {quote_name(col)} {sql_type(longest)} NULL")
    return f"CREATE TABLE {quote_name(schema)}.{quote_name(table)} (\n" + ",\n".join(lines) + "\n)"


def filter_new_rows(df, existing, keys):
    """Rows of df whose key tuple is not in `existing` (a DataFrame with the key columns). Compared as trimmed text."""
    if existing.empty:
        return df
    seen = existing[keys].astype(str).apply(lambda s: s.str.strip()).drop_duplicates()
    seen["_seen"] = True
    probe = df[keys].astype(str).apply(lambda s: s.str.strip())
    is_new = probe.merge(seen, on=keys, how="left")["_seen"].isna().to_numpy()   # a left merge keeps the order of df
    return df[is_new]


def table_exists(conn, schema, table):
    found = pd.read_sql(
        text("SELECT COUNT(*) AS n FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = :s AND TABLE_NAME = :t"),
        conn, params={"s": schema, "t": table})["n"][0]
    return found > 0


def select_rows(engine, job, df, full):
    """Return (rows to upload, message)."""
    if full:
        return df, "full load"
    if job.get("mode") == "full":
        return df, "summary table, always uploaded in full"
    missing = [k for k in job["keys"] if k not in df.columns]
    if missing:
        raise ValueError(f"key columns {missing} are not in the CSV, fix 'keys' in JOBS (CSV columns: {df.columns.tolist()})")
    schema, name = job["bronze"].split(".")
    with engine.connect() as conn:
        if not table_exists(conn, schema, name):
            return df, f"{job['bronze']} does not exist yet, loading everything"
        cols = ", ".join(quote_name(k) for k in job["keys"])
        existing = pd.read_sql(text(f"SELECT DISTINCT {cols} FROM {quote_name(schema)}.{quote_name(name)}"), conn)
    if existing.empty:
        return df, f"{job['bronze']} is empty, loading everything"
    new_rows = filter_new_rows(df, existing, job["keys"])
    return new_rows, f"{len(new_rows)} new of {len(df)} rows (bronze already has {len(df) - len(new_rows)})"


def load_one(engine, job, full, dry_run):
    path = os.path.join(DATA_DIR, job["file"])
    if not os.path.exists(path):
        raise FileNotFoundError(f"File not found: {path}")
    df = pd.read_csv(path, dtype=str)            # everything as text, to match the staging columns
    if df.empty:
        raise ValueError("The CSV has no rows.")
    rows, message = select_rows(engine, job, df, full)
    print(f"  {len(df)} rows in the CSV: {message}")
    if dry_run:
        return len(rows)

    table = job["table"]
    with engine.connect() as conn:
        existing_cols = pd.read_sql(
            text("SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = :s AND TABLE_NAME = :t"),
            conn, params={"s": STAGING_SCHEMA, "t": table})["COLUMN_NAME"].tolist()
    if not existing_cols:
        with engine.begin() as conn:
            conn.exec_driver_sql(build_create_sql(STAGING_SCHEMA, table, df))     # the table is sized from the whole CSV
        print(f"  Table {STAGING_SCHEMA}.{table} did not exist, created it from the CSV columns.")
    else:
        known = {c.lower() for c in existing_cols}
        missing = [c for c in df.columns if c.lower() not in known]
        if missing:
            raise ValueError(f"These CSV columns are not in {STAGING_SCHEMA}.{table}: {missing}. Table columns: {existing_cols}")
        with engine.begin() as conn:
            conn.exec_driver_sql(f"TRUNCATE TABLE {quote_name(STAGING_SCHEMA)}.{quote_name(table)}")

    if len(rows):
        rows.to_sql(table, engine, schema=STAGING_SCHEMA, if_exists="append", index=False, chunksize=CHUNKSIZE)
    return len(rows)


def main():
    args = sys.argv[1:]
    full, dry_run = "--full" in args, "--dry-run" in args
    wanted = [a.lower() for a in args if not a.startswith("--")]
    jobs = [j for j in JOBS if not wanted or j["table"].lower() in wanted]
    if not jobs:
        sys.exit(f"No matching table. Available: {[j['table'] for j in JOBS]}")

    password = getpass.getpass("SQL password: ")
    conn_str = (
        f"DRIVER={{{DRIVER}}};SERVER={SERVER};DATABASE={DATABASE};"
        f"UID={odbc_escape(USERNAME)};PWD={odbc_escape(password)};TrustServerCertificate=yes;"
    )
    engine = create_engine("mssql+pyodbc:///?odbc_connect=" + urllib.parse.quote_plus(conn_str),
                           fast_executemany=FAST_EXECUTEMANY)
    try:
        with engine.connect():
            pass
    except Exception as e:
        sys.exit(f"Could not connect to the server: {str(e).splitlines()[0]}")

    mode = "FULL" if full else "incremental"
    print(f"Mode: {mode}{' (dry run, nothing is written)' if dry_run else ''}")
    results = []
    for job in jobs:
        print(f"\n=== {STAGING_SCHEMA}.{job['table']}  <-  {job['file']} ===")
        try:
            n = load_one(engine, job, full, dry_run)
            results.append((job["table"], "OK", f"{n} rows" + (" would be loaded" if dry_run else " loaded")))
        except Exception as e:
            message = str(e).strip().splitlines()[0][:300]
            print("  FAILED:", message)
            results.append((job["table"], "FAILED", message))

    print("\n=== Summary ===")
    for table, status, info in results:
        print(f"{status:7} {STAGING_SCHEMA}.{table}: {info}")


if __name__ == "__main__":
    main()