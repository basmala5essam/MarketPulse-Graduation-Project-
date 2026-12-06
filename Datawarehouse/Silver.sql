-- -- Active: 1791130657023@@196.221.145.204@1433@MarketPulseDW
-- IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'silver')
--     EXEC('CREATE SCHEMA silver');

-- -- ONE-TIME RESET of the tables whose definition was fixed below
-- -- (silver is rebuilt from bronze, so this is safe). Delete these 4 lines after the first successful run.
-- DROP TABLE IF EXISTS silver.events;
-- DROP TABLE IF EXISTS silver.monthly_risk;
-- DROP TABLE IF EXISTS silver.benchmark_prices;

-- IF OBJECT_ID('silver.market_prices', 'U') IS NULL
-- CREATE TABLE silver.market_prices (
--     ticker           NVARCHAR(10)    NOT NULL,
--     [date]           DATE           NOT NULL,
--     [open]           DECIMAL(18,4)  NOT NULL,
--     high             DECIMAL(18,4)  NOT NULL,
--     low              DECIMAL(18,4)  NOT NULL,
--     [close]          DECIMAL(18,4)  NOT NULL,
--     volume           BIGINT         NOT NULL,
--     [return]         DECIMAL(18,6)  NULL,      -- empty on the first day of each stock
--     next_day_return  DECIMAL(18,6)  NULL,      -- empty on the last day of each stock
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_market_prices PRIMARY KEY (ticker, [date])
-- );
-- Go



-- WITH mkt_latest AS (
--     -- keep only the newest copy of each (ticker, date) rows without a usable key are left in bronze
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY UPPER(LTRIM(RTRIM(ticker))), TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE)
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.market
--     WHERE NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
--       AND TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) IS NOT NULL
-- ),
-- mkt_cleaned AS (
--     -- trim text, turn '' into NULL, convert types keep the raw text to tell "empty" from "invalid"
--     SELECT
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
--         TRY_CAST(NULLIF(LTRIM(RTRIM([open])),  '') AS DECIMAL(18,4)) AS [open],
--         NULLIF(LTRIM(RTRIM([open])),  '') AS raw_open,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(high)),    '') AS DECIMAL(18,4)) AS high,
--         NULLIF(LTRIM(RTRIM(high)),    '') AS raw_high,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(low)),     '') AS DECIMAL(18,4)) AS low,
--         NULLIF(LTRIM(RTRIM(low)),     '') AS raw_low,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,4)) AS [close],
--         NULLIF(LTRIM(RTRIM([close])), '') AS raw_close,
--         -- via FLOAT so values like "1.2E+08" or "123.0" still convert
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(volume)), '') AS FLOAT) AS BIGINT) AS volume,
--         NULLIF(LTRIM(RTRIM(volume)), '') AS raw_volume,
--         -- via FLOAT so tiny values written like "1e-05" still convert
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [return],
--         NULLIF(LTRIM(RTRIM([return])), '') AS raw_return,
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(next_day_return)), '') AS FLOAT) AS DECIMAL(18,6)) AS next_day_return,
--         NULLIF(LTRIM(RTRIM(next_day_return)), '') AS raw_next_day_return
--     FROM mkt_latest
--     WHERE rn = 1
-- ),
-- flagged AS (
--     SELECT
--         ticker, [date], [open], high, low, [close], volume, [return], next_day_return,
--         -- missing: a required price/volume was empty (an empty return is normal on the first/last day, so it is not counted)
--         CASE WHEN
--             raw_open IS NULL OR raw_high IS NULL OR raw_low IS NULL OR raw_close IS NULL OR raw_volume IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         -- invalid: text that could not be converted, or values that break basic market rules
--         CASE WHEN
--             (raw_open IS NOT NULL AND [open] IS NULL)
--         OR (raw_high IS NOT NULL AND high IS NULL)
--         OR (raw_low IS NOT NULL AND low IS NULL)
--         OR (raw_close IS NOT NULL AND [close] IS NULL)
--         OR (raw_volume IS NOT NULL AND volume IS NULL)
--         OR (raw_return IS NOT NULL AND [return] IS NULL)
--         OR (raw_next_day_return IS NOT NULL AND next_day_return IS NULL)
--         OR high < low
--         OR [open] <= 0 OR high <= 0 OR low <= 0 OR [close] <= 0
--         OR volume < 0
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         -- outlier: a daily move above 25% (a flag only, the row is kept change 0.25 if you want)
--         CASE WHEN ABS([return]) > 0.25 OR ABS(next_day_return) > 0.25
--         THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS has_outlier_value
--     FROM mkt_cleaned
-- )
-- MERGE silver.market_prices AS tgt
-- USING flagged AS src
--     ON tgt.ticker = src.ticker AND tgt.[date] = src.[date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[open] = src.[open],
--         tgt.high = src.high,
--         tgt.low = src.low,
--         tgt.[close] = src.[close],
--         tgt.volume = src.volume,
--         tgt.[return] = src.[return],
--         tgt.next_day_return = src.next_day_return,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (ticker, [date], [open], high, low, [close], volume, [return], next_day_return, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.ticker, src.[date], src.[open], src.high, src.low, src.[close], src.volume, src.[return], src.next_day_return, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
-- GO
 
-- -- Checks after loading
-- SELECT COUNT(*) AS silver_rows FROM silver.market_prices;
 
-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.market_prices;
-- GO
 

-- -- one-time fix: if silver.artcl_senti still has the old text type for the sentiment scores, drop it (it is rebuilt from bronze below)
-- IF OBJECT_ID('silver.artcl_senti', 'U') IS NOT NULL
--    AND ISNULL((SELECT TYPE_NAME(c.user_type_id) FROM sys.columns AS c
--                WHERE c.object_id = OBJECT_ID('silver.artcl_senti') AND c.name = 'finbert_positive'), 'none') <> 'float'
--     DROP TABLE silver.artcl_senti;

-- IF OBJECT_ID('silver.artcl_senti', 'U') IS NULL
-- CREATE TABLE silver.artcl_senti (
--     article_id INT NOT NULL,
--     published_at DATETIME,
--     updated_at DATETIME,
--     title NVARCHAR(MAX),
--     summary NVARCHAR(MAX),
--     author NVARCHAR(50),
--     [source] NVARCHAR(25),
--     url NVARCHAR(MAX),
--     symbols_raw NVARCHAR(MAX),
--     symbols NVARCHAR(MAX),
--     finbert_label NVARCHAR(20),
--     finbert_positive FLOAT,
--     finbert_negative FLOAT,
--     finbert_neutral FLOAT,
--     finbert_score FLOAT,
--     sentiment_text NVARCHAR(MAX),
--     quality_missing_title BIT,
--     quality_missing_published_at BIT,
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_artcl_senti PRIMARY KEY (article_id)
-- );


-- WITH artcl_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(article_id)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.artcl_senti
--     WHERE NULLIF(LTRIM(RTRIM(article_id)), '') IS NOT NULL
-- ),
-- artcl_cleaned AS (
--     SELECT
--         TRY_CAST(NULLIF(LTRIM(RTRIM(article_id)), '') AS INT) AS article_id,
--         TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(published_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS published_at,
--         NULLIF(LTRIM(RTRIM(published_at)), '') AS raw_published_at,
--         TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(updated_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS updated_at,
--         NULLIF(LTRIM(RTRIM(updated_at)), '') AS raw_updated_at,
--         title, summary, author, [source], url, symbols_raw, symbols,
--         finbert_label,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_positive)), '') AS FLOAT) AS finbert_positive,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_negative)), '') AS FLOAT) AS finbert_negative,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_neutral)), '') AS FLOAT) AS finbert_neutral,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_score)), '') AS FLOAT) AS finbert_score,
--         sentiment_text,
--         CASE WHEN UPPER(LTRIM(RTRIM(quality_missing_title))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
--              WHEN UPPER(LTRIM(RTRIM(quality_missing_title))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
--         END AS quality_missing_title,
--         NULLIF(LTRIM(RTRIM(quality_missing_title)), '') AS raw_quality_missing_title,
--         CASE WHEN UPPER(LTRIM(RTRIM(quality_missing_published_at))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
--              WHEN UPPER(LTRIM(RTRIM(quality_missing_published_at))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
--         END AS quality_missing_published_at,
--         NULLIF(LTRIM(RTRIM(quality_missing_published_at)), '') AS raw_quality_missing_published_at
--     FROM artcl_latest
--     WHERE rn = 1
-- ),
-- artcl_flagged AS (
--     SELECT
--         article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols,
--         finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score,
--         sentiment_text, quality_missing_title, quality_missing_published_at,
--         CASE WHEN
--             article_id IS NULL OR title IS NULL  OR author IS NULL OR url IS NULL OR symbols_raw IS NULL OR symbols IS NULL OR finbert_label IS NULL OR finbert_positive IS NULL OR finbert_negative IS NULL OR finbert_neutral IS NULL OR finbert_score IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (article_id IS NOT NULL AND TRY_CAST(article_id AS INT) IS NULL)
--         OR (raw_published_at IS NOT NULL AND published_at IS NULL)
--         OR (raw_updated_at IS NOT NULL AND updated_at IS NULL)
--         OR (raw_quality_missing_title IS NOT NULL AND quality_missing_title IS NULL)
--         OR (raw_quality_missing_published_at IS NOT NULL AND quality_missing_published_at IS NULL)
--         OR (finbert_positive IS NOT NULL AND TRY_CAST(finbert_positive AS FLOAT) IS NULL)
--         OR (finbert_negative IS NOT NULL AND TRY_CAST(finbert_negative AS FLOAT) IS NULL)
--         OR (finbert_neutral IS NOT NULL AND TRY_CAST(finbert_neutral AS FLOAT) IS NULL)
--         OR (finbert_score IS NOT NULL AND TRY_CAST(finbert_score AS FLOAT) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             finbert_score < -1.0 OR finbert_score > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM artcl_cleaned
-- )
-- MERGE silver.artcl_senti AS tgt
-- USING artcl_flagged AS src
--     ON tgt.article_id = src.article_id
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.published_at = src.published_at,
--         tgt.updated_at = src.updated_at,
--         tgt.title = src.title,
--         tgt.summary = src.summary,
--         tgt.author = src.author,
--         tgt.[source] = src.[source],
--         tgt.url = src.url,
--         tgt.symbols_raw = src.symbols_raw,
--         tgt.symbols = src.symbols,
--         tgt.finbert_label = src.finbert_label,
--         tgt.finbert_positive = src.finbert_positive,
--         tgt.finbert_negative = src.finbert_negative,
--         tgt.finbert_neutral = src.finbert_neutral,
--         tgt.finbert_score = src.finbert_score,
--         tgt.sentiment_text = src.sentiment_text,
--         tgt.quality_missing_title = src.quality_missing_title,
--         tgt.quality_missing_published_at = src.quality_missing_published_at,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols, finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score, sentiment_text, quality_missing_title, quality_missing_published_at, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.article_id, src.published_at, src.updated_at, src.title, src.summary, src.author, src.[source], src.url, src.symbols_raw, src.symbols, src.finbert_label, src.finbert_positive, src.finbert_negative, src.finbert_neutral, src.finbert_score, src.sentiment_text, src.quality_missing_title, src.quality_missing_published_at, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
-- GO 

-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.artcl_senti;
-- GO
 

--  IF OBJECT_ID('silver.companies', 'U') IS NULL
-- CREATE TABLE silver.companies (
--     ticker NVARCHAR(10) NOT NULL ,
--     company_name NVARCHAR(150) NOT NULL,
--     sector NVARCHAR(50) NOT NULL,
--     industry NVARCHAR(100) NOT NULL,
--     currency NVARCHAR(10) NOT NULL,
--     cik INT ,
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_companies PRIMARY KEY (ticker)
-- );
-- WITH comp_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(ticker)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.companies
--     WHERE NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
-- ),
-- comp_cleaned AS (
--     SELECT
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         company_name, sector, industry, currency,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(cik)), '') AS INT) AS cik
--     FROM comp_latest
--     WHERE rn = 1
-- ),
-- comp_flagged AS (
--     SELECT
--         ticker, company_name, sector, industry, currency, cik,
--         CASE WHEN
--             ticker IS NULL OR company_name IS NULL OR sector IS NULL OR industry IS NULL OR currency IS NULL OR cik IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (ticker IS NOT NULL AND LEN(ticker) > 10)
--         OR (company_name IS NOT NULL AND LEN(company_name) > 150)
--         OR (sector IS NOT NULL AND LEN(sector) > 50)
--         OR (industry IS NOT NULL AND LEN(industry) > 100)
--         OR (currency IS NOT NULL AND LEN(currency) > 10)
--         OR (cik IS NOT NULL AND TRY_CAST(cik AS INT) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             cik < 0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM comp_cleaned
-- )
-- MERGE silver.companies AS tgt 
-- USING comp_flagged AS src
--     ON tgt.ticker = src.ticker
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.company_name = src.company_name,
--         tgt.sector = src.sector,
--         tgt.industry = src.industry,
--         tgt.currency = src.currency,
--         tgt.cik = src.cik,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (ticker, company_name, sector, industry, currency, cik, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.ticker, src.company_name, src.sector, src.industry, src.currency, src.cik, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
-- GO    

-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.companies;
-- GO

-- IF OBJECT_ID('silver.news_tickers', 'U') IS NULL
-- CREATE TABLE silver.news_tickers (
--     article_id INT NOT NULL,
--     ticker NVARCHAR(10) NOT NULL,
--     n_symbols_total INT,
--     n_project_tickers INT,
--     published_at DATETIME,
--     reaction_date DATETIME,
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_news_tickers PRIMARY KEY (article_id, ticker)
-- );
-- WITH news_tickers_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(article_id))), (LTRIM(RTRIM(ticker)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.news_tickers
--     WHERE NULLIF(LTRIM(RTRIM(article_id)), '') IS NOT NULL
--       AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
-- ),
-- news_tickers_cleaned AS (
--     SELECT
--         CAST(NULLIF(LTRIM(RTRIM(article_id)), '') AS INT) AS article_id,
--         NULLIF(LTRIM(RTRIM(ticker)), '') AS ticker,
--         CAST(NULLIF(LTRIM(RTRIM(n_symbols_total)), '') AS INT) AS n_symbols_total,
--         CAST(NULLIF(LTRIM(RTRIM(n_project_tickers)), '') AS INT) AS n_project_tickers,
--         TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(published_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS published_at,
--         NULLIF(LTRIM(RTRIM(published_at)), '') AS raw_published_at,
--         TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(reaction_date)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS reaction_date,
--         NULLIF(LTRIM(RTRIM(reaction_date)), '') AS raw_reaction_date
--     FROM news_tickers_latest
--     WHERE rn = 1
-- ),
-- news_tickers_flagged AS (
--     SELECT
--         article_id, ticker, n_symbols_total, n_project_tickers, published_at, reaction_date,
--         CASE WHEN
--             article_id IS NULL OR ticker IS NULL OR n_symbols_total IS NULL OR n_project_tickers IS NULL OR published_at IS NULL OR reaction_date IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (article_id IS NOT NULL AND TRY_CAST(article_id AS INT) IS NULL)
--         OR (ticker IS NOT NULL AND LEN(ticker) > 10)
--         OR (n_symbols_total IS NOT NULL AND TRY_CAST(n_symbols_total AS INT) IS NULL)
--         OR (n_project_tickers IS NOT NULL AND TRY_CAST(n_project_tickers AS INT) IS NULL)
--         OR (raw_published_at IS NOT NULL AND published_at IS NULL)
--         OR (raw_reaction_date IS NOT NULL AND reaction_date IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             n_symbols_total < 0 OR n_project_tickers < 0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM news_tickers_cleaned
-- )MERGE silver.news_tickers AS tgt
-- USING news_tickers_flagged AS src
--     ON tgt.article_id = src.article_id AND tgt.ticker = src.ticker
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.n_symbols_total = src.n_symbols_total,
--         tgt.n_project_tickers = src.n_project_tickers,
--         tgt.published_at = src.published_at,
--         tgt.reaction_date = src.reaction_date,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (article_id, ticker, n_symbols_total, n_project_tickers, published_at, reaction_date, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.article_id, src.ticker, src.n_symbols_total, src.n_project_tickers, src.published_at, src.reaction_date, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);


-- -- one-time fix: if silver.events still has the old text type for after_close, drop it (it is rebuilt from bronze below)
-- IF OBJECT_ID('silver.events', 'U') IS NOT NULL
--    AND ISNULL((SELECT TYPE_NAME(c.user_type_id) FROM sys.columns AS c
--                WHERE c.object_id = OBJECT_ID('silver.events') AND c.name = 'after_close'), 'none') <> 'bit'
--     DROP TABLE silver.events;

-- IF OBJECT_ID('silver.events', 'U') IS NULL
-- CREATE TABLE silver.events (
--     event_id INT ,
--     ticker NVARCHAR(10) NOT NULL,
--     event_type NVARCHAR(25) NOT NULL,
--     event_date DATE NOT NULL,
--     reaction_date DATE NOT NULL,
--     after_close BIT,
--     eps_estimate DECIMAL(18,4),
--     eps_actual DECIMAL(18,4),
--     surprise_pct DECIMAL(18,4),
--     items NVARCHAR(100),
--     items_description NVARCHAR(Max),
--     accession_number NVARCHAR(255),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_events PRIMARY KEY (event_id)
-- );

-- WITH events_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(event_id)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.events
--     WHERE NULLIF(LTRIM(RTRIM(event_id)), '') IS NOT NULL
-- ),
-- events_cleaned AS (
--     SELECT
--         TRY_CAST(NULLIF(LTRIM(RTRIM(event_id)), '') AS INT) AS event_id,
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         event_type,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(event_date)), '') AS DATE) AS event_date,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(reaction_date)), '') AS DATE) AS reaction_date,
--         CASE WHEN UPPER(LTRIM(RTRIM(after_close))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
--              WHEN UPPER(LTRIM(RTRIM(after_close))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
--         END AS after_close,
--         NULLIF(LTRIM(RTRIM(after_close)), '') AS raw_after_close,
--         -- eps_estimate, eps_actual, surprise_pct, items are all DECIMAL(18,4) but can be empty or invalid, so we use TRY_CAST to convert and NULLIF to turn '' into NULL
--         -- items_description and accession_number are NVARCHAR(MAX) and can be empty or invalid, so we just trim them and keep them as-is
--         TRY_CAST(NULLIF(LTRIM(RTRIM(eps_estimate)), '') AS DECIMAL(18,4)) AS eps_estimate,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(eps_actual)), '') AS DECIMAL(18,4)) AS eps_actual,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(surprise_pct)), '') AS DECIMAL(18,4)) AS surprise_pct,
--         LEFT(NULLIF(LTRIM(RTRIM(items)), ''), 100) AS items,
--         LTRIM(RTRIM(items_description)) AS items_description,
--         LTRIM(RTRIM(accession_number)) AS accession_number
--     FROM events_latest
--     WHERE rn = 1
-- ),
-- events_flagged AS (
--     SELECT
--         event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number,
--         CASE WHEN
--             event_id IS NULL OR ticker IS NULL OR event_type IS NULL OR event_date IS NULL OR reaction_date IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (event_id IS NOT NULL AND TRY_CAST(event_id AS INT) IS NULL)
--         OR (ticker IS NOT NULL AND LEN(ticker) > 10)
--         OR (event_type IS NOT NULL AND LEN(event_type) > 25)
--         OR (event_date IS NOT NULL AND TRY_CAST(event_date AS DATE) IS NULL)
--         OR (reaction_date IS NOT NULL AND TRY_CAST(reaction_date AS DATE) IS NULL)
--         OR (raw_after_close IS NOT NULL AND after_close IS NULL)
--         OR (eps_estimate IS NOT NULL AND TRY_CAST(eps_estimate AS DECIMAL(18,4)) IS NULL)
--         OR (eps_actual IS NOT NULL AND TRY_CAST(eps_actual AS DECIMAL(18,4)) IS NULL)
--         OR (surprise_pct IS NOT NULL AND TRY_CAST(surprise_pct AS DECIMAL(18,4)) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             eps_estimate < -1000.0 OR eps_estimate > 1000.0
--         OR eps_actual < -1000.0 OR eps_actual > 1000.0
--         OR surprise_pct < -100.0 OR surprise_pct > 100.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM events_cleaned
-- )
-- MERGE silver.events AS tgt
-- USING events_flagged AS src
-- ON tgt.event_id = src.event_id
-- WHEN MATCHED THEN
--     UPDATE SET
--         ticker = src.ticker,
--         event_type = src.event_type,
--         event_date = src.event_date,
--         reaction_date = src.reaction_date,
--         after_close = src.after_close,
--         eps_estimate = src.eps_estimate,
--         eps_actual = src.eps_actual,
--         surprise_pct = src.surprise_pct,
--         items = src.items,
--         items_description = src.items_description,
--         accession_number = src.accession_number,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.event_id, src.ticker, src.event_type, src.event_date, src.reaction_date, src.after_close, src.eps_estimate, src.eps_actual, src.surprise_pct, src.items, src.items_description, src.accession_number, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);

