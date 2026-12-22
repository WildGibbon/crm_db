-- CRM-система отдела продаж
-- Физическая модель базы данных (PostgreSQL)

-- Справочник этапов сделки
CREATE TABLE deal_stages (
    stage_id   INTEGER GENERATED ALWAYS AS IDENTITY,
    code       VARCHAR(30) NOT NULL,
    name       VARCHAR(80) NOT NULL,
    sort_order SMALLINT    NOT NULL,
    is_closed  BOOLEAN     NOT NULL DEFAULT FALSE,
    CONSTRAINT pk_deal_stages PRIMARY KEY (stage_id),
    CONSTRAINT uq_deal_stages_code UNIQUE (code),
    CONSTRAINT uq_deal_stages_name UNIQUE (name),
    CONSTRAINT ck_deal_stages_order CHECK (sort_order > 0)
);

-- Справочник типов взаимодействий с клиентами
CREATE TABLE interaction_types (
    type_id INTEGER GENERATED ALWAYS AS IDENTITY,
    code    VARCHAR(30) NOT NULL,
    name    VARCHAR(80) NOT NULL,
    CONSTRAINT pk_interaction_types PRIMARY KEY (type_id),
    CONSTRAINT uq_interaction_types_code UNIQUE (code),
    CONSTRAINT uq_interaction_types_name UNIQUE (name)
);

-- Менеджеры отдела продаж
CREATE TABLE managers (
    manager_id INTEGER GENERATED ALWAYS AS IDENTITY,
    full_name  VARCHAR(150) NOT NULL,
    email      VARCHAR(150) NOT NULL,
    phone      VARCHAR(25),
    position   VARCHAR(80)  NOT NULL,
    hire_date  DATE         NOT NULL DEFAULT CURRENT_DATE,
    is_active  BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_managers PRIMARY KEY (manager_id),
    CONSTRAINT uq_managers_email UNIQUE (email),
    CONSTRAINT ck_managers_email CHECK (email LIKE '%@%.%'),
    CONSTRAINT ck_managers_hire_date CHECK (hire_date <= CURRENT_DATE)
);

-- Компании-клиенты (B2B)
CREATE TABLE companies (
    company_id INTEGER GENERATED ALWAYS AS IDENTITY,
    name       VARCHAR(200) NOT NULL,
    inn        VARCHAR(12)  NOT NULL,
    industry   VARCHAR(100) NOT NULL,
    city       VARCHAR(100) NOT NULL,
    website    VARCHAR(200),
    CONSTRAINT pk_companies PRIMARY KEY (company_id),
    CONSTRAINT uq_companies_inn UNIQUE (inn),
    CONSTRAINT ck_companies_inn_format CHECK (inn ~ '^[0-9]{10}([0-9]{2})?$')
);

-- Контактные лица компаний (1:N с companies)
CREATE TABLE contacts (
    contact_id INTEGER GENERATED ALWAYS AS IDENTITY,
    company_id INTEGER      NOT NULL,
    full_name  VARCHAR(150) NOT NULL,
    email      VARCHAR(150),
    phone      VARCHAR(25),
    position   VARCHAR(100),
    CONSTRAINT pk_contacts PRIMARY KEY (contact_id),
    CONSTRAINT uq_contacts_email UNIQUE (email),
    CONSTRAINT ck_contacts_email CHECK (email IS NULL OR email LIKE '%@%.%'),
    CONSTRAINT ck_contacts_channel CHECK (email IS NOT NULL OR phone IS NOT NULL),
    CONSTRAINT fk_contacts_company FOREIGN KEY (company_id)
        REFERENCES companies (company_id) ON DELETE CASCADE ON UPDATE CASCADE
);

-- Каталог товаров и услуг
CREATE TABLE products (
    product_id INTEGER GENERATED ALWAYS AS IDENTITY,
    sku        VARCHAR(40)    NOT NULL,
    name       VARCHAR(200)   NOT NULL,
    category   VARCHAR(100)   NOT NULL,
    price      NUMERIC(12, 2) NOT NULL,
    is_active  BOOLEAN        NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_products PRIMARY KEY (product_id),
    CONSTRAINT uq_products_sku UNIQUE (sku),
    CONSTRAINT ck_products_price CHECK (price > 0)
);

