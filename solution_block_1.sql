-- ==========================================================
-- БЛОК 1 (SQL): Анализ клиентов и транзакций (01.06.2015 - 01.06.2016)
-- База данных: spotify_db
-- ==========================================================

USE spotify_db;

-- 0. Подготовка таблицы транзакций и загрузка данных из разрешённой директории secure_file_priv
CREATE TABLE IF NOT EXISTS Transactions (
    date_new DATE,
    Id_check INT,
    ID_client INT,
    Count_products DECIMAL(10,3),
    Sum_payment DECIMAL(10,2)
);

SHOW VARIABLES LIKE 'secure_file_priv';

LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\TRANSACTIONS FINAL.csv"
INTO TABLE Transactions
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

-- При необходимости очистки пустых значений в таблице customer:
SET SQL_SAFE_UPDATES = 0;

UPDATE customer
SET Gender = NULL
WHERE TRIM(Gender) = '' AND Id_client > 0;

UPDATE customer
SET Age = NULL
WHERE TRIM(CAST(Age AS CHAR)) = '' AND Id_client > 0;

ALTER TABLE customer
MODIFY COLUMN Age INT NULL;

SET SQL_SAFE_UPDATES = 1;


-- 1. Клиенты с непрерывной историей за весь период (без пропусков месяцев)
SELECT
    ID_client,
    ROUND(AVG(Sum_payment), 2) AS avg_check,
    ROUND(SUM(Sum_payment) / (
        SELECT COUNT(DISTINCT DATE_FORMAT(date_new, '%Y-%m'))
        FROM Transactions
        WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    ), 2) AS avg_monthly_sum,
    COUNT(*) AS total_operations,
    ROUND(SUM(Sum_payment), 2) AS total_sum
FROM Transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY ID_client
HAVING COUNT(DISTINCT DATE_FORMAT(date_new, '%Y-%m')) = (
    SELECT COUNT(DISTINCT DATE_FORMAT(date_new, '%Y-%m'))
    FROM Transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
)
ORDER BY total_sum DESC;


-- 2-5. Помесячная разбивка: средний чек, операции, активные клиенты и доли от года
SELECT
    DATE_FORMAT(date_new, '%Y-%m') AS month,
    ROUND(AVG(Sum_payment), 2) AS avg_check_in_month,
    COUNT(*) AS operations_count,
    COUNT(DISTINCT ID_client) AS active_clients,
    ROUND(SUM(Sum_payment), 2) AS monthly_sum,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS ops_share_pct,
    ROUND(SUM(Sum_payment) * 100.0 / SUM(SUM(Sum_payment)) OVER (), 2) AS sum_share_pct
FROM Transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY DATE_FORMAT(date_new, '%Y-%m')
ORDER BY month;

-- Средние помесячные значения за весь период (средний чек, среднее число операций, среднее число клиентов)
SELECT
    ROUND(AVG(avg_check_in_month), 2) AS mean_monthly_avg_check,
    ROUND(AVG(operations_count), 2) AS mean_monthly_operations,
    ROUND(AVG(active_clients), 2) AS mean_monthly_clients
FROM (
    SELECT
        DATE_FORMAT(date_new, '%Y-%m') AS month,
        AVG(Sum_payment) AS avg_check_in_month,
        COUNT(*) AS operations_count,
        COUNT(DISTINCT ID_client) AS active_clients
    FROM Transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY DATE_FORMAT(date_new, '%Y-%m')
) AS m;


-- 6. Соотношение M / F / NA по месяцам и доля затрат
WITH gender_monthly AS (
    SELECT
        DATE_FORMAT(t.date_new, '%Y-%m') AS month,
        COALESCE(NULLIF(TRIM(c.Gender), ''), 'NA') AS gender,
        t.ID_client,
        t.Sum_payment
    FROM Transactions t
    LEFT JOIN customer c ON t.ID_client = c.Id_client
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
)
SELECT
    month,
    gender,
    COUNT(DISTINCT ID_client) AS clients_cnt,
    ROUND(COUNT(DISTINCT ID_client) * 100.0 / SUM(COUNT(DISTINCT ID_client)) OVER (PARTITION BY month), 2) AS clients_pct,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY month), 2) AS ops_pct,
    ROUND(SUM(Sum_payment) * 100.0 / SUM(SUM(Sum_payment)) OVER (PARTITION BY month), 2) AS spend_share_pct
FROM gender_monthly
GROUP BY month, gender
ORDER BY month, gender;


-- 7.1. Возрастные группы (шаг 10 лет + NA) за весь период
WITH age_total_base AS (
    SELECT
        CASE
            WHEN c.Age IS NULL THEN 'NA'
            ELSE CONCAT(FLOOR(c.Age / 10) * 10, '-', FLOOR(c.Age / 10) * 10 + 9)
        END AS age_group,
        t.ID_client,
        t.Sum_payment
    FROM Transactions t
    LEFT JOIN customer c ON t.ID_client = c.Id_client
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
)
SELECT
    age_group,
    COUNT(DISTINCT ID_client) AS clients_cnt,
    ROUND(SUM(Sum_payment), 2) AS total_sum,
    COUNT(*) AS total_ops,
    ROUND(SUM(Sum_payment) * 100.0 / SUM(SUM(Sum_payment)) OVER (), 2) AS sum_share_pct,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS ops_share_pct
FROM age_total_base
GROUP BY age_group
ORDER BY age_group;


-- 7.2. Возрастные группы (шаг 10 лет + NA) поквартально: средние показатели и %
WITH age_quarterly_base AS (
    SELECT
        CONCAT(YEAR(t.date_new), '-Q', QUARTER(t.date_new)) AS quarter,
        CASE
            WHEN c.Age IS NULL THEN 'NA'
            ELSE CONCAT(FLOOR(c.Age / 10) * 10, '-', FLOOR(c.Age / 10) * 10 + 9)
        END AS age_group,
        t.ID_client,
        t.Sum_payment
    FROM Transactions t
    LEFT JOIN customer c ON t.ID_client = c.Id_client
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
)
SELECT
    quarter,
    age_group,
    ROUND(AVG(Sum_payment), 2) AS avg_check,
    ROUND(COUNT(*) * 1.0 / COUNT(DISTINCT ID_client), 2) AS avg_ops_per_client,
    ROUND(SUM(Sum_payment) * 100.0 / SUM(SUM(Sum_payment)) OVER (PARTITION BY quarter), 2) AS q_sum_pct,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY quarter), 2) AS q_ops_pct
FROM age_quarterly_base
GROUP BY quarter, age_group
ORDER BY quarter, age_group;