-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.events;
-- GO
-- IF OBJECT_ID('silver.fundamentals', 'U') IS NULL
-- CREATE TABLE silver.fundamentals (
--     ticker NVARCHAR(10) NOT NULL,
--     period_end DATE NOT NULL,
--     filing_date DATE NOT NULL,
--     revenue DECIMAL(18,4),
--     net_income DECIMAL(18,4),
--     eps_diluted DECIMAL(18,4),
--     total_assets DECIMAL(18,4),
--     equity DECIMAL(18,4),
--     profit_margin DECIMAL(18,4),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_fundamentals PRIMARY KEY (ticker, period_end)
-- );

-- WITH fund_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(ticker))), (LTRIM(RTRIM(period_end)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.fundamentals
--     WHERE NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
--       AND NULLIF(LTRIM(RTRIM(period_end)), '') IS NOT NULL
-- ),
-- fund_cleaned AS (
--     SELECT
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(period_end)), '') AS DATE) AS period_end,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(filing_date)), '') AS DATE) AS filing_date,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(revenue)), '') AS DECIMAL(18,4)) AS revenue,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(net_income)), '') AS DECIMAL(18,4)) AS net_income,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(eps_diluted)), '') AS DECIMAL(18,4)) AS eps_diluted,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(total_assets)), '') AS DECIMAL(18,4)) AS total_assets,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(equity)), '') AS DECIMAL(18,4)) AS equity,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(profit_margin)), '') AS DECIMAL(18,4)) AS profit_margin
--     FROM fund_latest
--     WHERE rn = 1
-- ),
-- fund_flagged AS (
--     SELECT
--         ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin,
--         CASE WHEN
--             ticker IS NULL OR period_end IS NULL OR filing_date IS NULL OR revenue IS NULL OR net_income IS NULL OR eps_diluted IS NULL OR total_assets IS NULL OR equity IS NULL OR profit_margin IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (ticker IS NOT NULL AND LEN(ticker) > 255)
--         OR (period_end IS NOT NULL AND LEN(period_end) > 255)
--         OR (filing_date IS NOT NULL AND LEN(filing_date) > 255)
--         OR (revenue IS NOT NULL AND LEN(revenue) > 255)
--         OR (net_income IS NOT NULL AND LEN(net_income) > 255)
--         OR (eps_diluted IS NOT NULL AND LEN(eps_diluted) > 255)
--         OR (total_assets IS NOT NULL AND LEN(total_assets) > 255)
--         OR (equity IS NOT NULL AND LEN(equity) > 255)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             profit_margin < -1.0 OR profit_margin > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM fund_cleaned
-- )
-- MERGE silver.fundamentals AS tgt
-- USING fund_flagged AS src
--     ON tgt.ticker = src.ticker AND tgt.period_end = src.period_end
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.filing_date = src.filing_date,
--         tgt.revenue = src.revenue,
--         tgt.net_income = src.net_income,
--         tgt.eps_diluted = src.eps_diluted,
--         tgt.total_assets = src.total_assets,
--         tgt.equity = src.equity,
--         tgt.profit_margin = src.profit_margin,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.ticker, src.period_end, src.filing_date, src.revenue, src.net_income, src.eps_diluted, src.total_assets, src.equity, src.profit_margin, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);

-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.fundamentals;
-- GO

-- IF OBJECT_ID('silver.market_features', 'U') IS NULL
-- CREATE TABLE silver.market_features (

--     ticker           NVARCHAR(10)    NOT NULL,
--     [date]           DATE           NOT NULL,
--     [open]           DECIMAL(18,4)  NOT NULL,
--     high             DECIMAL(18,4)  NOT NULL,
--     low              DECIMAL(18,4)  NOT NULL,
--     [close]          DECIMAL(18,4)  NOT NULL,
--     volume           BIGINT         NOT NULL,
--     [return]         DECIMAL(18,6)  NULL, 
--     cumulative_return  DECIMAL(18,6)  NULL,
--     ma20              DECIMAL(18,4)  NULL,
--     ma50              DECIMAL(18,4)  NULL,
--     ma200             DECIMAL(18,4)  NULL,
--     rolling_volatility DECIMAL(18,6)  NULL,
--     volume_change DECIMAL(18,6)  NULL,
--     volume_ma20 DECIMAL(18,4)  NULL,
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_market_features PRIMARY KEY (ticker, [date])
-- );

