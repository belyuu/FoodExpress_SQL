-- FOOD-101. Логическая модель реализована в PostgreSQL.
-- Имена и состав 12 исходных сущностей сохранены по ERD.

CREATE TABLE grukhin_food.client (
    client_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    login varchar(50) NOT NULL UNIQUE,
    password char(32) NOT NULL,
    phone_number varchar(12) NOT NULL UNIQUE
);

CREATE TABLE grukhin_food.address (
    address_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    street varchar(100) NOT NULL,
    house_number varchar(10) NOT NULL,
    apartment_office varchar(20)
);

CREATE TABLE grukhin_food.client_address (
    client_id uuid NOT NULL,
    address_id uuid NOT NULL,
    CONSTRAINT pk_client_address PRIMARY KEY (client_id, address_id),
    CONSTRAINT fk_client_address_client FOREIGN KEY (client_id)
        REFERENCES grukhin_food.client (client_id),
    CONSTRAINT fk_client_address_address FOREIGN KEY (address_id)
        REFERENCES grukhin_food.address (address_id)
);

CREATE TABLE grukhin_food.restaurant (
    restaurant_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    restaurant_name varchar(150) NOT NULL,
    address_id uuid NOT NULL UNIQUE,
    description text NOT NULL,
    work_start time NOT NULL,
    work_end time NOT NULL,
    company_details text NOT NULL,
    rating numeric(3,2),
    status grukhin_food.restaurant_status NOT NULL,
    CONSTRAINT fk_restaurant_address FOREIGN KEY (address_id)
        REFERENCES grukhin_food.address (address_id),
    CONSTRAINT chk_restaurant_work_time CHECK (work_end > work_start),
    CONSTRAINT chk_restaurant_rating CHECK (rating BETWEEN 0 AND 5 OR rating IS NULL)
);

CREATE TABLE grukhin_food.courier (
    courier_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    fio varchar(150) NOT NULL,
    phone_number varchar(12) NOT NULL,
    status grukhin_food.courier_status NOT NULL,
    hire_date date NOT NULL,
    dismissal_date date,
    coefficient numeric(3,2) NOT NULL DEFAULT 0.10,
    CONSTRAINT chk_courier_dismissal_date CHECK (
        status <> 'уволен' OR dismissal_date IS NOT NULL
    ),
    CONSTRAINT chk_courier_dates CHECK (
        dismissal_date IS NULL OR dismissal_date >= hire_date
    ),
    CONSTRAINT chk_courier_coefficient CHECK (coefficient BETWEEN 0.10 AND 0.50)
);

CREATE TABLE grukhin_food.courier_pay (
    year integer NOT NULL,
    month integer NOT NULL,
    courier_id uuid NOT NULL,
    amount numeric(12,2) NOT NULL,
    coefficient_used numeric(3,2) NOT NULL,
    CONSTRAINT pk_courier_pay PRIMARY KEY (year, month, courier_id),
    CONSTRAINT fk_courier_pay_courier FOREIGN KEY (courier_id)
        REFERENCES grukhin_food.courier (courier_id),
    CONSTRAINT chk_courier_pay_month CHECK (month BETWEEN 1 AND 12),
    CONSTRAINT chk_courier_pay_amount CHECK (amount >= 0),
    CONSTRAINT chk_courier_pay_coefficient CHECK (coefficient_used BETWEEN 0.10 AND 0.50)
);

CREATE TABLE grukhin_food.product_category (
    product_category_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    product_category_name varchar(100) NOT NULL
);

CREATE TABLE grukhin_food.product (
    product_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    product_name varchar(150) NOT NULL,
    product_category_id uuid NOT NULL,
    price numeric(10,2) NOT NULL,
    restaurant_id uuid NOT NULL,
    photo_url text,
    rating numeric(3,2),
    status grukhin_food.product_status NOT NULL,
    description text NOT NULL,
    CONSTRAINT fk_product_category FOREIGN KEY (product_category_id)
        REFERENCES grukhin_food.product_category (product_category_id),
    CONSTRAINT fk_product_restaurant FOREIGN KEY (restaurant_id)
        REFERENCES grukhin_food.restaurant (restaurant_id),
    CONSTRAINT chk_product_price CHECK (price >= 0),
    CONSTRAINT chk_product_rating CHECK (rating BETWEEN 0 AND 5 OR rating IS NULL)
);

