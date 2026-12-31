CREATE TABLE customers (id integer PRIMARY KEY, name text NOT NULL);
CREATE TABLE orders (
    id integer PRIMARY KEY,
    customer_id integer NOT NULL REFERENCES customers(id),
    amount numeric(12,2) NOT NULL CHECK (amount >= 0),
    status text NOT NULL CHECK (status IN ('paid', 'pending'))
);
INSERT INTO customers VALUES (1,'North'),(2,'South');
INSERT INTO orders VALUES (1,1,125.50,'paid'),(2,2,70,'pending'),(3,1,49.50,'paid');
