-- Active: 1791130657023@@196.221.145.204@1433@MarketPulseDW
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'bronze')
    EXEC('bronze');
IF OBJECT_ID('bronze.market', 'U') IS NULL
CREATE TABLE bronze.market (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker           NVARCHAR(255),
    [date]           NVARCHAR(255),
    [open]           NVARCHAR(255),
    high             NVARCHAR(255),
    low              NVARCHAR(255),
    [close]          NVARCHAR(255),
    volume           NVARCHAR(255),
    [return]         NVARCHAR(255),
    next_day_return  NVARCHAR(255)
);
INSERT INTO bronze.market (
    ticker,
    [date],
    [open],
    high,
    low,
    [close],
    volume,
    [return],
    next_day_return
)
SELECT ticker, [date], [open], high, low, [close], volume, [return], next_day_return
FROM staging.market
EXCEPT
SELECT ticker, [date], [open], high, low, [close], volume, [return], next_day_return
FROM bronze.market;


IF OBJECT_ID('bronze.artcl_senti', 'U') IS NULL
CREATE TABLE bronze.artcl_senti (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    article_id NVARCHAR(255),
    published_at NVARCHAR(255),
    updated_at NVARCHAR(255),
    title NVARCHAR(MAX),
    summary NVARCHAR(MAX),
    author NVARCHAR(255),
    [source] NVARCHAR(255),
    url NVARCHAR(MAX),
    symbols_raw NVARCHAR(MAX),
    symbols NVARCHAR(MAX),
    finbert_label NVARCHAR(255),
    finbert_positive NVARCHAR(255),
    finbert_negative NVARCHAR(255),
    finbert_neutral NVARCHAR(255),
    finbert_score NVARCHAR(255),
    sentiment_text NVARCHAR(MAX),
    quality_missing_title NVARCHAR(255),
    quality_missing_published_at NVARCHAR(255)
);
INSERT INTO bronze.artcl_senti (
    article_id,
    published_at,
    updated_at,
    title,
    summary,
    author,
    [source],
    url,
    symbols_raw,
    symbols,
    finbert_label,
    finbert_positive,
    finbert_negative,
    finbert_neutral,
    finbert_score,
    sentiment_text,
    quality_missing_title,
    quality_missing_published_at
)
SELECT article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols, finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score, sentiment_text, quality_missing_title, quality_missing_published_at
FROM staging.news_articles_sentiment
EXCEPT
SELECT article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols, finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score, sentiment_text, quality_missing_title, quality_missing_published_at
FROM bronze.artcl_senti;

IF OBJECT_ID('bronze.news_tickers', 'U') IS NULL
CREATE TABLE bronze.news_tickers (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    article_id NVARCHAR(255),
    ticker NVARCHAR(255),
    n_symbols_total NVARCHAR(255),
    n_project_tickers NVARCHAR(255),
    published_at NVARCHAR(255),
    reaction_date NVARCHAR(255)
);
INSERT INTO bronze.news_tickers(
    article_id,
    ticker,
    n_symbols_total,
    n_project_tickers,
    published_at,
    reaction_date
)
SELECT article_id , ticker, n_symbols_total, n_project_tickers, published_at, reaction_date
FROM staging.news_tickers
EXCEPT
SELECT article_id , ticker, n_symbols_total, n_project_tickers, published_at, reaction_date
FROM bronze.news_tickers;

IF OBJECT_ID('bronze.companies', 'U') IS NULL
CREATE TABLE bronze.companies (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker NVARCHAR(255),
    company_name NVARCHAR(255),
    sector NVARCHAR(255),
    industry NVARCHAR(255),
    currency NVARCHAR(225),
    cik NVARCHAR(255),
);
INSERT INTO bronze.companies(
    ticker,
    company_name,
    sector,
    industry,
    currency,
    cik
)
SELECT ticker , company_name , sector , industry , currency , cik
FROM staging.companies
EXCEPT
SELECT ticker , company_name , sector , industry , currency , cik
FROM bronze.companies;


IF OBJECT_ID('bronze.events', 'U') IS NULL
CREATE TABLE bronze.events (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    event_id NVARCHAR(255),
    ticker NVARCHAR(255),
    event_type NVARCHAR(255),
    event_date NVARCHAR(255),
    reaction_date NVARCHAR(255),
    after_close NVARCHAR(255),
    eps_estimate NVARCHAR(255),
    eps_actual NVARCHAR(255),
    surprise_pct NVARCHAR(255),
    items NVARCHAR(255),
    items_description NVARCHAR(Max),
    accession_number NVARCHAR(255)
);

INSERT INTO bronze.events(
    event_id,
    ticker,
    event_type,
    event_date,
    reaction_date,
    after_close,
    eps_estimate,
    eps_actual,
    surprise_pct,
    items,
    items_description,
    accession_number
)
SELECT event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number
FROM staging.events
EXCEPT
SELECT event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number
FROM bronze.events;

