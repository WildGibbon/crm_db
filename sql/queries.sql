-- CRM-система отдела продаж
-- 15 аналитических запросов (покрывают все обязательные типы)

-- 1. [WHERE, ORDER BY, LIMIT] Топ-10 самых крупных открытых сделок
SELECT deal_id, title, amount, expected_close_date
FROM deals
WHERE closed_at IS NULL
  AND amount > 0
ORDER BY amount DESC
LIMIT 10;

-- 2. [INNER JOIN 3+ таблиц] Активная воронка: сделка, компания, менеджер, этап
SELECT d.deal_id, d.title, c.name AS company, m.full_name AS manager,
       s.name AS stage, d.amount
FROM deals d
INNER JOIN companies c ON c.company_id = d.company_id
INNER JOIN managers m ON m.manager_id = d.manager_id
INNER JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.is_closed = FALSE
ORDER BY s.sort_order, d.amount DESC;

-- 3. [INNER JOIN 3+ таблиц] Проданные позиции в выигранных сделках
SELECT d.deal_id, c.name AS company, p.name AS product, p.category,
       dp.quantity, dp.unit_price, (dp.quantity * dp.unit_price) AS line_total
FROM deal_products dp
INNER JOIN deals d ON d.deal_id = dp.deal_id
INNER JOIN deal_stages s ON s.stage_id = d.stage_id
INNER JOIN companies c ON c.company_id = d.company_id
INNER JOIN products p ON p.product_id = dp.product_id
WHERE s.code = 'won'
ORDER BY line_total DESC
LIMIT 20;

-- 4. [LEFT JOIN] Компании, у которых нет ни одной сделки
SELECT c.company_id, c.name, c.industry, c.city
FROM companies c
LEFT JOIN deals d ON d.company_id = c.company_id
WHERE d.deal_id IS NULL
ORDER BY c.city, c.name;

-- 5. [GROUP BY, агрегаты, HAVING] Статистика по этапам (только этапы с >= 10 сделками)
SELECT s.name AS stage, COUNT(d.deal_id) AS deals_cnt,
       SUM(d.amount) AS total_amount, ROUND(AVG(d.amount), 2) AS avg_amount
FROM deal_stages s
JOIN deals d ON d.stage_id = s.stage_id
GROUP BY s.stage_id, s.name, s.sort_order
HAVING COUNT(d.deal_id) >= 10
ORDER BY s.sort_order;

-- 6. [GROUP BY, агрегаты, HAVING] Выручка менеджеров по выигранным сделкам (>= 3 сделок)
SELECT m.full_name, COUNT(d.deal_id) AS won_cnt,
       SUM(d.amount) AS won_revenue, ROUND(AVG(d.amount), 2) AS avg_deal
FROM managers m
JOIN deals d ON d.manager_id = m.manager_id
JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.code = 'won'
GROUP BY m.manager_id, m.full_name
HAVING COUNT(d.deal_id) >= 3
ORDER BY won_revenue DESC;

-- 7. [Подзапрос NOT EXISTS] Товары, которые ни разу не входили ни в одну сделку
SELECT p.product_id, p.sku, p.name, p.category, p.price
FROM products p
WHERE NOT EXISTS (
    SELECT 1
    FROM deal_products dp
    WHERE dp.product_id = p.product_id
)
ORDER BY p.product_id;

-- 8. [Скалярный подзапрос] Выигранные сделки дороже среднего чека выигранных сделок
SELECT d.deal_id, d.title, d.amount
FROM deals d
JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.code = 'won'
  AND d.amount > (
      SELECT AVG(d2.amount)
      FROM deals d2
      JOIN deal_stages s2 ON s2.stage_id = d2.stage_id
      WHERE s2.code = 'won'
  )
ORDER BY d.amount DESC;