-- Сделки
CREATE TABLE deals (
    deal_id             INTEGER GENERATED ALWAYS AS IDENTITY,
    title               VARCHAR(200)   NOT NULL,
    company_id          INTEGER        NOT NULL,
    contact_id          INTEGER,
    manager_id          INTEGER        NOT NULL,
    stage_id            INTEGER        NOT NULL,
    amount              NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expected_close_date DATE,
    closed_at           TIMESTAMPTZ,
    CONSTRAINT pk_deals PRIMARY KEY (deal_id),
    CONSTRAINT ck_deals_amount CHECK (amount >= 0),
    CONSTRAINT ck_deals_expected_date CHECK (expected_close_date IS NULL OR expected_close_date >= created_at::date),
    CONSTRAINT ck_deals_closed_at CHECK (closed_at IS NULL OR closed_at >= created_at),
    CONSTRAINT fk_deals_company FOREIGN KEY (company_id)
        REFERENCES companies (company_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_deals_contact FOREIGN KEY (contact_id)
        REFERENCES contacts (contact_id) ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT fk_deals_manager FOREIGN KEY (manager_id)
        REFERENCES managers (manager_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_deals_stage FOREIGN KEY (stage_id)
        REFERENCES deal_stages (stage_id) ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Позиции сделки (связь M:N между deals и products)
CREATE TABLE deal_products (
    deal_id    INTEGER        NOT NULL,
    product_id INTEGER        NOT NULL,
    quantity   INTEGER        NOT NULL,
    unit_price NUMERIC(12, 2) NOT NULL,
    CONSTRAINT pk_deal_products PRIMARY KEY (deal_id, product_id),
    CONSTRAINT ck_deal_products_qty CHECK (quantity > 0),
    CONSTRAINT ck_deal_products_price CHECK (unit_price > 0),
    CONSTRAINT fk_deal_products_deal FOREIGN KEY (deal_id)
        REFERENCES deals (deal_id) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_deal_products_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Взаимодействия с клиентами (звонки, встречи, письма)
CREATE TABLE interactions (
    interaction_id INTEGER GENERATED ALWAYS AS IDENTITY,
    deal_id        INTEGER,
    contact_id     INTEGER,
    manager_id     INTEGER     NOT NULL,
    type_id        INTEGER     NOT NULL,
    occurred_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    summary        TEXT        NOT NULL,
    next_step_date DATE,
    CONSTRAINT pk_interactions PRIMARY KEY (interaction_id),
    CONSTRAINT ck_interactions_next_step CHECK (next_step_date IS NULL OR next_step_date >= occurred_at::date),
    CONSTRAINT fk_interactions_deal FOREIGN KEY (deal_id)
        REFERENCES deals (deal_id) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_interactions_contact FOREIGN KEY (contact_id)
        REFERENCES contacts (contact_id) ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT fk_interactions_manager FOREIGN KEY (manager_id)
        REFERENCES managers (manager_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_interactions_type FOREIGN KEY (type_id)
        REFERENCES interaction_types (type_id) ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Журнал аудита смены этапов сделок
CREATE TABLE deal_stage_log (
    log_id       BIGINT GENERATED ALWAYS AS IDENTITY,
    deal_id      INTEGER     NOT NULL,
    old_stage_id INTEGER,
    new_stage_id INTEGER     NOT NULL,
    changed_at   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by   TEXT        NOT NULL DEFAULT CURRENT_USER,
    CONSTRAINT pk_deal_stage_log PRIMARY KEY (log_id),
    CONSTRAINT fk_stage_log_deal FOREIGN KEY (deal_id)
        REFERENCES deals (deal_id) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_stage_log_old FOREIGN KEY (old_stage_id)
        REFERENCES deal_stages (stage_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_stage_log_new FOREIGN KEY (new_stage_id)
        REFERENCES deal_stages (stage_id) ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Индексы по часто фильтруемым внешним ключам
CREATE INDEX idx_deals_company ON deals (company_id);
CREATE INDEX idx_deals_manager ON deals (manager_id);
CREATE INDEX idx_deals_stage ON deals (stage_id);
CREATE INDEX idx_interactions_deal ON interactions (deal_id);
CREATE INDEX idx_interactions_occurred ON interactions (occurred_at);