IF OBJECT_ID('bronze.fundamentals', 'U') IS NULL
CREATE TABLE bronze.fundamentals (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker NVARCHAR(255),
    period_end NVARCHAR(255),
    filing_date NVARCHAR(255),
    revenue NVARCHAR(255),
    net_income NVARCHAR(255),
    eps_diluted NVARCHAR(255),
    total_assets NVARCHAR(255),
    equity NVARCHAR(255),
    profit_margin NVARCHAR(255)
);
INSERT INTO bronze.fundamentals(
    ticker,
    period_end,
    filing_date,
    revenue,
    net_income,
    eps_diluted,
    total_assets,
    equity,
    profit_margin
)
SELECT ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin
FROM staging.fundamentals
EXCEPT
SELECT ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin
FROM bronze.fundamentals;

IF OBJECT_ID('bronze.monthly_risk', 'U') IS NULL
CREATE TABLE bronze.monthly_risk (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker NVARCHAR(255),
    month_end NVARCHAR(255),
    monthly_return NVARCHAR(255),
    vol_20d_ann NVARCHAR(255),
    drawdown_eom NVARCHAR(255),
    max_drawdown_in_month NVARCHAR(255)
);
INSERT INTO bronze.monthly_risk(
    ticker,
    month_end,
    monthly_return,
    vol_20d_ann,
    drawdown_eom,
    max_drawdown_in_month
)
SELECT ticker, month_end, monthly_return, vol_20d_ann, drawdown_eom, max_drawdown_in_month
FROM staging.monthly_risk
EXCEPT
SELECT ticker, month_end, monthly_return, vol_20d_ann, drawdown_eom, max_drawdown_in_month
FROM bronze.monthly_risk;

IF OBJECT_ID('bronze.market_features', 'U') IS NULL
CREATE TABLE bronze.market_features (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker           NVARCHAR(255),
    [date]           NVARCHAR(255),
    [open]           NVARCHAR(255),
    high             NVARCHAR(255),
    low              NVARCHAR(255),
    [close]          NVARCHAR(255),
    volume           NVARCHAR(255),
    [return]         NVARCHAR(255),
    cumulative_return  NVARCHAR(255),
    ma20              NVARCHAR(255),
    ma50              NVARCHAR(255),
    ma200             NVARCHAR(255),
    rolling_volatility NVARCHAR(255),
    volume_change NVARCHAR(255),
    volume_ma20 NVARCHAR(255)
);
INSERT INTO bronze.market_features (
    ticker,
    [date],
    [open],
    high,
    low,
    [close],
    volume,
    [return],
    cumulative_return,
    ma20,
    ma50,
    ma200,
    rolling_volatility,
    volume_change,
    volume_ma20
)
SELECT ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20
FROM staging.market_features
EXCEPT
SELECT ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20
FROM bronze.market_features;

IF OBJECT_ID('bronze.risk_metrics', 'U') IS NULL
CREATE TABLE bronze.risk_metrics (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker NVARCHAR(255),
    daily_volatility NVARCHAR(255),
    annualized_volatility NVARCHAR(255),
    beta NVARCHAR(255),
    max_drawdown NVARCHAR(255),
    sharpe_ratio NVARCHAR(255),
    var_95_hist NVARCHAR(255),
    var_95_param NVARCHAR(255),
    var_99_hist NVARCHAR(255),
    var_99_param NVARCHAR(255)
);
INSERT INTO bronze.risk_metrics (
    ticker,
    daily_volatility,
    annualized_volatility,
    beta,
    max_drawdown,
    sharpe_ratio,
    var_95_hist,
    var_95_param,
    var_99_hist,
    var_99_param
)
SELECT ticker, daily_volatility, annualized_volatility,beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param
FROM staging.risk_metrics
EXCEPT
SELECT ticker, daily_volatility, annualized_volatility, beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param
FROM bronze.risk_metrics;

IF OBJECT_ID('bronze.benchmark_prices', 'U') IS NULL
CREATE TABLE bronze.benchmark_prices (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    symbol NVARCHAR(255),
    [date] NVARCHAR(255),
    [close] NVARCHAR(255),
    [return] NVARCHAR(255)
);

INSERT INTO bronze.benchmark_prices (
    symbol,
    [date],
    [close],
    [return]
)
SELECT symbol, [date], [close], [return]
FROM staging.benchmark_prices
EXCEPT
SELECT symbol, [date], [close], [return]
FROM bronze.benchmark_prices;



