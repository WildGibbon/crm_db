-- CRM-система отдела продаж
-- Проверка функций и триггеров (положительные и отрицательные тесты)
-- Выполняется в транзакции с ROLLBACK, чтобы не портить данные после проверки.

BEGIN;

-- =====================================================================
-- 1. Проверка функций
-- =====================================================================
SELECT 1 AS deal_id, calc_deal_total(1) AS calculated_total;
SELECT * FROM get_manager_report('2026-01-01', '2026-12-31') LIMIT 5;

-- Отрицательный тест get_manager_report: неверный диапазон дат
DO $$
BEGIN
    PERFORM * FROM get_manager_report('2026-12-31', '2026-01-01');
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'OK (отклонено get_manager_report): %', SQLERRM;
END;
$$;

-- =====================================================================
-- 2. Тест триггера 1 (BEFORE INSERT/UPDATE): нормализация title
-- =====================================================================
-- Положительный: крайние пробелы обрезаются
INSERT INTO deals (title, company_id, manager_id, stage_id)
VALUES ('   Тестовая сделка с пробелами   ', 1, 2, 1)
RETURNING deal_id, title, length(title) AS title_len;

-- Отрицательный: название только из пробелов отклоняется
DO $$
BEGIN
    INSERT INTO deals (title, company_id, manager_id, stage_id)
    VALUES ('     ', 1, 2, 1);
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'OK (отклонено trg_deals_normalize_title): %', SQLERRM;
END;
$$;

-- =====================================================================
-- 3. Тест триггера 2 (AFTER INSERT/UPDATE/DELETE): автопересчёт deals.amount
-- =====================================================================
-- Берём только что созданную тестовую сделку (изначально amount = 0.00)
INSERT INTO deal_products (deal_id, product_id, quantity, unit_price)
VALUES ((SELECT max(deal_id) FROM deals), 1, 2, 24000.00);

SELECT deal_id, amount FROM deals WHERE deal_id = (SELECT max(deal_id) FROM deals); -- ожидается 48000.00

UPDATE deal_products
SET quantity = 3
WHERE deal_id = (SELECT max(deal_id) FROM deals) AND product_id = 1;

SELECT deal_id, amount FROM deals WHERE deal_id = (SELECT max(deal_id) FROM deals); -- ожидается 72000.00

DELETE FROM deal_products
WHERE deal_id = (SELECT max(deal_id) FROM deals) AND product_id = 1;

SELECT deal_id, amount FROM deals WHERE deal_id = (SELECT max(deal_id) FROM deals); -- ожидается 0.00

-- Отрицательный тест: недопустимое количество (<= 0) отклоняется CHECK-ограничением
DO $$
BEGIN
    INSERT INTO deal_products (deal_id, product_id, quantity, unit_price)
    VALUES ((SELECT max(deal_id) FROM deals), 1, 0, 24000.00);
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'OK (отклонено ck_deal_products_qty): %', SQLERRM;
END;
$$;

-- =====================================================================
-- 4. Тест триггера 3 (аудит смены этапа) + функции move_deal_stage
-- =====================================================================
-- Положительный: перевод тестовой сделки из lead (1) -> won (5)
SELECT move_deal_stage((SELECT max(deal_id) FROM deals), 'won');

SELECT deal_id, old_stage_id, new_stage_id, changed_by
FROM deal_stage_log
WHERE deal_id = (SELECT max(deal_id) FROM deals)
ORDER BY log_id;

-- Холостой UPDATE тем же stage_id не должен добавлять запись в журнал
UPDATE deals
SET stage_id = stage_id
WHERE deal_id = (SELECT max(deal_id) FROM deals);

SELECT COUNT(*) AS log_rows_after_same_stage
FROM deal_stage_log
WHERE deal_id = (SELECT max(deal_id) FROM deals); -- ожидается 1

-- Отрицательный: попытка сменить этап уже закрытой сделки -> RAISE EXCEPTION
DO $$
BEGIN
    PERFORM move_deal_stage((SELECT max(deal_id) FROM deals), 'negotiation');
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'OK (отклонено move_deal_stage): %', SQLERRM;
END;
$$;

ROLLBACK;