-- WITH features_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(ticker))), (LTRIM(RTRIM([date])))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.market_features
--     WHERE NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
--       AND NULLIF(LTRIM(RTRIM([date])), '') IS NOT NULL
-- ),
-- features_cleaned AS (
--     SELECT
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
--         TRY_CAST(NULLIF(LTRIM(RTRIM([open])), '') AS DECIMAL(18,4)) AS [open],
--         TRY_CAST(NULLIF(LTRIM(RTRIM(high)), '') AS DECIMAL(18,4)) AS high,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(low)), '') AS DECIMAL(18,4)) AS low,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,4)) AS [close],
--         TRY_CAST(NULLIF(LTRIM(RTRIM(volume)), '') AS BIGINT) AS volume,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS DECIMAL(18,6)) AS [return],
--         TRY_CAST(NULLIF(LTRIM(RTRIM(cumulative_return)), '') AS DECIMAL(18,6)) AS cumulative_return,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(ma20)), '') AS DECIMAL(18,4)) AS ma20,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(ma50)), '') AS DECIMAL(18,4)) AS ma50,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(ma200)), '') AS DECIMAL(18,4)) AS ma200,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(rolling_volatility)), '') AS DECIMAL(18,6)) AS rolling_volatility,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(volume_change)), '') AS DECIMAL(18,6)) AS volume_change,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(volume_ma20)), '') AS DECIMAL(18,4)) AS volume_ma20
--     FROM features_latest
--     WHERE rn = 1
-- ),
-- features_flagged AS (
--     SELECT
--         ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20,
--         CASE WHEN
--             ticker IS NULL OR [date] IS NULL OR [open] IS NULL OR high IS NULL OR low IS NULL OR [close] IS NULL OR volume IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (ticker IS NOT NULL AND LEN(ticker) > 10)
--         OR ([date] IS NOT NULL AND LEN(TRY_CAST([date] AS DATE)) > 255)
--         OR ([open] IS NOT NULL AND TRY_CAST([open] AS DECIMAL(18,4)) IS NULL)
--         OR (high IS NOT NULL AND TRY_CAST(high AS DECIMAL(18,4)) IS NULL)
--         OR (low IS NOT NULL AND TRY_CAST(low AS DECIMAL(18,4)) IS NULL)
--         OR ([close] IS NOT NULL AND TRY_CAST([close] AS DECIMAL(18,4)) IS NULL)
--         OR (volume IS NOT NULL AND TRY_CAST(volume AS BIGINT) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             [return] < -1.0 OR [return] > 1.0
--         OR cumulative_return < -1.0 OR cumulative_return > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM features_cleaned
-- )
-- MERGE silver.market_features AS tgt
-- USING features_flagged AS src
-- ON tgt.ticker = src.ticker AND tgt.[date] = src.[date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         [open] = src.[open],
--         high = src.high,
--         low = src.low,
--         [close] = src.[close],
--         volume = src.volume,
--         [return] = src.[return],
--         cumulative_return = src.cumulative_return,
--         ma20 = src.ma20,
--         ma50 = src.ma50,
--         ma200 = src.ma200,
--         rolling_volatility = src.rolling_volatility,
--         volume_change = src.volume_change,
--         volume_ma20 = src.volume_ma20,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (
--         ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20, has_missing_value, has_invalid_value, has_outlier_value
--     ) VALUES (
--         src.ticker, src.[date], src.[open], src.high, src.low, src.[close], src.volume, src.[return], src.cumulative_return, src.ma20, src.ma50, src.ma200, src.rolling_volatility,	src.volume_change, src.volume_ma20, src.has_missing_value, src.has_invalid_value, src.has_outlier_value
--     );

--     SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.market_features;
-- GO

-- IF OBJECT_ID('silver.risk_metrics', 'U') IS NULL
-- CREATE TABLE silver.risk_metrics (
--     ticker NVARCHAR(10) NOT NULL,
--     daily_volatility DECIMAL(18,8),
--     annualized_volatility DECIMAL(18,8),
--     beta DECIMAL(18,8),
--     max_drawdown DECIMAL(18,8),
--     sharpe_ratio DECIMAL(18,8),
--     var_95_hist DECIMAL(18,8),
--     var_95_param DECIMAL(18,8),
--     var_99_hist DECIMAL(18,8),
--     var_99_param DECIMAL(18,8),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_risk_metrics PRIMARY KEY (ticker)
-- );

-- WITH risk_metrics_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(ticker)))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.risk_metrics
--     WHERE NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
-- ),
-- risk_metrics_cleaned AS (
--     SELECT
--         UPPER(LTRIM(RTRIM(ticker))) AS ticker,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(daily_volatility)), '') AS DECIMAL(18,8)) AS daily_volatility,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(annualized_volatility)), '') AS DECIMAL(18,8)) AS annualized_volatility,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(beta)), '') AS DECIMAL(18,8)) AS beta,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(max_drawdown)), '') AS DECIMAL(18,8)) AS max_drawdown,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(sharpe_ratio)), '') AS DECIMAL(18,8)) AS sharpe_ratio,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(var_95_hist)), '') AS DECIMAL(18,8)) AS var_95_hist,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(var_95_param)), '') AS DECIMAL(18,8)) AS var_95_param,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(var_99_hist)), '') AS DECIMAL(18,8)) AS var_99_hist,
--         TRY_CAST(NULLIF(LTRIM(RTRIM(var_99_param)), '') AS DECIMAL(18,8)) AS var_99_param
--     FROM risk_metrics_latest
--     WHERE rn = 1
-- ),
-- risk_metrics_flagged AS (
--     SELECT
--         ticker, daily_volatility, annualized_volatility,beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param,
--         CASE WHEN
--             ticker IS NULL OR daily_volatility IS NULL OR annualized_volatility IS NULL OR beta IS NULL OR max_drawdown IS NULL OR sharpe_ratio IS NULL OR var_95_hist IS NULL OR var_95_param IS NULL OR var_99_hist IS NULL OR var_99_param IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (ticker IS NOT NULL AND LEN(ticker) > 10)
--         OR (daily_volatility IS NOT NULL AND TRY_CAST(daily_volatility AS DECIMAL(18,8)) IS NULL)
--         OR (annualized_volatility IS NOT NULL AND TRY_CAST(annualized_volatility AS DECIMAL(18,8)) IS NULL)
--         OR (beta IS NOT NULL AND TRY_CAST(beta AS DECIMAL(18,8)) IS NULL)
--         OR (max_drawdown IS NOT NULL AND TRY_CAST(max_drawdown AS DECIMAL(18,8)) IS NULL)
--         OR (sharpe_ratio IS NOT NULL AND TRY_CAST(sharpe_ratio AS DECIMAL(18,8)) IS NULL)
--         OR (var_95_hist IS NOT NULL AND TRY_CAST(var_95_hist AS DECIMAL(18,8)) IS NULL)
--         OR (var_95_param IS NOT NULL AND TRY_CAST(var_95_param AS DECIMAL(18,8)) IS NULL)
--         OR (var_99_hist IS NOT NULL AND TRY_CAST(var_99_hist AS DECIMAL(18,8)) IS NULL)
--         OR (var_99_param IS NOT NULL AND TRY_CAST(var_99_param AS DECIMAL(18,8)) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             daily_volatility < 0 OR daily_volatility > 1
--         OR annualized_volatility < 0 OR annualized_volatility > 1
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM risk_metrics_cleaned
-- )
-- MERGE silver.risk_metrics AS tgt
-- USING risk_metrics_flagged AS src
-- ON tgt.ticker = src.ticker
-- WHEN MATCHED THEN
--     UPDATE SET
--         daily_volatility = src.daily_volatility,
--         annualized_volatility = src.annualized_volatility,
--         beta = src.beta,
--         max_drawdown = src.max_drawdown,
--         sharpe_ratio = src.sharpe_ratio,
--         var_95_hist = src.var_95_hist,
--         var_95_param = src.var_95_param,
--         var_99_hist = src.var_99_hist,
--         var_99_param = src.var_99_param,
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (ticker, daily_volatility, annualized_volatility, beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param, has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.ticker, src.daily_volatility, src.annualized_volatility, src.beta, src.max_drawdown, src.sharpe_ratio, src.var_95_hist, src.var_95_param, src.var_99_hist, src.var_99_param, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);

-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.risk_metrics;
-- GO


-- IF OBJECT_ID('silver.monthly_risk', 'U') IS NULL
-- CREATE TABLE silver.monthly_risk (
--     [ticker] NVARCHAR(10) NOT NULL,
--     [month_end] DATE NOT NULL,
--     [monthly_return] DECIMAL(18,6),
--     [vol_20d_ann] DECIMAL(18,6),
--     [drawdown_eom] DECIMAL(18,6),
--     [max_drawdown_in_month] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_monthly_risk PRIMARY KEY ([ticker], [month_end])
-- );
-- GO

-- WITH mrisk_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.monthly_risk
--     WHERE LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
--       AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
-- ),
-- mrisk_cleaned AS (
--     SELECT
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
--         NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
--         COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE)) AS [month_end],
--         NULLIF(LTRIM(RTRIM([month_end])), '') AS [raw_month_end],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([monthly_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [monthly_return],
--         NULLIF(LTRIM(RTRIM([monthly_return])), '') AS [raw_monthly_return],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_20d_ann],
--         NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS [raw_vol_20d_ann],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown_eom])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown_eom],
--         NULLIF(LTRIM(RTRIM([drawdown_eom])), '') AS [raw_drawdown_eom],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([max_drawdown_in_month])), '') AS FLOAT) AS DECIMAL(18,6)) AS [max_drawdown_in_month],
--         NULLIF(LTRIM(RTRIM([max_drawdown_in_month])), '') AS [raw_max_drawdown_in_month]
--     FROM mrisk_latest
--     WHERE rn = 1
-- ),
-- mrisk_flagged AS (
--     SELECT
--         [ticker], [month_end], [monthly_return], [vol_20d_ann], [drawdown_eom], [max_drawdown_in_month],
--         CASE WHEN [raw_monthly_return] IS NULL
--             OR [raw_vol_20d_ann] IS NULL
--             OR [raw_drawdown_eom] IS NULL
--             OR [raw_max_drawdown_in_month] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN LEN([raw_ticker]) > 10
--             OR ([raw_month_end] IS NOT NULL AND [month_end] IS NULL)
--             OR ([raw_monthly_return] IS NOT NULL AND [monthly_return] IS NULL)
--             OR ([raw_vol_20d_ann] IS NOT NULL AND [vol_20d_ann] IS NULL)
--             OR ([raw_drawdown_eom] IS NOT NULL AND [drawdown_eom] IS NULL)
--             OR ([raw_max_drawdown_in_month] IS NOT NULL AND [max_drawdown_in_month] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [monthly_return] < -1.0 OR [monthly_return] > 1.0 OR [vol_20d_ann] < 0 OR [vol_20d_ann] > 1 OR [drawdown_eom] < -1.0 OR [drawdown_eom] > 0 OR [max_drawdown_in_month] < -1.0 OR [max_drawdown_in_month] > 0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM mrisk_cleaned
-- )
-- MERGE silver.monthly_risk AS tgt
-- USING mrisk_flagged AS src
--     ON tgt.[ticker] = src.[ticker] AND tgt.[month_end] = src.[month_end]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[monthly_return] = src.[monthly_return],
--         tgt.[vol_20d_ann] = src.[vol_20d_ann],
--         tgt.[drawdown_eom] = src.[drawdown_eom],
--         tgt.[max_drawdown_in_month] = src.[max_drawdown_in_month],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([ticker], [month_end], [monthly_return], [vol_20d_ann], [drawdown_eom], [max_drawdown_in_month], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[ticker], src.[month_end], src.[monthly_return], src.[vol_20d_ann], src.[drawdown_eom], src.[max_drawdown_in_month], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'monthly_risk' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.monthly_risk
-- GO


-- IF OBJECT_ID('silver.benchmark_prices', 'U') IS NULL
-- CREATE TABLE silver.benchmark_prices (
--     symbol NVARCHAR(10) NOT NULL,
--     [date] DATE NOT NULL,
--     [close] DECIMAL(18,6),
--     [return] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_benchmark_prices PRIMARY KEY (symbol, [date])
-- );

-- WITH benchmark_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY (LTRIM(RTRIM(symbol))), (LTRIM(RTRIM([date])))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.benchmark_prices
--     WHERE NULLIF(LTRIM(RTRIM(symbol)), '') IS NOT NULL
--       AND NULLIF(LTRIM(RTRIM([date])), '') IS NOT NULL
-- ),
-- BENCHMARK_cleaned AS (
--     SELECT
--         UPPER(LTRIM(RTRIM(symbol))) AS symbol,
--         TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
--         TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,6)) AS [close],
--         TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS DECIMAL(18,6)) AS [return]
--     FROM benchmark_latest
--     WHERE rn = 1
-- ),
-- benchmark_flagged AS (
--     SELECT
--         symbol, [date], [close], [return],
--         CASE WHEN
--             symbol IS NULL OR [date] IS NULL OR [close] IS NULL OR [return] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN
--             (symbol IS NOT NULL AND LEN(symbol) > 10)
--         OR ([date] IS NOT NULL AND LEN(TRY_CAST([date] AS DATE)) > 255)
--         OR ([close] IS NOT NULL AND TRY_CAST([close] AS DECIMAL(18,6)) IS NULL)
--         OR ([return] IS NOT NULL AND TRY_CAST([return] AS DECIMAL(18,6)) IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN
--             [return] < -1.0 OR [return] > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM BENCHMARK_cleaned
-- )
-- MERGE silver.benchmark_prices AS tgt
-- USING benchmark_flagged AS src
--     ON tgt.symbol = src.symbol AND tgt.[date] = src.[date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         [close] = src.[close],
--         [return] = src.[return],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT (symbol, [date], [close], [return], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.symbol, src.[date], src.[close], src.[return], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;
-- GO


-- SELECT
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.benchmark_prices;
-- GO


-- IF OBJECT_ID('silver.event_study', 'U') IS NULL
-- CREATE TABLE silver.event_study (
--     [event_id] INT NOT NULL,
--     [ticker] NVARCHAR(10),
--     [event_type] NVARCHAR(25),
--     [reaction_date] DATE,
--     [ret_m1] DECIMAL(18,6),
--     [ret_d0] DECIMAL(18,6),
--     [ret_p1] DECIMAL(18,6),
--     [ret_p2] DECIMAL(18,6),
--     [volume_ratio_d0] DECIMAL(18,6),
--     [surprise_pct] DECIMAL(18,6),
--     [abn_d0] DECIMAL(18,6),
--     [car_m1_p1] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_event_study PRIMARY KEY ([event_id])
-- );
-- GO

-- WITH es_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT)
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.event_study
--     WHERE TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT) IS NOT NULL
-- ),
-- es_cleaned AS (
--     SELECT
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT) AS [event_id],
--         NULLIF(LTRIM(RTRIM([event_id])), '') AS [raw_event_id],
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
--         NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
--         LEFT(NULLIF(LTRIM(RTRIM([event_type])), ''), 25) AS [event_type],
--         NULLIF(LTRIM(RTRIM([event_type])), '') AS [raw_event_type],
--         COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([reaction_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([reaction_date])), '') AS DATETIMEOFFSET) AS DATE)) AS [reaction_date],
--         NULLIF(LTRIM(RTRIM([reaction_date])), '') AS [raw_reaction_date],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_m1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_m1],
--         NULLIF(LTRIM(RTRIM([ret_m1])), '') AS [raw_ret_m1],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_d0],
--         NULLIF(LTRIM(RTRIM([ret_d0])), '') AS [raw_ret_d0],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_p1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_p1],
--         NULLIF(LTRIM(RTRIM([ret_p1])), '') AS [raw_ret_p1],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_p2])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_p2],
--         NULLIF(LTRIM(RTRIM([ret_p2])), '') AS [raw_ret_p2],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([volume_ratio_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [volume_ratio_d0],
--         NULLIF(LTRIM(RTRIM([volume_ratio_d0])), '') AS [raw_volume_ratio_d0],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([surprise_pct])), '') AS FLOAT) AS DECIMAL(18,6)) AS [surprise_pct],
--         NULLIF(LTRIM(RTRIM([surprise_pct])), '') AS [raw_surprise_pct],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([abn_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [abn_d0],
--         NULLIF(LTRIM(RTRIM([abn_d0])), '') AS [raw_abn_d0],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([car_m1_p1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [car_m1_p1],
--         NULLIF(LTRIM(RTRIM([car_m1_p1])), '') AS [raw_car_m1_p1]
--     FROM es_latest
--     WHERE rn = 1
-- ),
-- es_flagged AS (
--     SELECT
--         [event_id], [ticker], [event_type], [reaction_date], [ret_m1], [ret_d0], [ret_p1], [ret_p2], [volume_ratio_d0], [surprise_pct], [abn_d0], [car_m1_p1],
--         CASE WHEN [ticker] IS NULL
--             OR [event_type] IS NULL
--             OR [raw_reaction_date] IS NULL
--             OR [raw_ret_m1] IS NULL
--             OR [raw_ret_d0] IS NULL
--             OR [raw_ret_p1] IS NULL
--             OR [raw_ret_p2] IS NULL
--             OR [raw_volume_ratio_d0] IS NULL
--             OR [raw_abn_d0] IS NULL
--             OR [raw_car_m1_p1] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN ([raw_event_id] IS NOT NULL AND [event_id] IS NULL)
--             OR LEN([raw_ticker]) > 10
--             OR LEN([raw_event_type]) > 25
--             OR ([raw_reaction_date] IS NOT NULL AND [reaction_date] IS NULL)
--             OR ([raw_ret_m1] IS NOT NULL AND [ret_m1] IS NULL)
--             OR ([raw_ret_d0] IS NOT NULL AND [ret_d0] IS NULL)
--             OR ([raw_ret_p1] IS NOT NULL AND [ret_p1] IS NULL)
--             OR ([raw_ret_p2] IS NOT NULL AND [ret_p2] IS NULL)
--             OR ([raw_volume_ratio_d0] IS NOT NULL AND [volume_ratio_d0] IS NULL)
--             OR ([raw_surprise_pct] IS NOT NULL AND [surprise_pct] IS NULL)
--             OR ([raw_abn_d0] IS NOT NULL AND [abn_d0] IS NULL)
--             OR ([raw_car_m1_p1] IS NOT NULL AND [car_m1_p1] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [ret_m1] < -1.0 OR [ret_m1] > 1.0 OR [ret_d0] < -1.0 OR [ret_d0] > 1.0 OR [ret_p1] < -1.0 OR [ret_p1] > 1.0 OR [ret_p2] < -1.0 OR [ret_p2] > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM es_cleaned
-- )
-- MERGE silver.event_study AS tgt
-- USING es_flagged AS src
--     ON tgt.[event_id] = src.[event_id]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[ticker] = src.[ticker],
--         tgt.[event_type] = src.[event_type],
--         tgt.[reaction_date] = src.[reaction_date],
--         tgt.[ret_m1] = src.[ret_m1],
--         tgt.[ret_d0] = src.[ret_d0],
--         tgt.[ret_p1] = src.[ret_p1],
--         tgt.[ret_p2] = src.[ret_p2],
--         tgt.[volume_ratio_d0] = src.[volume_ratio_d0],
--         tgt.[surprise_pct] = src.[surprise_pct],
--         tgt.[abn_d0] = src.[abn_d0],
--         tgt.[car_m1_p1] = src.[car_m1_p1],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([event_id], [ticker], [event_type], [reaction_date], [ret_m1], [ret_d0], [ret_p1], [ret_p2], [volume_ratio_d0], [surprise_pct], [abn_d0], [car_m1_p1], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[event_id], src.[ticker], src.[event_type], src.[reaction_date], src.[ret_m1], src.[ret_d0], src.[ret_p1], src.[ret_p2], src.[volume_ratio_d0], src.[surprise_pct], src.[abn_d0], src.[car_m1_p1], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'event_study' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.event_study
-- GO

-- -- =====================  silver.risk_daily  (from bronze.risk_daily)  =====================
-- IF OBJECT_ID('silver.risk_daily', 'U') IS NULL
-- CREATE TABLE silver.risk_daily (
--     [ticker] NVARCHAR(10) NOT NULL,
--     [date] DATE NOT NULL,
--     [vol_20d_ann] DECIMAL(18,6),
--     [vol_63d_ann] DECIMAL(18,6),
--     [running_peak] DECIMAL(18,6),
--     [drawdown] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_risk_daily PRIMARY KEY ([ticker], [date])
-- );
-- GO

-- WITH rd_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.risk_daily
--     WHERE LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
--       AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
-- ),
-- rd_cleaned AS (
--     SELECT
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
--         NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
--         COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) AS [date],
--         NULLIF(LTRIM(RTRIM([date])), '') AS [raw_date],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_20d_ann],
--         NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS [raw_vol_20d_ann],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_63d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_63d_ann],
--         NULLIF(LTRIM(RTRIM([vol_63d_ann])), '') AS [raw_vol_63d_ann],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([running_peak])), '') AS FLOAT) AS DECIMAL(18,6)) AS [running_peak],
--         NULLIF(LTRIM(RTRIM([running_peak])), '') AS [raw_running_peak],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown],
--         NULLIF(LTRIM(RTRIM([drawdown])), '') AS [raw_drawdown]
--     FROM rd_latest
--     WHERE rn = 1
-- ),
-- rd_flagged AS (
--     SELECT
--         [ticker], [date], [vol_20d_ann], [vol_63d_ann], [running_peak], [drawdown],
--         CASE WHEN [raw_vol_20d_ann] IS NULL
--             OR [raw_vol_63d_ann] IS NULL
--             OR [raw_running_peak] IS NULL
--             OR [raw_drawdown] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN LEN([raw_ticker]) > 10
--             OR ([raw_date] IS NOT NULL AND [date] IS NULL)
--             OR ([raw_vol_20d_ann] IS NOT NULL AND [vol_20d_ann] IS NULL)
--             OR ([raw_vol_63d_ann] IS NOT NULL AND [vol_63d_ann] IS NULL)
--             OR ([raw_running_peak] IS NOT NULL AND [running_peak] IS NULL)
--             OR ([raw_drawdown] IS NOT NULL AND [drawdown] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [vol_20d_ann] < 0 OR [vol_20d_ann] > 1 OR [vol_63d_ann] < 0 OR [vol_63d_ann] > 1 OR [drawdown] < -1.0 OR [drawdown] > 0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM rd_cleaned
-- )
-- MERGE silver.risk_daily AS tgt
-- USING rd_flagged AS src
--     ON tgt.[ticker] = src.[ticker] AND tgt.[date] = src.[date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[vol_20d_ann] = src.[vol_20d_ann],
--         tgt.[vol_63d_ann] = src.[vol_63d_ann],
--         tgt.[running_peak] = src.[running_peak],
--         tgt.[drawdown] = src.[drawdown],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([ticker], [date], [vol_20d_ann], [vol_63d_ann], [running_peak], [drawdown], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[ticker], src.[date], src.[vol_20d_ann], src.[vol_63d_ann], src.[running_peak], src.[drawdown], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'risk_daily' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.risk_daily
-- GO

-- -- =====================  silver.correlation_pairs  (from bronze.correlation_pairs)  =====================
-- IF OBJECT_ID('silver.correlation_pairs', 'U') IS NULL
-- CREATE TABLE silver.correlation_pairs (
--     [ticker_a] NVARCHAR(10) NOT NULL,
--     [ticker_b] NVARCHAR(10) NOT NULL,
--     [window_type] NVARCHAR(15) NOT NULL,
--     [as_of_date] DATE NOT NULL,
--     [correlation] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_correlation_pairs PRIMARY KEY ([ticker_a], [ticker_b], [window_type], [as_of_date])
-- );
-- GO

-- WITH cp_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10), LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10), LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.correlation_pairs
--     WHERE LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10) IS NOT NULL
--       AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10) IS NOT NULL
--       AND LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15) IS NOT NULL
--       AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
-- ),
-- cp_cleaned AS (
--     SELECT
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10) AS [ticker_a],
--         NULLIF(LTRIM(RTRIM([ticker_a])), '') AS [raw_ticker_a],
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10) AS [ticker_b],
--         NULLIF(LTRIM(RTRIM([ticker_b])), '') AS [raw_ticker_b],
--         LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15) AS [window_type],
--         NULLIF(LTRIM(RTRIM([window_type])), '') AS [raw_window_type],
--         COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE)) AS [as_of_date],
--         NULLIF(LTRIM(RTRIM([as_of_date])), '') AS [raw_as_of_date],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([correlation])), '') AS FLOAT) AS DECIMAL(18,6)) AS [correlation],
--         NULLIF(LTRIM(RTRIM([correlation])), '') AS [raw_correlation]
--     FROM cp_latest
--     WHERE rn = 1
-- ),
-- cp_flagged AS (
--     SELECT
--         [ticker_a], [ticker_b], [window_type], [as_of_date], [correlation],
--         CASE WHEN [raw_correlation] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN LEN([raw_ticker_a]) > 10
--             OR LEN([raw_ticker_b]) > 10
--             OR LEN([raw_window_type]) > 15
--             OR ([raw_as_of_date] IS NOT NULL AND [as_of_date] IS NULL)
--             OR ([raw_correlation] IS NOT NULL AND [correlation] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [correlation] < -1.0 OR [correlation] > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM cp_cleaned
-- )
-- MERGE silver.correlation_pairs AS tgt
-- USING cp_flagged AS src
--     ON tgt.[ticker_a] = src.[ticker_a] AND tgt.[ticker_b] = src.[ticker_b] AND tgt.[window_type] = src.[window_type] AND tgt.[as_of_date] = src.[as_of_date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[correlation] = src.[correlation],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([ticker_a], [ticker_b], [window_type], [as_of_date], [correlation], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[ticker_a], src.[ticker_b], src.[window_type], src.[as_of_date], src.[correlation], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'correlation_pairs' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.correlation_pairs
-- GO

-- -- =====================  silver.portfolio_daily  (from bronze.portfolio_daily)  =====================
-- IF OBJECT_ID('silver.portfolio_daily', 'U') IS NULL
-- CREATE TABLE silver.portfolio_daily (
--     [portfolio_id] INT NOT NULL,
--     [date] DATE NOT NULL,
--     [daily_return] DECIMAL(18,6),
--     [value_index] DECIMAL(18,6),
--     [drawdown] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_portfolio_daily PRIMARY KEY ([portfolio_id], [date])
-- );
-- GO

-- WITH pd_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE))
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.portfolio_daily
--     WHERE TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
--       AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
-- ),
-- pd_cleaned AS (
--     SELECT
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
--         NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
--         COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) AS [date],
--         NULLIF(LTRIM(RTRIM([date])), '') AS [raw_date],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([daily_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [daily_return],
--         NULLIF(LTRIM(RTRIM([daily_return])), '') AS [raw_daily_return],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([value_index])), '') AS FLOAT) AS DECIMAL(18,6)) AS [value_index],
--         NULLIF(LTRIM(RTRIM([value_index])), '') AS [raw_value_index],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown],
--         NULLIF(LTRIM(RTRIM([drawdown])), '') AS [raw_drawdown]
--     FROM pd_latest
--     WHERE rn = 1
-- ),
-- pd_flagged AS (
--     SELECT
--         [portfolio_id], [date], [daily_return], [value_index], [drawdown],
--         CASE WHEN [raw_daily_return] IS NULL
--             OR [raw_value_index] IS NULL
--             OR [raw_drawdown] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
--             OR ([raw_date] IS NOT NULL AND [date] IS NULL)
--             OR ([raw_daily_return] IS NOT NULL AND [daily_return] IS NULL)
--             OR ([raw_value_index] IS NOT NULL AND [value_index] IS NULL)
--             OR ([raw_drawdown] IS NOT NULL AND [drawdown] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [daily_return] < -1.0 OR [daily_return] > 1.0 OR [value_index] < 0 OR [value_index] > 1000000 OR [drawdown] < -1.0 OR [drawdown] > 0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM pd_cleaned
-- )
-- MERGE silver.portfolio_daily AS tgt
-- USING pd_flagged AS src
--     ON tgt.[portfolio_id] = src.[portfolio_id] AND tgt.[date] = src.[date]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[daily_return] = src.[daily_return],
--         tgt.[value_index] = src.[value_index],
--         tgt.[drawdown] = src.[drawdown],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([portfolio_id], [date], [daily_return], [value_index], [drawdown], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[portfolio_id], src.[date], src.[daily_return], src.[value_index], src.[drawdown], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'portfolio_daily' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.portfolio_daily
-- GO

-- -- =====================  silver.portfolio_metrics  (from bronze.portfolio_metrics)  =====================
-- IF OBJECT_ID('silver.portfolio_metrics', 'U') IS NULL
-- CREATE TABLE silver.portfolio_metrics (
--     [portfolio_id] INT NOT NULL,
--     [portfolio_name] NVARCHAR(30),
--     [ann_return] DECIMAL(18,6),
--     [ann_vol] DECIMAL(18,6),
--     [sharpe] DECIMAL(18,6),
--     [max_drawdown] DECIMAL(18,6),
--     [var_95_hist] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_portfolio_metrics PRIMARY KEY ([portfolio_id])
-- );
-- GO

-- WITH pm_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT)
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.portfolio_metrics
--     WHERE TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
-- ),
-- pm_cleaned AS (
--     SELECT
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
--         NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
--         LEFT(NULLIF(LTRIM(RTRIM([portfolio_name])), ''), 30) AS [portfolio_name],
--         NULLIF(LTRIM(RTRIM([portfolio_name])), '') AS [raw_portfolio_name],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ann_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ann_return],
--         NULLIF(LTRIM(RTRIM([ann_return])), '') AS [raw_ann_return],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ann_vol])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ann_vol],
--         NULLIF(LTRIM(RTRIM([ann_vol])), '') AS [raw_ann_vol],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([sharpe])), '') AS FLOAT) AS DECIMAL(18,6)) AS [sharpe],
--         NULLIF(LTRIM(RTRIM([sharpe])), '') AS [raw_sharpe],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([max_drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [max_drawdown],
--         NULLIF(LTRIM(RTRIM([max_drawdown])), '') AS [raw_max_drawdown],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([var_95_hist])), '') AS FLOAT) AS DECIMAL(18,6)) AS [var_95_hist],
--         NULLIF(LTRIM(RTRIM([var_95_hist])), '') AS [raw_var_95_hist]
--     FROM pm_latest
--     WHERE rn = 1
-- ),
-- pm_flagged AS (
--     SELECT
--         [portfolio_id], [portfolio_name], [ann_return], [ann_vol], [sharpe], [max_drawdown], [var_95_hist],
--         CASE WHEN [portfolio_name] IS NULL
--             OR [raw_ann_return] IS NULL
--             OR [raw_ann_vol] IS NULL
--             OR [raw_sharpe] IS NULL
--             OR [raw_max_drawdown] IS NULL
--             OR [raw_var_95_hist] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
--             OR LEN([raw_portfolio_name]) > 30
--             OR ([raw_ann_return] IS NOT NULL AND [ann_return] IS NULL)
--             OR ([raw_ann_vol] IS NOT NULL AND [ann_vol] IS NULL)
--             OR ([raw_sharpe] IS NOT NULL AND [sharpe] IS NULL)
--             OR ([raw_max_drawdown] IS NOT NULL AND [max_drawdown] IS NULL)
--             OR ([raw_var_95_hist] IS NOT NULL AND [var_95_hist] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [ann_return] < -1.0 OR [ann_return] > 1.0 OR [ann_vol] < 0 OR [ann_vol] > 1.0 OR [sharpe] < -10.0 OR [sharpe] > 10.0 OR [max_drawdown] < -1.0 OR [max_drawdown] > 0 OR [var_95_hist] < -1.0 OR [var_95_hist] > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM pm_cleaned
-- )
-- MERGE silver.portfolio_metrics AS tgt
-- USING pm_flagged AS src
--     ON tgt.[portfolio_id] = src.[portfolio_id]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[portfolio_name] = src.[portfolio_name],
--         tgt.[ann_return] = src.[ann_return],
--         tgt.[ann_vol] = src.[ann_vol],
--         tgt.[sharpe] = src.[sharpe],
--         tgt.[max_drawdown] = src.[max_drawdown],
--         tgt.[var_95_hist] = src.[var_95_hist],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([portfolio_id], [portfolio_name], [ann_return], [ann_vol], [sharpe], [max_drawdown], [var_95_hist], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[portfolio_id], src.[portfolio_name], src.[ann_return], src.[ann_vol], src.[sharpe], src.[max_drawdown], src.[var_95_hist], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'portfolio_metrics' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.portfolio_metrics
-- GO

-- -- =====================  silver.portfolio_weights  (from bronze.portfolio_weights)  =====================
-- IF OBJECT_ID('silver.portfolio_weights', 'U') IS NULL
-- CREATE TABLE silver.portfolio_weights (
--     [portfolio_id] INT NOT NULL,
--     [ticker] NVARCHAR(10) NOT NULL,
--     [weight] DECIMAL(18,6),
--     has_missing_value BIT NOT NULL DEFAULT 0,
--     has_invalid_value BIT NOT NULL DEFAULT 0,
--     has_outlier_value BIT NOT NULL DEFAULT 0,
--     CONSTRAINT PK_silver_portfolio_weights PRIMARY KEY ([portfolio_id], [ticker])
-- );
-- GO

-- WITH pw_latest AS (
--     SELECT *,
--         ROW_NUMBER() OVER (
--             PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT), LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10)
--             ORDER BY bronze_id DESC
--         ) AS rn
--     FROM bronze.portfolio_weights
--     WHERE TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
--       AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
-- ),
-- pw_cleaned AS (
--     SELECT
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
--         NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
--         LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
--         NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
--         TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([weight])), '') AS FLOAT) AS DECIMAL(18,6)) AS [weight],
--         NULLIF(LTRIM(RTRIM([weight])), '') AS [raw_weight]
--     FROM pw_latest
--     WHERE rn = 1
-- ),
-- pw_flagged AS (
--     SELECT
--         [portfolio_id], [ticker], [weight],
--         CASE WHEN [raw_weight] IS NULL
--         THEN 1 ELSE 0 END AS has_missing_value,
--         CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
--             OR LEN([raw_ticker]) > 10
--             OR ([raw_weight] IS NOT NULL AND [weight] IS NULL)
--         THEN 1 ELSE 0 END AS has_invalid_value,
--         CASE WHEN [weight] < 0 OR [weight] > 1.0
--         THEN 1 ELSE 0 END AS has_outlier_value
--     FROM pw_cleaned
-- )
-- MERGE silver.portfolio_weights AS tgt
-- USING pw_flagged AS src
--     ON tgt.[portfolio_id] = src.[portfolio_id] AND tgt.[ticker] = src.[ticker]
-- WHEN MATCHED THEN
--     UPDATE SET
--         tgt.[weight] = src.[weight],
--         tgt.has_missing_value = src.has_missing_value,
--         tgt.has_invalid_value = src.has_invalid_value,
--         tgt.has_outlier_value = src.has_outlier_value
-- WHEN NOT MATCHED THEN
--     INSERT ([portfolio_id], [ticker], [weight], has_missing_value, has_invalid_value, has_outlier_value)
--     VALUES (src.[portfolio_id], src.[ticker], src.[weight], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
-- ;   -- the semicolon that ends the MERGE statement
-- GO

-- SELECT
--     'portfolio_weights' AS silver_table,
--     COUNT(*) AS total_rows,
--     SUM(CAST(has_missing_value AS INT)) AS rows_missing,
--     SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
--     SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
-- FROM silver.portfolio_weights
-- GO


































 
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'etl')
    EXEC('CREATE SCHEMA etl');