CREATE TABLE grukhin_food."order" (
    order_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    courier_id uuid NOT NULL,
    client_id uuid NOT NULL,
    address_id uuid NOT NULL,
    restaurant_id uuid NOT NULL,
    order_timestamp timestamp NOT NULL,
    delivery_timestamp timestamp,
    order_amount numeric(12,2) NOT NULL,
    commission numeric(12,2) NOT NULL,
    total_amount numeric(12,2) NOT NULL,
    status grukhin_food.order_status NOT NULL,
    pay_status grukhin_food.order_pay_status NOT NULL,
    description text NOT NULL,
    CONSTRAINT fk_order_courier FOREIGN KEY (courier_id)
        REFERENCES grukhin_food.courier (courier_id),
    CONSTRAINT fk_order_client FOREIGN KEY (client_id)
        REFERENCES grukhin_food.client (client_id),
    CONSTRAINT fk_order_address FOREIGN KEY (address_id)
        REFERENCES grukhin_food.address (address_id),
    CONSTRAINT fk_order_restaurant FOREIGN KEY (restaurant_id)
        REFERENCES grukhin_food.restaurant (restaurant_id),
    CONSTRAINT uq_order_id_client UNIQUE (order_id, client_id),
    CONSTRAINT fk_order_client_address FOREIGN KEY (client_id, address_id)
        REFERENCES grukhin_food.client_address (client_id, address_id),
    CONSTRAINT chk_order_amount CHECK (order_amount >= 0),
    CONSTRAINT chk_order_commission CHECK (commission = round(order_amount * 0.10, 2)),
    CONSTRAINT chk_order_total CHECK (total_amount = order_amount + commission),
    CONSTRAINT chk_order_minimum CHECK (total_amount >= 1000),
    CONSTRAINT chk_order_delivery_time CHECK (
        delivery_timestamp IS NULL OR delivery_timestamp >= order_timestamp
    ),
    CONSTRAINT chk_order_delivery_status CHECK (
        (status = 'доставлен' AND delivery_timestamp IS NOT NULL)
        OR (status <> 'доставлен' AND delivery_timestamp IS NULL)
    )
);

CREATE TABLE grukhin_food.order_structure (
    order_id uuid NOT NULL,
    product_id uuid NOT NULL,
    quantity numeric(10,3) NOT NULL,
    CONSTRAINT pk_order_structure PRIMARY KEY (order_id, product_id),
    CONSTRAINT fk_order_structure_order FOREIGN KEY (order_id)
        REFERENCES grukhin_food."order" (order_id),
    CONSTRAINT fk_order_structure_product FOREIGN KEY (product_id)
        REFERENCES grukhin_food.product (product_id),
    CONSTRAINT chk_order_structure_quantity CHECK (quantity > 0)
);

CREATE TABLE grukhin_food.payment (
    payment_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    order_id uuid NOT NULL,
    payment_type grukhin_food.payment_type NOT NULL,
    amount numeric(12,2) NOT NULL,
    financial_transaction_id varchar(100) NOT NULL UNIQUE,
    transaction_timestamp timestamp NOT NULL,
    status grukhin_food.payment_status NOT NULL,
    CONSTRAINT fk_payment_order FOREIGN KEY (order_id)
        REFERENCES grukhin_food."order" (order_id),
    CONSTRAINT chk_payment_amount CHECK (amount > 0)
);

CREATE TABLE grukhin_food.review (
    review_id uuid PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    client_id uuid NOT NULL,
    review_timestamp timestamp NOT NULL,
    entity_id uuid NOT NULL,
    entity_type grukhin_food.review_entity_type NOT NULL,
    order_id uuid NOT NULL,
    description text NOT NULL,
    photo_url text,
    rating numeric(2,1) NOT NULL,
    CONSTRAINT fk_review_client FOREIGN KEY (client_id)
        REFERENCES grukhin_food.client (client_id),
    CONSTRAINT fk_review_order_client FOREIGN KEY (order_id, client_id)
        REFERENCES grukhin_food."order" (order_id, client_id),
    CONSTRAINT uq_review_order_entity UNIQUE (order_id, entity_type, entity_id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5)
);
