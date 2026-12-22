-- CRM-система отдела продаж
-- Пользовательские функции (PL/pgSQL)

-- 1. Скалярная функция расчёта суммы позиций сделки
CREATE OR REPLACE FUNCTION calc_deal_total(p_deal_id integer)
RETURNS numeric(12, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total numeric(12, 2);
BEGIN
    SELECT COALESCE(SUM(dp.quantity * dp.unit_price), 0.00)::numeric(12, 2)
    INTO v_total
    FROM deal_products dp
    WHERE dp.deal_id = p_deal_id;

    RETURN v_total;
END;
$$;

-- 2. Табличная функция: отчёт по менеджерам за период (выигранные сделки)
CREATE OR REPLACE FUNCTION get_manager_report(p_date_from date, p_date_to date)
RETURNS TABLE(
    manager_id   integer,
    manager_name text,
    won_count    bigint,
    won_revenue  numeric(12, 2),
    avg_deal     numeric(12, 2)
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_date_from > p_date_to THEN
        RAISE EXCEPTION 'Начальная дата (%) больше конечной (%)', p_date_from, p_date_to;
    END IF;

    RETURN QUERY
    SELECT
        m.manager_id,
        m.full_name::text,
        COUNT(d.deal_id) AS won_count,
        COALESCE(SUM(d.amount), 0.00)::numeric(12, 2) AS won_revenue,
        COALESCE(ROUND(AVG(d.amount), 2), 0.00)::numeric(12, 2) AS avg_deal
    FROM managers m
    LEFT JOIN deals d
        ON d.manager_id = m.manager_id
       AND d.closed_at IS NOT NULL
       AND d.closed_at::date BETWEEN p_date_from AND p_date_to
       AND d.stage_id = (SELECT stage_id FROM deal_stages WHERE code = 'won')
    GROUP BY m.manager_id, m.full_name
    ORDER BY won_revenue DESC, m.full_name;
END;
$$;

-- 3. Бизнес-операция: перевод сделки на новый этап с проверками
CREATE OR REPLACE FUNCTION move_deal_stage(p_deal_id integer, p_new_stage_code varchar)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    v_cur_stage_id integer;
    v_cur_closed   boolean;
    v_new_stage_id integer;
    v_new_closed   boolean;
BEGIN
    SELECT d.stage_id, s.is_closed
    INTO v_cur_stage_id, v_cur_closed
    FROM deals d
    JOIN deal_stages s ON s.stage_id = d.stage_id
    WHERE d.deal_id = p_deal_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Сделка с id=% не найдена', p_deal_id;
    END IF;

    IF v_cur_closed THEN
        RAISE EXCEPTION 'Сделка id=% уже закрыта, смена этапа запрещена', p_deal_id;
    END IF;

    SELECT s.stage_id, s.is_closed
    INTO v_new_stage_id, v_new_closed
    FROM deal_stages s
    WHERE s.code = p_new_stage_code;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Этап с кодом «%» не существует', p_new_stage_code;
    END IF;

    IF v_new_stage_id = v_cur_stage_id THEN
        RAISE EXCEPTION 'Сделка id=% уже находится на этапе «%»', p_deal_id, p_new_stage_code;
    END IF;

    UPDATE deals
    SET stage_id  = v_new_stage_id,
        closed_at = CASE WHEN v_new_closed THEN CURRENT_TIMESTAMP ELSE NULL END
    WHERE deal_id = p_deal_id;
END;
$$;
