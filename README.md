# CRM-система отдела продаж (PostgreSQL)

Индивидуальный проект по дисциплине «Базы данных».

## Структура репозитория

- `docs/report.pdf` — отчет по проекту (предметная область, ER-модель, нормализация до 3НФ, описание модели, запросов, функций и триггеров)
- `docs/er_diagram.svg` и `docs/er_diagram.png` — черно-белая ER-диаграмма в нотации «вороньей лапки»
- `docs/defense_notes.md` — краткий план защиты на 7-10 минут
- `sql/schema.sql` — создание таблиц, ограничений и индексов (10 таблиц)
- `sql/data.sql` — заполнение данными (645 строк)
- `sql/functions.sql` — 3 пользовательские функции
- `sql/triggers.sql` — 3 триггера (BEFORE, AFTER, аудит)
- `sql/queries.sql` — 15 аналитических запросов и представление `v_open_deals_pipeline`
- `sql/tests.sql` — положительные и отрицательные тесты функций и триггеров (в транзакции с `ROLLBACK`)

## Запуск на пустой базе PostgreSQL

```bash
createdb crm_sales
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/schema.sql
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/data.sql
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/functions.sql
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/triggers.sql
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/queries.sql
psql -d crm_sales -v ON_ERROR_STOP=1 -f sql/tests.sql
```