GO

IF OBJECT_ID('etl.watermark', 'U') IS NULL
CREATE TABLE etl.watermark (
    table_name      NVARCHAR(128) NOT NULL,
    last_bronze_id  BIGINT        NOT NULL,
    updated_at      DATETIME2     NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_etl_watermark PRIMARY KEY (table_name)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'silver')
    EXEC('CREATE SCHEMA silver');


IF OBJECT_ID('silver.market_prices', 'U') IS NULL
CREATE TABLE silver.market_prices (
    ticker           NVARCHAR(10)    NOT NULL,
    [date]           DATE           NOT NULL,
    [open]           DECIMAL(18,4)  NOT NULL,
    high             DECIMAL(18,4)  NOT NULL,
    low              DECIMAL(18,4)  NOT NULL,
    [close]          DECIMAL(18,4)  NOT NULL,
    volume           BIGINT         NOT NULL,
    [return]         DECIMAL(18,6)  NULL,      -- empty on the first day of each stock
    next_day_return  DECIMAL(18,6)  NULL,      -- empty on the last day of each stock
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_market_prices PRIMARY KEY (ticker, [date])
);
Go



DECLARE @last_market_prices BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.market_prices) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.market_prices'), 0) END,
        @max_market_prices BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.market);
WITH mkt_latest AS (
    -- keep only the newest copy of each (ticker, date) rows without a usable key are left in bronze
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY UPPER(LTRIM(RTRIM(ticker))), TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE)
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.market
    WHERE bronze_id > @last_market_prices AND bronze_id <= @max_market_prices
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
      AND TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) IS NOT NULL
),
mkt_cleaned AS (
    -- trim text, turn '' into NULL, convert types keep the raw text to tell "empty" from "invalid"
    SELECT
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
        TRY_CAST(NULLIF(LTRIM(RTRIM([open])),  '') AS DECIMAL(18,4)) AS [open],
        NULLIF(LTRIM(RTRIM([open])),  '') AS raw_open,
        TRY_CAST(NULLIF(LTRIM(RTRIM(high)),    '') AS DECIMAL(18,4)) AS high,
        NULLIF(LTRIM(RTRIM(high)),    '') AS raw_high,
        TRY_CAST(NULLIF(LTRIM(RTRIM(low)),     '') AS DECIMAL(18,4)) AS low,
        NULLIF(LTRIM(RTRIM(low)),     '') AS raw_low,
        TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,4)) AS [close],
        NULLIF(LTRIM(RTRIM([close])), '') AS raw_close,
        -- via FLOAT so values like "1.2E+08" or "123.0" still convert
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(volume)), '') AS FLOAT) AS BIGINT) AS volume,
        NULLIF(LTRIM(RTRIM(volume)), '') AS raw_volume,
        -- via FLOAT so tiny values written like "1e-05" still convert
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [return],
        NULLIF(LTRIM(RTRIM([return])), '') AS raw_return,
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(next_day_return)), '') AS FLOAT) AS DECIMAL(18,6)) AS next_day_return,
        NULLIF(LTRIM(RTRIM(next_day_return)), '') AS raw_next_day_return
    FROM mkt_latest
    WHERE rn = 1
),
flagged AS (
    SELECT
        ticker, [date], [open], high, low, [close], volume, [return], next_day_return,
        -- missing: a required price/volume was empty (an empty return is normal on the first/last day, so it is not counted)
        CASE WHEN
            raw_open IS NULL OR raw_high IS NULL OR raw_low IS NULL OR raw_close IS NULL OR raw_volume IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        -- invalid: text that could not be converted, or values that break basic market rules
        CASE WHEN
            (raw_open IS NOT NULL AND [open] IS NULL)
        OR (raw_high IS NOT NULL AND high IS NULL)
        OR (raw_low IS NOT NULL AND low IS NULL)
        OR (raw_close IS NOT NULL AND [close] IS NULL)
        OR (raw_volume IS NOT NULL AND volume IS NULL)
        OR (raw_return IS NOT NULL AND [return] IS NULL)
        OR (raw_next_day_return IS NOT NULL AND next_day_return IS NULL)
        OR high < low
        OR [open] <= 0 OR high <= 0 OR low <= 0 OR [close] <= 0
        OR volume < 0
        THEN 1 ELSE 0 END AS has_invalid_value,
        -- outlier: a daily move above 25% (a flag only, the row is kept change 0.25 if you want)
        CASE WHEN ABS([return]) > 0.25 OR ABS(next_day_return) > 0.25
        THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS has_outlier_value
    FROM mkt_cleaned
)
MERGE silver.market_prices AS tgt
USING flagged AS src
    ON tgt.ticker = src.ticker AND tgt.[date] = src.[date]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[open] = src.[open],
        tgt.high = src.high,
        tgt.low = src.low,
        tgt.[close] = src.[close],
        tgt.volume = src.volume,
        tgt.[return] = src.[return],
        tgt.next_day_return = src.next_day_return,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (ticker, [date], [open], high, low, [close], volume, [return], next_day_return, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.ticker, src.[date], src.[open], src.high, src.low, src.[close], src.volume, src.[return], src.next_day_return, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_market_prices, updated_at = SYSDATETIME() WHERE table_name = 'silver.market_prices';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.market_prices', @max_market_prices);
GO
 
-- Checks after loading
SELECT COUNT(*) AS silver_rows FROM silver.market_prices;
 
SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.market_prices;
GO
 

 


-- one-time fix: if silver.artcl_senti still has the old text type for the sentiment scores, drop it (it is rebuilt from bronze below)
IF OBJECT_ID('silver.artcl_senti', 'U') IS NOT NULL
   AND ISNULL((SELECT TYPE_NAME(c.user_type_id) FROM sys.columns AS c
               WHERE c.object_id = OBJECT_ID('silver.artcl_senti') AND c.name = 'finbert_positive'), 'none') <> 'float'
    DROP TABLE silver.artcl_senti;

IF OBJECT_ID('silver.artcl_senti', 'U') IS NULL
CREATE TABLE silver.artcl_senti (
    article_id INT NOT NULL,
    published_at DATETIME,
    updated_at DATETIME,
    title NVARCHAR(MAX),
    summary NVARCHAR(MAX),
    author NVARCHAR(50),
    [source] NVARCHAR(25),
    url NVARCHAR(MAX),
    symbols_raw NVARCHAR(MAX),
    symbols NVARCHAR(MAX),
    finbert_label NVARCHAR(20),
    finbert_positive FLOAT,
    finbert_negative FLOAT,
    finbert_neutral FLOAT,
    finbert_score FLOAT,
    sentiment_text NVARCHAR(MAX),
    quality_missing_title BIT,
    quality_missing_published_at BIT,
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_artcl_senti PRIMARY KEY (article_id)
);


DECLARE @last_artcl_senti BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.artcl_senti) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.artcl_senti'), 0) END,
        @max_artcl_senti BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.artcl_senti);
