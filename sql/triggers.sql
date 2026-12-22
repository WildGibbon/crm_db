-- CRM-система отдела продаж
-- Триггеры (3 триггера разных типов)

-- 1. BEFORE INSERT OR UPDATE на deals: очистка пробелов и запрет пустого названия
CREATE OR REPLACE FUNCTION trg_fn_normalize_deal_title()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.title IS NOT NULL THEN
        NEW.title := btrim(NEW.title);
    END IF;

    IF NEW.title IS NULL OR NEW.title = '' THEN
        RAISE EXCEPTION 'Название сделки не может быть пустым или состоять только из пробелов';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_deals_normalize_title ON deals;
CREATE TRIGGER trg_deals_normalize_title
BEFORE INSERT OR UPDATE OF title ON deals
FOR EACH ROW
EXECUTE FUNCTION trg_fn_normalize_deal_title();


-- 2. AFTER INSERT OR UPDATE OR DELETE на deal_products: автопересчёт deals.amount
CREATE OR REPLACE FUNCTION trg_fn_recalc_deal_amount()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        UPDATE deals
        SET amount = calc_deal_total(OLD.deal_id)
        WHERE deal_id = OLD.deal_id;
    END IF;

    IF TG_OP IN ('INSERT', 'UPDATE') AND (TG_OP = 'INSERT' OR NEW.deal_id <> OLD.deal_id) THEN
        UPDATE deals
        SET amount = calc_deal_total(NEW.deal_id)
        WHERE deal_id = NEW.deal_id;
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_deal_products_recalc ON deal_products;
CREATE TRIGGER trg_deal_products_recalc
AFTER INSERT OR UPDATE OR DELETE ON deal_products
FOR EACH ROW
EXECUTE FUNCTION trg_fn_recalc_deal_amount();


-- 3. Аудит: AFTER UPDATE OF stage_id на deals -> запись в deal_stage_log
CREATE OR REPLACE FUNCTION trg_fn_log_deal_stage()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO deal_stage_log (deal_id, old_stage_id, new_stage_id)
    VALUES (OLD.deal_id, OLD.stage_id, NEW.stage_id);

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_deals_stage_audit ON deals;
CREATE TRIGGER trg_deals_stage_audit
AFTER UPDATE OF stage_id ON deals
FOR EACH ROW
WHEN (OLD.stage_id IS DISTINCT FROM NEW.stage_id)
EXECUTE FUNCTION trg_fn_log_deal_stage();