IF OBJECT_ID('bronze.event_study', 'U') IS NULL
CREATE TABLE bronze.event_study (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    event_id NVARCHAR(255),
    ticker NVARCHAR(255),
    event_type NVARCHAR(255),
    reaction_date NVARCHAR(255),
    ret_m1 NVARCHAR(255),
    ret_d0 NVARCHAR(255),
    ret_p1 NVARCHAR(255),
    ret_p2 NVARCHAR(255),
    volume_ratio_d0 NVARCHAR(255),
    surprise_pct NVARCHAR(255),
    abn_d0 NVARCHAR(255),
    car_m1_p1 NVARCHAR(255)
);
INSERT INTO bronze.event_study (
    event_id,
    ticker,
    event_type,
    reaction_date,
    ret_m1,
    ret_d0,
    ret_p1,
    ret_p2,
    volume_ratio_d0,
    surprise_pct,
    abn_d0,
    car_m1_p1
)
SELECT event_id, ticker, event_type, reaction_date, ret_m1, ret_d0, ret_p1, ret_p2, volume_ratio_d0, surprise_pct, abn_d0, car_m1_p1
FROM staging.event_study
EXCEPT
SELECT event_id, ticker, event_type, reaction_date, ret_m1, ret_d0, ret_p1, ret_p2, volume_ratio_d0, surprise_pct, abn_d0, car_m1_p1
FROM bronze.event_study;

IF OBJECT_ID('bronze.risk_daily', 'U') IS NULL
CREATE TABLE bronze.risk_daily (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker NVARCHAR(255),
    [date] NVARCHAR(255),
    vol_20d_ann NVARCHAR(255),
    vol_63d_ann NVARCHAR(255),
    running_peak NVARCHAR(255),
    drawdown NVARCHAR(255)
);
INSERT INTO bronze.risk_daily (
    ticker,
    [date],
    vol_20d_ann,
    vol_63d_ann,
    running_peak,
    drawdown
)
SELECT ticker, [date], vol_20d_ann, vol_63d_ann, running_peak, drawdown
FROM staging.risk_daily
EXCEPT
SELECT ticker, [date], vol_20d_ann, vol_63d_ann, running_peak, drawdown
FROM bronze.risk_daily;


IF OBJECT_ID('bronze.correlation_pairs', 'U') IS NULL
CREATE TABLE bronze.correlation_pairs (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    ticker_a NVARCHAR(255),
    ticker_b NVARCHAR(255),
    window_type NVARCHAR(255),
    as_of_date NVARCHAR(255),
    correlation NVARCHAR(255)
);

INSERT INTO bronze.correlation_pairs (
    ticker_a,
    ticker_b,
    window_type,
    as_of_date,
    correlation
)
SELECT ticker_a, ticker_b, window_type, as_of_date, correlation
FROM staging.correlation_pairs
EXCEPT
SELECT ticker_a, ticker_b, window_type, as_of_date, correlation
FROM bronze.correlation_pairs;



IF OBJECT_ID('bronze.portfolio_daily', 'U') IS NULL
CREATE TABLE bronze.portfolio_daily (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    portfolio_id NVARCHAR(255),
    [date] NVARCHAR(255),
    daily_return NVARCHAR(255),
    value_index NVARCHAR(255),
    drawdown NVARCHAR(255)
);

INSERT INTO bronze.portfolio_daily (
    portfolio_id,
    [date],
    daily_return,
    value_index,
    drawdown
)
SELECT portfolio_id, [date], daily_return, value_index, drawdown
FROM staging.portfolio_daily
EXCEPT
SELECT portfolio_id, [date], daily_return, value_index, drawdown
FROM bronze.portfolio_daily;


IF OBJECT_ID('bronze.portfolio_metrics', 'U') IS NULL
CREATE TABLE bronze.portfolio_metrics (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    portfolio_id NVARCHAR(255),
    portfolio_name NVARCHAR(255),
    ann_return NVARCHAR(255),
    ann_vol NVARCHAR(255),
    sharpe NVARCHAR(255),
    max_drawdown NVARCHAR(255),
    var_95_hist NVARCHAR(255)
);
INSERT INTO bronze.portfolio_metrics (
    portfolio_id,
    portfolio_name,
    ann_return,
    ann_vol,
    sharpe,
    max_drawdown,
    var_95_hist
)
SELECT portfolio_id, portfolio_name, ann_return, ann_vol, sharpe, max_drawdown, var_95_hist
FROM staging.portfolio_metrics  
EXCEPT  
SELECT portfolio_id, portfolio_name, ann_return, ann_vol, sharpe, max_drawdown, var_95_hist
FROM bronze.portfolio_metrics;

IF OBJECT_ID('bronze.portfolio_weights', 'U') IS NULL
CREATE TABLE bronze.portfolio_weights (
    bronze_id INT IDENTITY(1,1) PRIMARY KEY,
    portfolio_id NVARCHAR(255),
    ticker NVARCHAR(255),
    weight NVARCHAR(255)
);
INSERT INTO bronze.portfolio_weights (
    portfolio_id,
    ticker,
    weight
)
SELECT portfolio_id, ticker, weight
FROM staging.portfolio_weights
EXCEPT
SELECT portfolio_id, ticker, weight
FROM bronze.portfolio_weights;