WITH artcl_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(article_id)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.artcl_senti
    WHERE bronze_id > @last_artcl_senti AND bronze_id <= @max_artcl_senti
      AND NULLIF(LTRIM(RTRIM(article_id)), '') IS NOT NULL
),
artcl_cleaned AS (
    SELECT
        TRY_CAST(NULLIF(LTRIM(RTRIM(article_id)), '') AS INT) AS article_id,
        TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(published_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS published_at,
        NULLIF(LTRIM(RTRIM(published_at)), '') AS raw_published_at,
        TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(updated_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS updated_at,
        NULLIF(LTRIM(RTRIM(updated_at)), '') AS raw_updated_at,
        title, summary, author, [source], url, symbols_raw, symbols,
        finbert_label,
        TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_positive)), '') AS FLOAT) AS finbert_positive,
        TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_negative)), '') AS FLOAT) AS finbert_negative,
        TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_neutral)), '') AS FLOAT) AS finbert_neutral,
        TRY_CAST(NULLIF(LTRIM(RTRIM(finbert_score)), '') AS FLOAT) AS finbert_score,
        sentiment_text,
        CASE WHEN UPPER(LTRIM(RTRIM(quality_missing_title))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
             WHEN UPPER(LTRIM(RTRIM(quality_missing_title))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
        END AS quality_missing_title,
        NULLIF(LTRIM(RTRIM(quality_missing_title)), '') AS raw_quality_missing_title,
        CASE WHEN UPPER(LTRIM(RTRIM(quality_missing_published_at))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
             WHEN UPPER(LTRIM(RTRIM(quality_missing_published_at))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
        END AS quality_missing_published_at,
        NULLIF(LTRIM(RTRIM(quality_missing_published_at)), '') AS raw_quality_missing_published_at
    FROM artcl_latest
    WHERE rn = 1
),
artcl_flagged AS (
    SELECT
        article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols,
        finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score,
        sentiment_text, quality_missing_title, quality_missing_published_at,
        CASE WHEN
            article_id IS NULL OR title IS NULL  OR author IS NULL OR url IS NULL OR symbols_raw IS NULL OR symbols IS NULL OR finbert_label IS NULL OR finbert_positive IS NULL OR finbert_negative IS NULL OR finbert_neutral IS NULL OR finbert_score IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (article_id IS NOT NULL AND TRY_CAST(article_id AS INT) IS NULL)
        OR (raw_published_at IS NOT NULL AND published_at IS NULL)
        OR (raw_updated_at IS NOT NULL AND updated_at IS NULL)
        OR (raw_quality_missing_title IS NOT NULL AND quality_missing_title IS NULL)
        OR (raw_quality_missing_published_at IS NOT NULL AND quality_missing_published_at IS NULL)
        OR (finbert_positive IS NOT NULL AND TRY_CAST(finbert_positive AS FLOAT) IS NULL)
        OR (finbert_negative IS NOT NULL AND TRY_CAST(finbert_negative AS FLOAT) IS NULL)
        OR (finbert_neutral IS NOT NULL AND TRY_CAST(finbert_neutral AS FLOAT) IS NULL)
        OR (finbert_score IS NOT NULL AND TRY_CAST(finbert_score AS FLOAT) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            finbert_score < -1.0 OR finbert_score > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM artcl_cleaned
)
MERGE silver.artcl_senti AS tgt
USING artcl_flagged AS src
    ON tgt.article_id = src.article_id
WHEN MATCHED THEN
    UPDATE SET
        tgt.published_at = src.published_at,
        tgt.updated_at = src.updated_at,
        tgt.title = src.title,
        tgt.summary = src.summary,
        tgt.author = src.author,
        tgt.[source] = src.[source],
        tgt.url = src.url,
        tgt.symbols_raw = src.symbols_raw,
        tgt.symbols = src.symbols,
        tgt.finbert_label = src.finbert_label,
        tgt.finbert_positive = src.finbert_positive,
        tgt.finbert_negative = src.finbert_negative,
        tgt.finbert_neutral = src.finbert_neutral,
        tgt.finbert_score = src.finbert_score,
        tgt.sentiment_text = src.sentiment_text,
        tgt.quality_missing_title = src.quality_missing_title,
        tgt.quality_missing_published_at = src.quality_missing_published_at,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (article_id, published_at, updated_at, title, summary, author, [source], url, symbols_raw, symbols, finbert_label, finbert_positive, finbert_negative, finbert_neutral, finbert_score, sentiment_text, quality_missing_title, quality_missing_published_at, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.article_id, src.published_at, src.updated_at, src.title, src.summary, src.author, src.[source], src.url, src.symbols_raw, src.symbols, src.finbert_label, src.finbert_positive, src.finbert_negative, src.finbert_neutral, src.finbert_score, src.sentiment_text, src.quality_missing_title, src.quality_missing_published_at, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_artcl_senti, updated_at = SYSDATETIME() WHERE table_name = 'silver.artcl_senti';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.artcl_senti', @max_artcl_senti);
GO 

SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.artcl_senti;
GO
 

 IF OBJECT_ID('silver.companies', 'U') IS NULL
CREATE TABLE silver.companies (
    ticker NVARCHAR(10) NOT NULL ,
    company_name NVARCHAR(150) NOT NULL,
    sector NVARCHAR(50) NOT NULL,
    industry NVARCHAR(100) NOT NULL,
    currency NVARCHAR(10) NOT NULL,
    cik INT ,
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_companies PRIMARY KEY (ticker)
);
DECLARE @last_companies BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.companies) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.companies'), 0) END,
        @max_companies BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.companies);
WITH comp_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(ticker)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.companies
    WHERE bronze_id > @last_companies AND bronze_id <= @max_companies
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
),
comp_cleaned AS (
    SELECT
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        company_name, sector, industry, currency,
        TRY_CAST(NULLIF(LTRIM(RTRIM(cik)), '') AS INT) AS cik
    FROM comp_latest
    WHERE rn = 1
),
comp_flagged AS (
    SELECT
        ticker, company_name, sector, industry, currency, cik,
        CASE WHEN
            ticker IS NULL OR company_name IS NULL OR sector IS NULL OR industry IS NULL OR currency IS NULL OR cik IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (ticker IS NOT NULL AND LEN(ticker) > 10)
        OR (company_name IS NOT NULL AND LEN(company_name) > 150)
        OR (sector IS NOT NULL AND LEN(sector) > 50)
        OR (industry IS NOT NULL AND LEN(industry) > 100)
        OR (currency IS NOT NULL AND LEN(currency) > 10)
        OR (cik IS NOT NULL AND TRY_CAST(cik AS INT) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            cik < 0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM comp_cleaned
)
MERGE silver.companies AS tgt 
USING comp_flagged AS src
    ON tgt.ticker = src.ticker
WHEN MATCHED THEN
    UPDATE SET
        tgt.company_name = src.company_name,
        tgt.sector = src.sector,
        tgt.industry = src.industry,
        tgt.currency = src.currency,
        tgt.cik = src.cik,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (ticker, company_name, sector, industry, currency, cik, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.ticker, src.company_name, src.sector, src.industry, src.currency, src.cik, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_companies, updated_at = SYSDATETIME() WHERE table_name = 'silver.companies';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.companies', @max_companies);
GO    

SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.companies;
GO

IF OBJECT_ID('silver.news_tickers', 'U') IS NULL
CREATE TABLE silver.news_tickers (
    article_id INT NOT NULL,
    ticker NVARCHAR(10) NOT NULL,
    n_symbols_total INT,
    n_project_tickers INT,
    published_at DATETIME,
    reaction_date DATETIME,
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_news_tickers PRIMARY KEY (article_id, ticker)
);
DECLARE @last_news_tickers BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.news_tickers) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.news_tickers'), 0) END,
        @max_news_tickers BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.news_tickers);
WITH news_tickers_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(article_id))), (LTRIM(RTRIM(ticker)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.news_tickers
    WHERE bronze_id > @last_news_tickers AND bronze_id <= @max_news_tickers
      AND NULLIF(LTRIM(RTRIM(article_id)), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
),
news_tickers_cleaned AS (
    SELECT
        CAST(NULLIF(LTRIM(RTRIM(article_id)), '') AS INT) AS article_id,
        NULLIF(LTRIM(RTRIM(ticker)), '') AS ticker,
        CAST(NULLIF(LTRIM(RTRIM(n_symbols_total)), '') AS INT) AS n_symbols_total,
        CAST(NULLIF(LTRIM(RTRIM(n_project_tickers)), '') AS INT) AS n_project_tickers,
        TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(published_at)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS published_at,
        NULLIF(LTRIM(RTRIM(published_at)), '') AS raw_published_at,
        TRY_CAST(SWITCHOFFSET(TRY_CAST(NULLIF(LTRIM(RTRIM(reaction_date)), '') AS DATETIMEOFFSET), '+00:00') AS DATETIME) AS reaction_date,
        NULLIF(LTRIM(RTRIM(reaction_date)), '') AS raw_reaction_date
    FROM news_tickers_latest
    WHERE rn = 1
),
news_tickers_flagged AS (
    SELECT
        article_id, ticker, n_symbols_total, n_project_tickers, published_at, reaction_date,
        CASE WHEN
            article_id IS NULL OR ticker IS NULL OR n_symbols_total IS NULL OR n_project_tickers IS NULL OR published_at IS NULL OR reaction_date IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (article_id IS NOT NULL AND TRY_CAST(article_id AS INT) IS NULL)
        OR (ticker IS NOT NULL AND LEN(ticker) > 10)
        OR (n_symbols_total IS NOT NULL AND TRY_CAST(n_symbols_total AS INT) IS NULL)
        OR (n_project_tickers IS NOT NULL AND TRY_CAST(n_project_tickers AS INT) IS NULL)
        OR (raw_published_at IS NOT NULL AND published_at IS NULL)
        OR (raw_reaction_date IS NOT NULL AND reaction_date IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            n_symbols_total < 0 OR n_project_tickers < 0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM news_tickers_cleaned
)MERGE silver.news_tickers AS tgt
USING news_tickers_flagged AS src
    ON tgt.article_id = src.article_id AND tgt.ticker = src.ticker
WHEN MATCHED THEN
    UPDATE SET
        tgt.n_symbols_total = src.n_symbols_total,
        tgt.n_project_tickers = src.n_project_tickers,
        tgt.published_at = src.published_at,
        tgt.reaction_date = src.reaction_date,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (article_id, ticker, n_symbols_total, n_project_tickers, published_at, reaction_date, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.article_id, src.ticker, src.n_symbols_total, src.n_project_tickers, src.published_at, src.reaction_date, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_news_tickers, updated_at = SYSDATETIME() WHERE table_name = 'silver.news_tickers';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.news_tickers', @max_news_tickers);


-- one-time fix: if silver.events still has the old text type for after_close, drop it (it is rebuilt from bronze below)
IF OBJECT_ID('silver.events', 'U') IS NOT NULL
   AND ISNULL((SELECT TYPE_NAME(c.user_type_id) FROM sys.columns AS c
               WHERE c.object_id = OBJECT_ID('silver.events') AND c.name = 'after_close'), 'none') <> 'bit'
    DROP TABLE silver.events;

IF OBJECT_ID('silver.events', 'U') IS NULL
CREATE TABLE silver.events (
    event_id INT ,
    ticker NVARCHAR(10) NOT NULL,
    event_type NVARCHAR(25) NOT NULL,
    event_date DATE NOT NULL,
    reaction_date DATE NOT NULL,
    after_close BIT,
    eps_estimate DECIMAL(18,4),
    eps_actual DECIMAL(18,4),
    surprise_pct DECIMAL(18,4),
    items NVARCHAR(100),
    items_description NVARCHAR(Max),
    accession_number NVARCHAR(255),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_events PRIMARY KEY (event_id)
);

DECLARE @last_events BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.events) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.events'), 0) END,
        @max_events BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.events);
WITH events_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(event_id)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.events
    WHERE bronze_id > @last_events AND bronze_id <= @max_events
      AND NULLIF(LTRIM(RTRIM(event_id)), '') IS NOT NULL
),
events_cleaned AS (
    SELECT
        TRY_CAST(NULLIF(LTRIM(RTRIM(event_id)), '') AS INT) AS event_id,
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        event_type,
        TRY_CAST(NULLIF(LTRIM(RTRIM(event_date)), '') AS DATE) AS event_date,
        TRY_CAST(NULLIF(LTRIM(RTRIM(reaction_date)), '') AS DATE) AS reaction_date,
        CASE WHEN UPPER(LTRIM(RTRIM(after_close))) IN ('1', 'TRUE', 'YES', 'Y') THEN CAST(1 AS BIT)
             WHEN UPPER(LTRIM(RTRIM(after_close))) IN ('0', 'FALSE', 'NO', 'N') THEN CAST(0 AS BIT)
        END AS after_close,
        NULLIF(LTRIM(RTRIM(after_close)), '') AS raw_after_close,
        -- eps_estimate, eps_actual, surprise_pct, items are all DECIMAL(18,4) but can be empty or invalid, so we use TRY_CAST to convert and NULLIF to turn '' into NULL
        -- items_description and accession_number are NVARCHAR(MAX) and can be empty or invalid, so we just trim them and keep them as-is
        TRY_CAST(NULLIF(LTRIM(RTRIM(eps_estimate)), '') AS DECIMAL(18,4)) AS eps_estimate,
        TRY_CAST(NULLIF(LTRIM(RTRIM(eps_actual)), '') AS DECIMAL(18,4)) AS eps_actual,
        TRY_CAST(NULLIF(LTRIM(RTRIM(surprise_pct)), '') AS DECIMAL(18,4)) AS surprise_pct,
        LEFT(NULLIF(LTRIM(RTRIM(items)), ''), 100) AS items,
        LTRIM(RTRIM(items_description)) AS items_description,
        LTRIM(RTRIM(accession_number)) AS accession_number
    FROM events_latest
    WHERE rn = 1
),
events_flagged AS (
    SELECT
        event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number,
        CASE WHEN
            event_id IS NULL OR ticker IS NULL OR event_type IS NULL OR event_date IS NULL OR reaction_date IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (event_id IS NOT NULL AND TRY_CAST(event_id AS INT) IS NULL)
        OR (ticker IS NOT NULL AND LEN(ticker) > 10)
        OR (event_type IS NOT NULL AND LEN(event_type) > 25)
        OR (event_date IS NOT NULL AND TRY_CAST(event_date AS DATE) IS NULL)
        OR (reaction_date IS NOT NULL AND TRY_CAST(reaction_date AS DATE) IS NULL)
        OR (raw_after_close IS NOT NULL AND after_close IS NULL)
        OR (eps_estimate IS NOT NULL AND TRY_CAST(eps_estimate AS DECIMAL(18,4)) IS NULL)
        OR (eps_actual IS NOT NULL AND TRY_CAST(eps_actual AS DECIMAL(18,4)) IS NULL)
        OR (surprise_pct IS NOT NULL AND TRY_CAST(surprise_pct AS DECIMAL(18,4)) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            eps_estimate < -1000.0 OR eps_estimate > 1000.0
        OR eps_actual < -1000.0 OR eps_actual > 1000.0
        OR surprise_pct < -100.0 OR surprise_pct > 100.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM events_cleaned
)
MERGE silver.events AS tgt
USING events_flagged AS src
ON tgt.event_id = src.event_id
WHEN MATCHED THEN
    UPDATE SET
        ticker = src.ticker,
        event_type = src.event_type,
        event_date = src.event_date,
        reaction_date = src.reaction_date,
        after_close = src.after_close,
        eps_estimate = src.eps_estimate,
        eps_actual = src.eps_actual,
        surprise_pct = src.surprise_pct,
        items = src.items,
        items_description = src.items_description,
        accession_number = src.accession_number,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (event_id, ticker, event_type, event_date, reaction_date, after_close, eps_estimate, eps_actual, surprise_pct, items, items_description, accession_number, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.event_id, src.ticker, src.event_type, src.event_date, src.reaction_date, src.after_close, src.eps_estimate, src.eps_actual, src.surprise_pct, src.items, src.items_description, src.accession_number, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_events, updated_at = SYSDATETIME() WHERE table_name = 'silver.events';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.events', @max_events);

SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.events;
GO
IF OBJECT_ID('silver.fundamentals', 'U') IS NULL
CREATE TABLE silver.fundamentals (
    ticker NVARCHAR(10) NOT NULL,
    period_end DATE NOT NULL,
    filing_date DATE NOT NULL,
    revenue DECIMAL(18,4),
    net_income DECIMAL(18,4),
    eps_diluted DECIMAL(18,4),
    total_assets DECIMAL(18,4),
    equity DECIMAL(18,4),
    profit_margin DECIMAL(18,4),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_fundamentals PRIMARY KEY (ticker, period_end)
);

DECLARE @last_fundamentals BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.fundamentals) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.fundamentals'), 0) END,
        @max_fundamentals BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.fundamentals);
WITH fund_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(ticker))), (LTRIM(RTRIM(period_end)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.fundamentals
    WHERE bronze_id > @last_fundamentals AND bronze_id <= @max_fundamentals
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM(period_end)), '') IS NOT NULL
),
fund_cleaned AS (
    SELECT
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        TRY_CAST(NULLIF(LTRIM(RTRIM(period_end)), '') AS DATE) AS period_end,
        TRY_CAST(NULLIF(LTRIM(RTRIM(filing_date)), '') AS DATE) AS filing_date,
        TRY_CAST(NULLIF(LTRIM(RTRIM(revenue)), '') AS DECIMAL(18,4)) AS revenue,
        TRY_CAST(NULLIF(LTRIM(RTRIM(net_income)), '') AS DECIMAL(18,4)) AS net_income,
        TRY_CAST(NULLIF(LTRIM(RTRIM(eps_diluted)), '') AS DECIMAL(18,4)) AS eps_diluted,
        TRY_CAST(NULLIF(LTRIM(RTRIM(total_assets)), '') AS DECIMAL(18,4)) AS total_assets,
        TRY_CAST(NULLIF(LTRIM(RTRIM(equity)), '') AS DECIMAL(18,4)) AS equity,
        TRY_CAST(NULLIF(LTRIM(RTRIM(profit_margin)), '') AS DECIMAL(18,4)) AS profit_margin
    FROM fund_latest
    WHERE rn = 1
),
fund_flagged AS (
    SELECT
        ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin,
        CASE WHEN
            ticker IS NULL OR period_end IS NULL OR filing_date IS NULL OR revenue IS NULL OR net_income IS NULL OR eps_diluted IS NULL OR total_assets IS NULL OR equity IS NULL OR profit_margin IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (ticker IS NOT NULL AND LEN(ticker) > 255)
        OR (period_end IS NOT NULL AND LEN(period_end) > 255)
        OR (filing_date IS NOT NULL AND LEN(filing_date) > 255)
        OR (revenue IS NOT NULL AND LEN(revenue) > 255)
        OR (net_income IS NOT NULL AND LEN(net_income) > 255)
        OR (eps_diluted IS NOT NULL AND LEN(eps_diluted) > 255)
        OR (total_assets IS NOT NULL AND LEN(total_assets) > 255)
        OR (equity IS NOT NULL AND LEN(equity) > 255)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            profit_margin < -1.0 OR profit_margin > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM fund_cleaned
)
MERGE silver.fundamentals AS tgt
USING fund_flagged AS src
    ON tgt.ticker = src.ticker AND tgt.period_end = src.period_end