-- 9. [CTE / WITH] Выручка выигранных сделок по месяцам и отклонение от среднего месяца
WITH monthly AS (
    SELECT date_trunc('month', d.closed_at)::date AS month_start,
           COUNT(*) AS won_cnt,
           SUM(d.amount) AS revenue
    FROM deals d
    JOIN deal_stages s ON s.stage_id = d.stage_id
    WHERE s.code = 'won'
    GROUP BY date_trunc('month', d.closed_at)::date
)
SELECT month_start, won_cnt, revenue,
       ROUND(revenue - (SELECT AVG(revenue) FROM monthly), 2) AS diff_from_avg
FROM monthly
ORDER BY month_start;

-- 10. [Оконная функция: RANK + SUM() OVER] Рейтинг менеджеров и доля в выручке (%)
SELECT m.full_name,
       SUM(d.amount) AS revenue,
       RANK() OVER (ORDER BY SUM(d.amount) DESC) AS sales_rank,
       ROUND(100.0 * SUM(d.amount) / NULLIF(SUM(SUM(d.amount)) OVER (), 0), 2) AS share_pct
FROM deals d
JOIN managers m ON m.manager_id = d.manager_id
JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.code = 'won'
GROUP BY m.manager_id, m.full_name
ORDER BY sales_rank;

-- 11. [Операция над множествами: EXCEPT] Компании, с которыми были сделки, но нет ни одной выигранной
SELECT DISTINCT c.company_id, c.name
FROM companies c
JOIN deals d ON d.company_id = c.company_id
EXCEPT
SELECT DISTINCT c.company_id, c.name
FROM companies c
JOIN deals d ON d.company_id = c.company_id
JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.code = 'won'
ORDER BY company_id;

-- 12. [CASE, даты и строки] Классификация сделок по сумме и срок закрытия в днях
SELECT d.deal_id,
       upper(left(c.name, 25)) AS company_short,
       d.amount,
       CASE
           WHEN d.amount >= 300000 THEN 'Крупная'
           WHEN d.amount >= 100000 THEN 'Средняя'
           ELSE 'Малая'
       END AS deal_size,
       CASE
           WHEN d.closed_at IS NOT NULL THEN (d.closed_at::date - d.created_at::date)
           ELSE (CURRENT_DATE - d.created_at::date)
       END AS days_in_work
FROM deals d
JOIN companies c ON c.company_id = d.company_id
ORDER BY d.amount DESC
LIMIT 20;

-- 13. [CREATE VIEW] Представление активной воронки продаж
CREATE OR REPLACE VIEW v_open_deals_pipeline AS
SELECT d.deal_id,
       d.title,
       c.name AS company_name,
       ct.full_name AS contact_name,
       m.full_name AS manager_name,
       s.name AS stage_name,
       d.amount,
       d.expected_close_date
FROM deals d
JOIN companies c ON c.company_id = d.company_id
LEFT JOIN contacts ct ON ct.contact_id = d.contact_id
JOIN managers m ON m.manager_id = d.manager_id
JOIN deal_stages s ON s.stage_id = d.stage_id
WHERE s.is_closed = FALSE;

SELECT * FROM v_open_deals_pipeline ORDER BY amount DESC LIMIT 15;

-- 14. [LEFT JOIN + агрегаты] Количество взаимодействий по типам (включая редкие)
SELECT it.name AS interaction_type,
       COUNT(i.interaction_id) AS total_count,
       COUNT(i.interaction_id) FILTER (WHERE i.next_step_date IS NOT NULL) AS with_next_step
FROM interaction_types it
LEFT JOIN interactions i ON i.type_id = it.type_id
GROUP BY it.type_id, it.name
ORDER BY total_count DESC;

-- 15. [CTE + ROW_NUMBER] Самая крупная сделка каждого менеджера
WITH ranked_deals AS (
    SELECT d.manager_id, d.deal_id, d.title, d.amount, s.name AS stage,
           ROW_NUMBER() OVER (PARTITION BY d.manager_id ORDER BY d.amount DESC, d.deal_id ASC) AS rn
    FROM deals d
    JOIN deal_stages s ON s.stage_id = d.stage_id
)
SELECT m.full_name, r.deal_id, r.title, r.stage, r.amount
FROM ranked_deals r
JOIN managers m ON m.manager_id = r.manager_id
WHERE r.rn = 1
ORDER BY r.amount DESC;