WHEN MATCHED THEN
    UPDATE SET
        tgt.filing_date = src.filing_date,
        tgt.revenue = src.revenue,
        tgt.net_income = src.net_income,
        tgt.eps_diluted = src.eps_diluted,
        tgt.total_assets = src.total_assets,
        tgt.equity = src.equity,
        tgt.profit_margin = src.profit_margin,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (ticker, period_end, filing_date, revenue, net_income, eps_diluted, total_assets, equity, profit_margin, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.ticker, src.period_end, src.filing_date, src.revenue, src.net_income, src.eps_diluted, src.total_assets, src.equity, src.profit_margin, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_fundamentals, updated_at = SYSDATETIME() WHERE table_name = 'silver.fundamentals';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.fundamentals', @max_fundamentals);

SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.fundamentals;
GO

IF OBJECT_ID('silver.market_features', 'U') IS NULL
CREATE TABLE silver.market_features (

    ticker           NVARCHAR(10)    NOT NULL,
    [date]           DATE           NOT NULL,
    [open]           DECIMAL(18,4)  NOT NULL,
    high             DECIMAL(18,4)  NOT NULL,
    low              DECIMAL(18,4)  NOT NULL,
    [close]          DECIMAL(18,4)  NOT NULL,
    volume           BIGINT         NOT NULL,
    [return]         DECIMAL(18,6)  NULL, 
    cumulative_return  DECIMAL(18,6)  NULL,
    ma20              DECIMAL(18,4)  NULL,
    ma50              DECIMAL(18,4)  NULL,
    ma200             DECIMAL(18,4)  NULL,
    rolling_volatility DECIMAL(18,6)  NULL,
    volume_change DECIMAL(18,6)  NULL,
    volume_ma20 DECIMAL(18,4)  NULL,
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_market_features PRIMARY KEY (ticker, [date])
);

DECLARE @last_market_features BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.market_features) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.market_features'), 0) END,
        @max_market_features BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.market_features);
WITH features_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(ticker))), (LTRIM(RTRIM([date])))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.market_features
    WHERE bronze_id > @last_market_features AND bronze_id <= @max_market_features
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM([date])), '') IS NOT NULL
),
features_cleaned AS (
    SELECT
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
        TRY_CAST(NULLIF(LTRIM(RTRIM([open])), '') AS DECIMAL(18,4)) AS [open],
        TRY_CAST(NULLIF(LTRIM(RTRIM(high)), '') AS DECIMAL(18,4)) AS high,
        TRY_CAST(NULLIF(LTRIM(RTRIM(low)), '') AS DECIMAL(18,4)) AS low,
        TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,4)) AS [close],
        TRY_CAST(NULLIF(LTRIM(RTRIM(volume)), '') AS BIGINT) AS volume,
        TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS DECIMAL(18,6)) AS [return],
        TRY_CAST(NULLIF(LTRIM(RTRIM(cumulative_return)), '') AS DECIMAL(18,6)) AS cumulative_return,
        TRY_CAST(NULLIF(LTRIM(RTRIM(ma20)), '') AS DECIMAL(18,4)) AS ma20,
        TRY_CAST(NULLIF(LTRIM(RTRIM(ma50)), '') AS DECIMAL(18,4)) AS ma50,
        TRY_CAST(NULLIF(LTRIM(RTRIM(ma200)), '') AS DECIMAL(18,4)) AS ma200,
        TRY_CAST(NULLIF(LTRIM(RTRIM(rolling_volatility)), '') AS DECIMAL(18,6)) AS rolling_volatility,
        TRY_CAST(NULLIF(LTRIM(RTRIM(volume_change)), '') AS DECIMAL(18,6)) AS volume_change,
        TRY_CAST(NULLIF(LTRIM(RTRIM(volume_ma20)), '') AS DECIMAL(18,4)) AS volume_ma20
    FROM features_latest
    WHERE rn = 1
),
features_flagged AS (
    SELECT
        ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20,
        CASE WHEN
            ticker IS NULL OR [date] IS NULL OR [open] IS NULL OR high IS NULL OR low IS NULL OR [close] IS NULL OR volume IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (ticker IS NOT NULL AND LEN(ticker) > 10)
        OR ([date] IS NOT NULL AND LEN(TRY_CAST([date] AS DATE)) > 255)
        OR ([open] IS NOT NULL AND TRY_CAST([open] AS DECIMAL(18,4)) IS NULL)
        OR (high IS NOT NULL AND TRY_CAST(high AS DECIMAL(18,4)) IS NULL)
        OR (low IS NOT NULL AND TRY_CAST(low AS DECIMAL(18,4)) IS NULL)
        OR ([close] IS NOT NULL AND TRY_CAST([close] AS DECIMAL(18,4)) IS NULL)
        OR (volume IS NOT NULL AND TRY_CAST(volume AS BIGINT) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            [return] < -1.0 OR [return] > 1.0
        OR cumulative_return < -1.0 OR cumulative_return > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM features_cleaned
)
MERGE silver.market_features AS tgt
USING features_flagged AS src
ON tgt.ticker = src.ticker AND tgt.[date] = src.[date]
WHEN MATCHED THEN
    UPDATE SET
        [open] = src.[open],
        high = src.high,
        low = src.low,
        [close] = src.[close],
        volume = src.volume,
        [return] = src.[return],
        cumulative_return = src.cumulative_return,
        ma20 = src.ma20,
        ma50 = src.ma50,
        ma200 = src.ma200,
        rolling_volatility = src.rolling_volatility,
        volume_change = src.volume_change,
        volume_ma20 = src.volume_ma20,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (
        ticker, [date], [open], high, low, [close], volume, [return], cumulative_return, ma20, ma50, ma200, rolling_volatility, volume_change, volume_ma20, has_missing_value, has_invalid_value, has_outlier_value
    ) VALUES (
        src.ticker, src.[date], src.[open], src.high, src.low, src.[close], src.volume, src.[return], src.cumulative_return, src.ma20, src.ma50, src.ma200, src.rolling_volatility,	src.volume_change, src.volume_ma20, src.has_missing_value, src.has_invalid_value, src.has_outlier_value
    );
UPDATE etl.watermark SET last_bronze_id = @max_market_features, updated_at = SYSDATETIME() WHERE table_name = 'silver.market_features';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.market_features', @max_market_features);

    SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.market_features;
GO

IF OBJECT_ID('silver.risk_metrics', 'U') IS NULL
CREATE TABLE silver.risk_metrics (
    ticker NVARCHAR(10) NOT NULL,
    daily_volatility DECIMAL(18,8),
    annualized_volatility DECIMAL(18,8),
    beta DECIMAL(18,8),
    max_drawdown DECIMAL(18,8),
    sharpe_ratio DECIMAL(18,8),
    var_95_hist DECIMAL(18,8),
    var_95_param DECIMAL(18,8),
    var_99_hist DECIMAL(18,8),
    var_99_param DECIMAL(18,8),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_risk_metrics PRIMARY KEY (ticker)
);
GO

-- a risk_metrics table created before beta existed gets the column here
IF COL_LENGTH('silver.risk_metrics', 'beta') IS NULL
    ALTER TABLE silver.risk_metrics ADD beta DECIMAL(18,8);
GO

DECLARE @last_risk_metrics BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.risk_metrics) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.risk_metrics'), 0) END,
        @max_risk_metrics BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.risk_metrics);
WITH risk_metrics_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(ticker)))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.risk_metrics
    WHERE bronze_id > @last_risk_metrics AND bronze_id <= @max_risk_metrics
      AND NULLIF(LTRIM(RTRIM(ticker)), '') IS NOT NULL
),
risk_metrics_cleaned AS (
    SELECT
        UPPER(LTRIM(RTRIM(ticker))) AS ticker,
        TRY_CAST(NULLIF(LTRIM(RTRIM(daily_volatility)), '') AS DECIMAL(18,8)) AS daily_volatility,
        TRY_CAST(NULLIF(LTRIM(RTRIM(annualized_volatility)), '') AS DECIMAL(18,8)) AS annualized_volatility,
        TRY_CAST(NULLIF(LTRIM(RTRIM(beta)), '') AS DECIMAL(18,8)) AS beta,
        TRY_CAST(NULLIF(LTRIM(RTRIM(max_drawdown)), '') AS DECIMAL(18,8)) AS max_drawdown,
        TRY_CAST(NULLIF(LTRIM(RTRIM(sharpe_ratio)), '') AS DECIMAL(18,8)) AS sharpe_ratio,
        TRY_CAST(NULLIF(LTRIM(RTRIM(var_95_hist)), '') AS DECIMAL(18,8)) AS var_95_hist,
        TRY_CAST(NULLIF(LTRIM(RTRIM(var_95_param)), '') AS DECIMAL(18,8)) AS var_95_param,
        TRY_CAST(NULLIF(LTRIM(RTRIM(var_99_hist)), '') AS DECIMAL(18,8)) AS var_99_hist,
        TRY_CAST(NULLIF(LTRIM(RTRIM(var_99_param)), '') AS DECIMAL(18,8)) AS var_99_param
    FROM risk_metrics_latest
    WHERE rn = 1
),
risk_metrics_flagged AS (
    SELECT
        ticker, daily_volatility, annualized_volatility, beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param,
        CASE WHEN
            ticker IS NULL OR daily_volatility IS NULL OR annualized_volatility IS NULL OR max_drawdown IS NULL OR sharpe_ratio IS NULL OR var_95_hist IS NULL OR var_95_param IS NULL OR var_99_hist IS NULL OR var_99_param IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (ticker IS NOT NULL AND LEN(ticker) > 10)
        OR (daily_volatility IS NOT NULL AND TRY_CAST(daily_volatility AS DECIMAL(18,8)) IS NULL)
        OR (annualized_volatility IS NOT NULL AND TRY_CAST(annualized_volatility AS DECIMAL(18,8)) IS NULL)
        OR (max_drawdown IS NOT NULL AND TRY_CAST(max_drawdown AS DECIMAL(18,8)) IS NULL)
        OR (sharpe_ratio IS NOT NULL AND TRY_CAST(sharpe_ratio AS DECIMAL(18,8)) IS NULL)
        OR (var_95_hist IS NOT NULL AND TRY_CAST(var_95_hist AS DECIMAL(18,8)) IS NULL)
        OR (var_95_param IS NOT NULL AND TRY_CAST(var_95_param AS DECIMAL(18,8)) IS NULL)
        OR (var_99_hist IS NOT NULL AND TRY_CAST(var_99_hist AS DECIMAL(18,8)) IS NULL)
        OR (var_99_param IS NOT NULL AND TRY_CAST(var_99_param AS DECIMAL(18,8)) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            daily_volatility < 0 OR daily_volatility > 1
        OR annualized_volatility < 0 OR annualized_volatility > 1
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM risk_metrics_cleaned
)
MERGE silver.risk_metrics AS tgt
USING risk_metrics_flagged AS src
ON tgt.ticker = src.ticker
WHEN MATCHED THEN
    UPDATE SET
        daily_volatility = src.daily_volatility,
        annualized_volatility = src.annualized_volatility,
        beta = src.beta,
        max_drawdown = src.max_drawdown,
        sharpe_ratio = src.sharpe_ratio,
        var_95_hist = src.var_95_hist,
        var_95_param = src.var_95_param,
        var_99_hist = src.var_99_hist,
        var_99_param = src.var_99_param,
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (ticker, daily_volatility, annualized_volatility, beta, max_drawdown, sharpe_ratio, var_95_hist, var_95_param, var_99_hist, var_99_param, has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.ticker, src.daily_volatility, src.annualized_volatility, src.beta, src.max_drawdown, src.sharpe_ratio, src.var_95_hist, src.var_95_param, src.var_99_hist, src.var_99_param, src.has_missing_value, src.has_invalid_value, src.has_outlier_value);
UPDATE etl.watermark SET last_bronze_id = @max_risk_metrics, updated_at = SYSDATETIME() WHERE table_name = 'silver.risk_metrics';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.risk_metrics', @max_risk_metrics);

SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.risk_metrics;
GO

IF OBJECT_ID('silver.benchmark_prices', 'U') IS NULL
CREATE TABLE silver.benchmark_prices (
    symbol NVARCHAR(10) NOT NULL,
    [date] DATE NOT NULL,
    [close] DECIMAL(18,6),
    [return] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_benchmark_prices PRIMARY KEY (symbol, [date])
);

DECLARE @last_benchmark_prices BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.benchmark_prices) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.benchmark_prices'), 0) END,
        @max_benchmark_prices BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.benchmark_prices);
WITH benchmark_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY (LTRIM(RTRIM(symbol))), (LTRIM(RTRIM([date])))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.benchmark_prices
    WHERE bronze_id > @last_benchmark_prices AND bronze_id <= @max_benchmark_prices
      AND NULLIF(LTRIM(RTRIM(symbol)), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM([date])), '') IS NOT NULL
),
BENCHMARK_cleaned AS (
    SELECT
        UPPER(LTRIM(RTRIM(symbol))) AS symbol,
        TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE) AS [date],
        TRY_CAST(NULLIF(LTRIM(RTRIM([close])), '') AS DECIMAL(18,6)) AS [close],
        TRY_CAST(NULLIF(LTRIM(RTRIM([return])), '') AS DECIMAL(18,6)) AS [return]
    FROM benchmark_latest
    WHERE rn = 1
),
benchmark_flagged AS (
    SELECT
        symbol, [date], [close], [return],
        CASE WHEN
            symbol IS NULL OR [date] IS NULL OR [close] IS NULL OR [return] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN
            (symbol IS NOT NULL AND LEN(symbol) > 10)
        OR ([date] IS NOT NULL AND LEN(TRY_CAST([date] AS DATE)) > 255)
        OR ([close] IS NOT NULL AND TRY_CAST([close] AS DECIMAL(18,6)) IS NULL)
        OR ([return] IS NOT NULL AND TRY_CAST([return] AS DECIMAL(18,6)) IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN
            [return] < -1.0 OR [return] > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM BENCHMARK_cleaned
)
MERGE silver.benchmark_prices AS tgt
USING benchmark_flagged AS src
    ON tgt.symbol = src.symbol AND tgt.[date] = src.[date]
WHEN MATCHED THEN
    UPDATE SET
        [close] = src.[close],
        [return] = src.[return],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT (symbol, [date], [close], [return], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.symbol, src.[date], src.[close], src.[return], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;
UPDATE etl.watermark SET last_bronze_id = @max_benchmark_prices, updated_at = SYSDATETIME() WHERE table_name = 'silver.benchmark_prices';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.benchmark_prices', @max_benchmark_prices);
GO


SELECT
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.benchmark_prices;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'etl')
    EXEC('CREATE SCHEMA etl');
GO

IF OBJECT_ID('etl.watermark', 'U') IS NULL
CREATE TABLE etl.watermark (
    table_name      NVARCHAR(128) NOT NULL,
    last_bronze_id  BIGINT        NOT NULL,
    updated_at      DATETIME2     NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_etl_watermark PRIMARY KEY (table_name)
);
GO

-- =====================================================================
-- Silver layer: the new and changed tables
--   changed: silver.monthly_risk (now one row per ticker and month_end)
--   new:     event_study, risk_daily, correlation_pairs, portfolio_daily, portfolio_metrics, portfolio_weights
-- Same pattern as the other silver tables: bronze -> latest copy of each key -> cleaned (with raw copies) -> flagged -> MERGE.
-- Rows with problems are KEPT and marked by has_missing_value, has_invalid_value, has_outlier_value.
-- If you already have a monthly_risk section in Silver.sql, delete it: this file replaces it.
-- Run with:  python run_sql.py Silver_new_tables.sql --keep-going
-- =====================================================================

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'silver')
    EXEC('CREATE SCHEMA silver');
GO

-- Preflight: does every bronze table exist, and does it have bronze_id?
SELECT e.table_name AS bronze_table,
       CASE WHEN OBJECT_ID('bronze.' + e.table_name, 'U') IS NULL THEN 'MISSING' ELSE 'ok' END AS table_status,
       CASE WHEN COL_LENGTH('bronze.' + e.table_name, 'bronze_id') IS NULL THEN 'no bronze_id' ELSE 'ok' END AS id_column
FROM (VALUES ('monthly_risk'),('event_study'),('risk_daily'),('correlation_pairs'),
             ('portfolio_daily'),('portfolio_metrics'),('portfolio_weights')) AS e(table_name);
GO

-- =====================  silver.monthly_risk  (from bronze.monthly_risk)  =====================
-- one-time fix: the old silver.monthly_risk had other columns (date, volatility_30d). Drop it so it is rebuilt with month_end
IF OBJECT_ID('silver.monthly_risk', 'U') IS NOT NULL AND COL_LENGTH('silver.monthly_risk', 'month_end') IS NULL
    DROP TABLE silver.monthly_risk;

IF OBJECT_ID('silver.monthly_risk', 'U') IS NULL
CREATE TABLE silver.monthly_risk (
    [ticker] NVARCHAR(10) NOT NULL,
    [month_end] DATE NOT NULL,
    [monthly_return] DECIMAL(18,6),
    [vol_20d_ann] DECIMAL(18,6),
    [drawdown_eom] DECIMAL(18,6),
    [max_drawdown_in_month] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_monthly_risk PRIMARY KEY ([ticker], [month_end])
);
GO

DECLARE @last_monthly_risk BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.monthly_risk) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.monthly_risk'), 0) END,
        @max_monthly_risk BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.monthly_risk);
WITH mrisk_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.monthly_risk
    WHERE bronze_id > @last_monthly_risk AND bronze_id <= @max_monthly_risk
      AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
      AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
),
mrisk_cleaned AS (
    SELECT
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
        NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
        COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([month_end])), '') AS DATETIMEOFFSET) AS DATE)) AS [month_end],
        NULLIF(LTRIM(RTRIM([month_end])), '') AS [raw_month_end],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([monthly_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [monthly_return],
        NULLIF(LTRIM(RTRIM([monthly_return])), '') AS [raw_monthly_return],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_20d_ann],
        NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS [raw_vol_20d_ann],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown_eom])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown_eom],
        NULLIF(LTRIM(RTRIM([drawdown_eom])), '') AS [raw_drawdown_eom],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([max_drawdown_in_month])), '') AS FLOAT) AS DECIMAL(18,6)) AS [max_drawdown_in_month],
        NULLIF(LTRIM(RTRIM([max_drawdown_in_month])), '') AS [raw_max_drawdown_in_month]
    FROM mrisk_latest
    WHERE rn = 1
),
mrisk_flagged AS (
    SELECT
        [ticker], [month_end], [monthly_return], [vol_20d_ann], [drawdown_eom], [max_drawdown_in_month],
        CASE WHEN [raw_monthly_return] IS NULL
            OR [raw_vol_20d_ann] IS NULL
            OR [raw_drawdown_eom] IS NULL
            OR [raw_max_drawdown_in_month] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN LEN([raw_ticker]) > 10
            OR ([raw_month_end] IS NOT NULL AND [month_end] IS NULL)
            OR ([raw_monthly_return] IS NOT NULL AND [monthly_return] IS NULL)
            OR ([raw_vol_20d_ann] IS NOT NULL AND [vol_20d_ann] IS NULL)
            OR ([raw_drawdown_eom] IS NOT NULL AND [drawdown_eom] IS NULL)
            OR ([raw_max_drawdown_in_month] IS NOT NULL AND [max_drawdown_in_month] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [monthly_return] < -1.0 OR [monthly_return] > 1.0 OR [vol_20d_ann] < 0 OR [vol_20d_ann] > 1 OR [drawdown_eom] < -1.0 OR [drawdown_eom] > 0 OR [max_drawdown_in_month] < -1.0 OR [max_drawdown_in_month] > 0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM mrisk_cleaned
)
MERGE silver.monthly_risk AS tgt
USING mrisk_flagged AS src
    ON tgt.[ticker] = src.[ticker] AND tgt.[month_end] = src.[month_end]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[monthly_return] = src.[monthly_return],
        tgt.[vol_20d_ann] = src.[vol_20d_ann],
        tgt.[drawdown_eom] = src.[drawdown_eom],
        tgt.[max_drawdown_in_month] = src.[max_drawdown_in_month],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([ticker], [month_end], [monthly_return], [vol_20d_ann], [drawdown_eom], [max_drawdown_in_month], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[ticker], src.[month_end], src.[monthly_return], src.[vol_20d_ann], src.[drawdown_eom], src.[max_drawdown_in_month], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_monthly_risk, updated_at = SYSDATETIME() WHERE table_name = 'silver.monthly_risk';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.monthly_risk', @max_monthly_risk);
GO

SELECT
    'monthly_risk' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.monthly_risk
GO

-- =====================  silver.event_study  (from bronze.event_study)  =====================
IF OBJECT_ID('silver.event_study', 'U') IS NULL
CREATE TABLE silver.event_study (
    [event_id] INT NOT NULL,
    [ticker] NVARCHAR(10),
    [event_type] NVARCHAR(25),
    [reaction_date] DATE,
    [ret_m1] DECIMAL(18,6),
    [ret_d0] DECIMAL(18,6),
    [ret_p1] DECIMAL(18,6),
    [ret_p2] DECIMAL(18,6),
    [volume_ratio_d0] DECIMAL(18,6),
    [surprise_pct] DECIMAL(18,6),
    [abn_d0] DECIMAL(18,6),
    [car_m1_p1] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_event_study PRIMARY KEY ([event_id])
);
GO

DECLARE @last_event_study BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.event_study) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.event_study'), 0) END,
        @max_event_study BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.event_study);
WITH es_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT)
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.event_study
    WHERE bronze_id > @last_event_study AND bronze_id <= @max_event_study
      AND TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT) IS NOT NULL
),
es_cleaned AS (
    SELECT
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([event_id])), '') AS FLOAT) AS INT) AS [event_id],
        NULLIF(LTRIM(RTRIM([event_id])), '') AS [raw_event_id],
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
        NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
        LEFT(NULLIF(LTRIM(RTRIM([event_type])), ''), 25) AS [event_type],
        NULLIF(LTRIM(RTRIM([event_type])), '') AS [raw_event_type],
        COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([reaction_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([reaction_date])), '') AS DATETIMEOFFSET) AS DATE)) AS [reaction_date],
        NULLIF(LTRIM(RTRIM([reaction_date])), '') AS [raw_reaction_date],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_m1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_m1],
        NULLIF(LTRIM(RTRIM([ret_m1])), '') AS [raw_ret_m1],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_d0],
        NULLIF(LTRIM(RTRIM([ret_d0])), '') AS [raw_ret_d0],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_p1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_p1],
        NULLIF(LTRIM(RTRIM([ret_p1])), '') AS [raw_ret_p1],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ret_p2])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ret_p2],
        NULLIF(LTRIM(RTRIM([ret_p2])), '') AS [raw_ret_p2],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([volume_ratio_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [volume_ratio_d0],
        NULLIF(LTRIM(RTRIM([volume_ratio_d0])), '') AS [raw_volume_ratio_d0],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([surprise_pct])), '') AS FLOAT) AS DECIMAL(18,6)) AS [surprise_pct],
        NULLIF(LTRIM(RTRIM([surprise_pct])), '') AS [raw_surprise_pct],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([abn_d0])), '') AS FLOAT) AS DECIMAL(18,6)) AS [abn_d0],
        NULLIF(LTRIM(RTRIM([abn_d0])), '') AS [raw_abn_d0],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([car_m1_p1])), '') AS FLOAT) AS DECIMAL(18,6)) AS [car_m1_p1],
        NULLIF(LTRIM(RTRIM([car_m1_p1])), '') AS [raw_car_m1_p1]
    FROM es_latest
    WHERE rn = 1
),
es_flagged AS (
    SELECT
        [event_id], [ticker], [event_type], [reaction_date], [ret_m1], [ret_d0], [ret_p1], [ret_p2], [volume_ratio_d0], [surprise_pct], [abn_d0], [car_m1_p1],
        CASE WHEN [ticker] IS NULL
            OR [event_type] IS NULL
            OR [raw_reaction_date] IS NULL
            OR [raw_ret_m1] IS NULL
            OR [raw_ret_d0] IS NULL
            OR [raw_ret_p1] IS NULL
            OR [raw_ret_p2] IS NULL
            OR [raw_volume_ratio_d0] IS NULL
            OR [raw_abn_d0] IS NULL
            OR [raw_car_m1_p1] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN ([raw_event_id] IS NOT NULL AND [event_id] IS NULL)
            OR LEN([raw_ticker]) > 10
            OR LEN([raw_event_type]) > 25
            OR ([raw_reaction_date] IS NOT NULL AND [reaction_date] IS NULL)
            OR ([raw_ret_m1] IS NOT NULL AND [ret_m1] IS NULL)
            OR ([raw_ret_d0] IS NOT NULL AND [ret_d0] IS NULL)
            OR ([raw_ret_p1] IS NOT NULL AND [ret_p1] IS NULL)
            OR ([raw_ret_p2] IS NOT NULL AND [ret_p2] IS NULL)
            OR ([raw_volume_ratio_d0] IS NOT NULL AND [volume_ratio_d0] IS NULL)
            OR ([raw_surprise_pct] IS NOT NULL AND [surprise_pct] IS NULL)
            OR ([raw_abn_d0] IS NOT NULL AND [abn_d0] IS NULL)
            OR ([raw_car_m1_p1] IS NOT NULL AND [car_m1_p1] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [ret_m1] < -1.0 OR [ret_m1] > 1.0 OR [ret_d0] < -1.0 OR [ret_d0] > 1.0 OR [ret_p1] < -1.0 OR [ret_p1] > 1.0 OR [ret_p2] < -1.0 OR [ret_p2] > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM es_cleaned
)
MERGE silver.event_study AS tgt
USING es_flagged AS src
    ON tgt.[event_id] = src.[event_id]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[ticker] = src.[ticker],
        tgt.[event_type] = src.[event_type],
        tgt.[reaction_date] = src.[reaction_date],
        tgt.[ret_m1] = src.[ret_m1],
        tgt.[ret_d0] = src.[ret_d0],
        tgt.[ret_p1] = src.[ret_p1],
        tgt.[ret_p2] = src.[ret_p2],
        tgt.[volume_ratio_d0] = src.[volume_ratio_d0],
        tgt.[surprise_pct] = src.[surprise_pct],
        tgt.[abn_d0] = src.[abn_d0],
        tgt.[car_m1_p1] = src.[car_m1_p1],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([event_id], [ticker], [event_type], [reaction_date], [ret_m1], [ret_d0], [ret_p1], [ret_p2], [volume_ratio_d0], [surprise_pct], [abn_d0], [car_m1_p1], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[event_id], src.[ticker], src.[event_type], src.[reaction_date], src.[ret_m1], src.[ret_d0], src.[ret_p1], src.[ret_p2], src.[volume_ratio_d0], src.[surprise_pct], src.[abn_d0], src.[car_m1_p1], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_event_study, updated_at = SYSDATETIME() WHERE table_name = 'silver.event_study';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.event_study', @max_event_study);
GO

SELECT
    'event_study' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.event_study
GO

-- =====================  silver.risk_daily  (from bronze.risk_daily)  =====================
IF OBJECT_ID('silver.risk_daily', 'U') IS NULL
CREATE TABLE silver.risk_daily (
    [ticker] NVARCHAR(10) NOT NULL,
    [date] DATE NOT NULL,
    [vol_20d_ann] DECIMAL(18,6),
    [vol_63d_ann] DECIMAL(18,6),
    [running_peak] DECIMAL(18,6),
    [drawdown] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_risk_daily PRIMARY KEY ([ticker], [date])
);
GO

DECLARE @last_risk_daily BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.risk_daily) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.risk_daily'), 0) END,
        @max_risk_daily BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.risk_daily);
WITH rd_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.risk_daily
    WHERE bronze_id > @last_risk_daily AND bronze_id <= @max_risk_daily
      AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
      AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
),
rd_cleaned AS (
    SELECT
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
        NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
        COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) AS [date],
        NULLIF(LTRIM(RTRIM([date])), '') AS [raw_date],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_20d_ann],
        NULLIF(LTRIM(RTRIM([vol_20d_ann])), '') AS [raw_vol_20d_ann],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([vol_63d_ann])), '') AS FLOAT) AS DECIMAL(18,6)) AS [vol_63d_ann],
        NULLIF(LTRIM(RTRIM([vol_63d_ann])), '') AS [raw_vol_63d_ann],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([running_peak])), '') AS FLOAT) AS DECIMAL(18,6)) AS [running_peak],
        NULLIF(LTRIM(RTRIM([running_peak])), '') AS [raw_running_peak],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown],
        NULLIF(LTRIM(RTRIM([drawdown])), '') AS [raw_drawdown]
    FROM rd_latest
    WHERE rn = 1
),
rd_flagged AS (
    SELECT
        [ticker], [date], [vol_20d_ann], [vol_63d_ann], [running_peak], [drawdown],
        CASE WHEN [raw_vol_20d_ann] IS NULL
            OR [raw_vol_63d_ann] IS NULL
            OR [raw_running_peak] IS NULL
            OR [raw_drawdown] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN LEN([raw_ticker]) > 10
            OR ([raw_date] IS NOT NULL AND [date] IS NULL)
            OR ([raw_vol_20d_ann] IS NOT NULL AND [vol_20d_ann] IS NULL)
            OR ([raw_vol_63d_ann] IS NOT NULL AND [vol_63d_ann] IS NULL)
            OR ([raw_running_peak] IS NOT NULL AND [running_peak] IS NULL)
            OR ([raw_drawdown] IS NOT NULL AND [drawdown] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [vol_20d_ann] < 0 OR [vol_20d_ann] > 1 OR [vol_63d_ann] < 0 OR [vol_63d_ann] > 1 OR [drawdown] < -1.0 OR [drawdown] > 0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM rd_cleaned
)
MERGE silver.risk_daily AS tgt
USING rd_flagged AS src
    ON tgt.[ticker] = src.[ticker] AND tgt.[date] = src.[date]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[vol_20d_ann] = src.[vol_20d_ann],
        tgt.[vol_63d_ann] = src.[vol_63d_ann],
        tgt.[running_peak] = src.[running_peak],
        tgt.[drawdown] = src.[drawdown],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([ticker], [date], [vol_20d_ann], [vol_63d_ann], [running_peak], [drawdown], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[ticker], src.[date], src.[vol_20d_ann], src.[vol_63d_ann], src.[running_peak], src.[drawdown], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_risk_daily, updated_at = SYSDATETIME() WHERE table_name = 'silver.risk_daily';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.risk_daily', @max_risk_daily);
GO

SELECT
    'risk_daily' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.risk_daily
GO

-- =====================  silver.correlation_pairs  (from bronze.correlation_pairs)  =====================
IF OBJECT_ID('silver.correlation_pairs', 'U') IS NULL
CREATE TABLE silver.correlation_pairs (
    [ticker_a] NVARCHAR(10) NOT NULL,
    [ticker_b] NVARCHAR(10) NOT NULL,
    [window_type] NVARCHAR(15) NOT NULL,
    [as_of_date] DATE NOT NULL,
    [correlation] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_correlation_pairs PRIMARY KEY ([ticker_a], [ticker_b], [window_type], [as_of_date])
);
GO

DECLARE @last_correlation_pairs BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.correlation_pairs) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.correlation_pairs'), 0) END,
        @max_correlation_pairs BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.correlation_pairs);
WITH cp_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10), LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10), LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.correlation_pairs
    WHERE bronze_id > @last_correlation_pairs AND bronze_id <= @max_correlation_pairs
      AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10) IS NOT NULL
      AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10) IS NOT NULL
      AND LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15) IS NOT NULL
      AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
),
cp_cleaned AS (
    SELECT
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_a])), '')), 10) AS [ticker_a],
        NULLIF(LTRIM(RTRIM([ticker_a])), '') AS [raw_ticker_a],
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker_b])), '')), 10) AS [ticker_b],
        NULLIF(LTRIM(RTRIM([ticker_b])), '') AS [raw_ticker_b],
        LEFT(NULLIF(LTRIM(RTRIM([window_type])), ''), 15) AS [window_type],
        NULLIF(LTRIM(RTRIM([window_type])), '') AS [raw_window_type],
        COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([as_of_date])), '') AS DATETIMEOFFSET) AS DATE)) AS [as_of_date],
        NULLIF(LTRIM(RTRIM([as_of_date])), '') AS [raw_as_of_date],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([correlation])), '') AS FLOAT) AS DECIMAL(18,6)) AS [correlation],
        NULLIF(LTRIM(RTRIM([correlation])), '') AS [raw_correlation]
    FROM cp_latest
    WHERE rn = 1
),
cp_flagged AS (
    SELECT
        [ticker_a], [ticker_b], [window_type], [as_of_date], [correlation],
        CASE WHEN [raw_correlation] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN LEN([raw_ticker_a]) > 10
            OR LEN([raw_ticker_b]) > 10
            OR LEN([raw_window_type]) > 15
            OR ([raw_as_of_date] IS NOT NULL AND [as_of_date] IS NULL)
            OR ([raw_correlation] IS NOT NULL AND [correlation] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [correlation] < -1.0 OR [correlation] > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM cp_cleaned
)
MERGE silver.correlation_pairs AS tgt
USING cp_flagged AS src
    ON tgt.[ticker_a] = src.[ticker_a] AND tgt.[ticker_b] = src.[ticker_b] AND tgt.[window_type] = src.[window_type] AND tgt.[as_of_date] = src.[as_of_date]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[correlation] = src.[correlation],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([ticker_a], [ticker_b], [window_type], [as_of_date], [correlation], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[ticker_a], src.[ticker_b], src.[window_type], src.[as_of_date], src.[correlation], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_correlation_pairs, updated_at = SYSDATETIME() WHERE table_name = 'silver.correlation_pairs';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.correlation_pairs', @max_correlation_pairs);
GO

SELECT
    'correlation_pairs' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.correlation_pairs
GO

-- =====================  silver.portfolio_daily  (from bronze.portfolio_daily)  =====================
IF OBJECT_ID('silver.portfolio_daily', 'U') IS NULL
CREATE TABLE silver.portfolio_daily (
    [portfolio_id] INT NOT NULL,
    [date] DATE NOT NULL,
    [daily_return] DECIMAL(18,6),
    [value_index] DECIMAL(18,6),
    [drawdown] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_portfolio_daily PRIMARY KEY ([portfolio_id], [date])
);
GO

DECLARE @last_portfolio_daily BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.portfolio_daily) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.portfolio_daily'), 0) END,
        @max_portfolio_daily BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.portfolio_daily);
WITH pd_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT), COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE))
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.portfolio_daily
    WHERE bronze_id > @last_portfolio_daily AND bronze_id <= @max_portfolio_daily
      AND TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
      AND COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) IS NOT NULL
),
pd_cleaned AS (
    SELECT
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
        NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
        COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATE), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([date])), '') AS DATETIMEOFFSET) AS DATE)) AS [date],
        NULLIF(LTRIM(RTRIM([date])), '') AS [raw_date],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([daily_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [daily_return],
        NULLIF(LTRIM(RTRIM([daily_return])), '') AS [raw_daily_return],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([value_index])), '') AS FLOAT) AS DECIMAL(18,6)) AS [value_index],
        NULLIF(LTRIM(RTRIM([value_index])), '') AS [raw_value_index],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [drawdown],
        NULLIF(LTRIM(RTRIM([drawdown])), '') AS [raw_drawdown]
    FROM pd_latest
    WHERE rn = 1
),
pd_flagged AS (
    SELECT
        [portfolio_id], [date], [daily_return], [value_index], [drawdown],
        CASE WHEN [raw_daily_return] IS NULL
            OR [raw_value_index] IS NULL
            OR [raw_drawdown] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
            OR ([raw_date] IS NOT NULL AND [date] IS NULL)
            OR ([raw_daily_return] IS NOT NULL AND [daily_return] IS NULL)
            OR ([raw_value_index] IS NOT NULL AND [value_index] IS NULL)
            OR ([raw_drawdown] IS NOT NULL AND [drawdown] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [daily_return] < -1.0 OR [daily_return] > 1.0 OR [value_index] < 0 OR [value_index] > 1000000 OR [drawdown] < -1.0 OR [drawdown] > 0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM pd_cleaned
)
MERGE silver.portfolio_daily AS tgt
USING pd_flagged AS src
    ON tgt.[portfolio_id] = src.[portfolio_id] AND tgt.[date] = src.[date]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[daily_return] = src.[daily_return],
        tgt.[value_index] = src.[value_index],
        tgt.[drawdown] = src.[drawdown],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([portfolio_id], [date], [daily_return], [value_index], [drawdown], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[portfolio_id], src.[date], src.[daily_return], src.[value_index], src.[drawdown], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_portfolio_daily, updated_at = SYSDATETIME() WHERE table_name = 'silver.portfolio_daily';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.portfolio_daily', @max_portfolio_daily);
GO

SELECT
    'portfolio_daily' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.portfolio_daily
GO

-- =====================  silver.portfolio_metrics  (from bronze.portfolio_metrics)  =====================
IF OBJECT_ID('silver.portfolio_metrics', 'U') IS NULL
CREATE TABLE silver.portfolio_metrics (
    [portfolio_id] INT NOT NULL,
    [portfolio_name] NVARCHAR(30),
    [ann_return] DECIMAL(18,6),
    [ann_vol] DECIMAL(18,6),
    [sharpe] DECIMAL(18,6),
    [max_drawdown] DECIMAL(18,6),
    [var_95_hist] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_portfolio_metrics PRIMARY KEY ([portfolio_id])
);
GO

DECLARE @last_portfolio_metrics BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.portfolio_metrics) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.portfolio_metrics'), 0) END,
        @max_portfolio_metrics BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.portfolio_metrics);
WITH pm_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT)
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.portfolio_metrics
    WHERE bronze_id > @last_portfolio_metrics AND bronze_id <= @max_portfolio_metrics
      AND TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
),
pm_cleaned AS (
    SELECT
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
        NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
        LEFT(NULLIF(LTRIM(RTRIM([portfolio_name])), ''), 30) AS [portfolio_name],
        NULLIF(LTRIM(RTRIM([portfolio_name])), '') AS [raw_portfolio_name],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ann_return])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ann_return],
        NULLIF(LTRIM(RTRIM([ann_return])), '') AS [raw_ann_return],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([ann_vol])), '') AS FLOAT) AS DECIMAL(18,6)) AS [ann_vol],
        NULLIF(LTRIM(RTRIM([ann_vol])), '') AS [raw_ann_vol],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([sharpe])), '') AS FLOAT) AS DECIMAL(18,6)) AS [sharpe],
        NULLIF(LTRIM(RTRIM([sharpe])), '') AS [raw_sharpe],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([max_drawdown])), '') AS FLOAT) AS DECIMAL(18,6)) AS [max_drawdown],
        NULLIF(LTRIM(RTRIM([max_drawdown])), '') AS [raw_max_drawdown],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([var_95_hist])), '') AS FLOAT) AS DECIMAL(18,6)) AS [var_95_hist],
        NULLIF(LTRIM(RTRIM([var_95_hist])), '') AS [raw_var_95_hist]
    FROM pm_latest
    WHERE rn = 1
),
pm_flagged AS (
    SELECT
        [portfolio_id], [portfolio_name], [ann_return], [ann_vol], [sharpe], [max_drawdown], [var_95_hist],
        CASE WHEN [portfolio_name] IS NULL
            OR [raw_ann_return] IS NULL
            OR [raw_ann_vol] IS NULL
            OR [raw_sharpe] IS NULL
            OR [raw_max_drawdown] IS NULL
            OR [raw_var_95_hist] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
            OR LEN([raw_portfolio_name]) > 30
            OR ([raw_ann_return] IS NOT NULL AND [ann_return] IS NULL)
            OR ([raw_ann_vol] IS NOT NULL AND [ann_vol] IS NULL)
            OR ([raw_sharpe] IS NOT NULL AND [sharpe] IS NULL)
            OR ([raw_max_drawdown] IS NOT NULL AND [max_drawdown] IS NULL)
            OR ([raw_var_95_hist] IS NOT NULL AND [var_95_hist] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [ann_return] < -1.0 OR [ann_return] > 1.0 OR [ann_vol] < 0 OR [ann_vol] > 1.0 OR [sharpe] < -10.0 OR [sharpe] > 10.0 OR [max_drawdown] < -1.0 OR [max_drawdown] > 0 OR [var_95_hist] < -1.0 OR [var_95_hist] > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM pm_cleaned
)
MERGE silver.portfolio_metrics AS tgt
USING pm_flagged AS src
    ON tgt.[portfolio_id] = src.[portfolio_id]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[portfolio_name] = src.[portfolio_name],
        tgt.[ann_return] = src.[ann_return],
        tgt.[ann_vol] = src.[ann_vol],
        tgt.[sharpe] = src.[sharpe],
        tgt.[max_drawdown] = src.[max_drawdown],
        tgt.[var_95_hist] = src.[var_95_hist],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([portfolio_id], [portfolio_name], [ann_return], [ann_vol], [sharpe], [max_drawdown], [var_95_hist], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[portfolio_id], src.[portfolio_name], src.[ann_return], src.[ann_vol], src.[sharpe], src.[max_drawdown], src.[var_95_hist], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_portfolio_metrics, updated_at = SYSDATETIME() WHERE table_name = 'silver.portfolio_metrics';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.portfolio_metrics', @max_portfolio_metrics);
GO

SELECT
    'portfolio_metrics' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.portfolio_metrics
GO

-- =====================  silver.portfolio_weights  (from bronze.portfolio_weights)  =====================
IF OBJECT_ID('silver.portfolio_weights', 'U') IS NULL
CREATE TABLE silver.portfolio_weights (
    [portfolio_id] INT NOT NULL,
    [ticker] NVARCHAR(10) NOT NULL,
    [weight] DECIMAL(18,6),
    has_missing_value BIT NOT NULL DEFAULT 0,
    has_invalid_value BIT NOT NULL DEFAULT 0,
    has_outlier_value BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_silver_portfolio_weights PRIMARY KEY ([portfolio_id], [ticker])
);
GO

DECLARE @last_portfolio_weights BIGINT = CASE WHEN NOT EXISTS (SELECT 1 FROM silver.portfolio_weights) THEN 0
                         ELSE ISNULL((SELECT last_bronze_id FROM etl.watermark WHERE table_name = 'silver.portfolio_weights'), 0) END,
        @max_portfolio_weights BIGINT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.portfolio_weights);
WITH pw_latest AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT), LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10)
            ORDER BY bronze_id DESC
        ) AS rn
    FROM bronze.portfolio_weights
    WHERE bronze_id > @last_portfolio_weights AND bronze_id <= @max_portfolio_weights
      AND TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) IS NOT NULL
      AND LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) IS NOT NULL
),
pw_cleaned AS (
    SELECT
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS FLOAT) AS INT) AS [portfolio_id],
        NULLIF(LTRIM(RTRIM([portfolio_id])), '') AS [raw_portfolio_id],
        LEFT(UPPER(NULLIF(LTRIM(RTRIM([ticker])), '')), 10) AS [ticker],
        NULLIF(LTRIM(RTRIM([ticker])), '') AS [raw_ticker],
        TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM([weight])), '') AS FLOAT) AS DECIMAL(18,6)) AS [weight],
        NULLIF(LTRIM(RTRIM([weight])), '') AS [raw_weight]
    FROM pw_latest
    WHERE rn = 1
),
pw_flagged AS (
    SELECT
        [portfolio_id], [ticker], [weight],
        CASE WHEN [raw_weight] IS NULL
        THEN 1 ELSE 0 END AS has_missing_value,
        CASE WHEN ([raw_portfolio_id] IS NOT NULL AND [portfolio_id] IS NULL)
            OR LEN([raw_ticker]) > 10
            OR ([raw_weight] IS NOT NULL AND [weight] IS NULL)
        THEN 1 ELSE 0 END AS has_invalid_value,
        CASE WHEN [weight] < 0 OR [weight] > 1.0
        THEN 1 ELSE 0 END AS has_outlier_value
    FROM pw_cleaned
)
MERGE silver.portfolio_weights AS tgt
USING pw_flagged AS src
    ON tgt.[portfolio_id] = src.[portfolio_id] AND tgt.[ticker] = src.[ticker]
WHEN MATCHED THEN
    UPDATE SET
        tgt.[weight] = src.[weight],
        tgt.has_missing_value = src.has_missing_value,
        tgt.has_invalid_value = src.has_invalid_value,
        tgt.has_outlier_value = src.has_outlier_value
WHEN NOT MATCHED THEN
    INSERT ([portfolio_id], [ticker], [weight], has_missing_value, has_invalid_value, has_outlier_value)
    VALUES (src.[portfolio_id], src.[ticker], src.[weight], src.has_missing_value, src.has_invalid_value, src.has_outlier_value)
;   -- the semicolon that ends the MERGE statement
UPDATE etl.watermark SET last_bronze_id = @max_portfolio_weights, updated_at = SYSDATETIME() WHERE table_name = 'silver.portfolio_weights';
IF @@ROWCOUNT = 0 INSERT INTO etl.watermark (table_name, last_bronze_id) VALUES ('silver.portfolio_weights', @max_portfolio_weights);
GO

SELECT
    'portfolio_weights' AS silver_table,
    COUNT(*) AS total_rows,
    SUM(CAST(has_missing_value AS INT)) AS rows_missing,
    SUM(CAST(has_invalid_value AS INT)) AS rows_invalid,
    SUM(CAST(has_outlier_value AS INT)) AS rows_outlier
FROM silver.portfolio_weights
GO

