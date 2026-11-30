-- SQL DCL homework, Tasks 2 and 3


---------------------------------------------------------------------------
-- TASK 2.1  Create rentaluser, who can only connect to the database
---------------------------------------------------------------------------
CREATE USER rentaluser WITH PASSWORD 'rentalpassword';

-- By default every user gets some rights through PUBLIC. Remove them.
REVOKE ALL ON DATABASE dvd_rental FROM PUBLIC;

-- This function shows customer data and everyone can run it by default
REVOKE EXECUTE ON FUNCTION rewards_report(integer, numeric) FROM PUBLIC;

GRANT CONNECT ON DATABASE dvd_rental TO rentaluser;

-- ALLOWED: connect (result: true)
SELECT has_database_privilege('rentaluser', 'dvd_rental', 'CONNECT');

SET ROLE rentaluser;

-- DENIED: read a table
SELECT * FROM customer;
-- ERROR:  permission denied for table customer

RESET ROLE;


---------------------------------------------------------------------------
-- TASK 2.2  Let rentaluser read the customer table
---------------------------------------------------------------------------
GRANT SELECT ON customer TO rentaluser;

SET ROLE rentaluser;

-- ALLOWED: select all customers
SELECT * FROM customer;

-- DENIED: read another table
SELECT * FROM rental;
-- ERROR:  permission denied for table rental

RESET ROLE;


---------------------------------------------------------------------------
-- TASK 2.3  Create the group "rental" and add rentaluser to it
---------------------------------------------------------------------------
CREATE ROLE rental;

GRANT rental TO rentaluser;

-- ALLOWED: rentaluser is now a member of the group (result: true)
SELECT pg_has_role('rentaluser', 'rental', 'MEMBER');

SET ROLE rentaluser;

-- DENIED: the group has no permissions yet
INSERT INTO rental (rental_date, inventory_id, customer_id, staff_id)
VALUES (now(), 1, 1, 1);
-- ERROR:  permission denied for table rental

RESET ROLE;


---------------------------------------------------------------------------
-- TASK 2.4  Give the group INSERT and UPDATE on the rental table
---------------------------------------------------------------------------
GRANT INSERT, UPDATE ON rental TO rental;

-- Needed for INSERT: rental_id gets its value from this sequence
GRANT USAGE ON SEQUENCE rental_rental_id_seq TO rental;

-- Needed for UPDATE: the WHERE clause reads the rental_id column
GRANT SELECT (rental_id) ON rental TO rental;

SET ROLE rentaluser;

-- ALLOWED: insert a new row
INSERT INTO rental (rental_date, inventory_id, customer_id, staff_id)
VALUES (now(), 1, 1, 1);

-- ALLOWED: update an existing row
UPDATE rental SET return_date = now() WHERE rental_id = 2;

-- DENIED: delete a row
DELETE FROM rental WHERE rental_id = 2;
-- ERROR:  permission denied for table rental

RESET ROLE;

-- Check the changes (as postgres)
SELECT * FROM rental WHERE rental_id = 2;
SELECT * FROM rental ORDER BY rental_id DESC LIMIT 1;


---------------------------------------------------------------------------
-- TASK 2.5  Take away INSERT from the group
---------------------------------------------------------------------------
REVOKE INSERT ON rental FROM rental;

SET ROLE rentaluser;

-- DENIED: insert a new row
INSERT INTO rental (rental_date, inventory_id, customer_id, staff_id)
VALUES (now(), 1, 1, 1);
-- ERROR:  permission denied for table rental

-- ALLOWED: update still works
UPDATE rental SET return_date = now() WHERE rental_id = 2;

RESET ROLE;


---------------------------------------------------------------------------
-- TASK 2.6  Create a role for one customer
---------------------------------------------------------------------------
-- Find a customer who has both rentals and payments
SELECT c.customer_id, c.first_name, c.last_name,
       COUNT(DISTINCT r.rental_id)  AS rentals,
       COUNT(DISTINCT p.payment_id) AS payments
FROM customer c
JOIN rental r  ON r.customer_id = c.customer_id
JOIN payment p ON p.customer_id = c.customer_id
WHERE c.first_name = 'MARY' AND c.last_name = 'SMITH'
GROUP BY c.customer_id, c.first_name, c.last_name;
-- MARY SMITH has customer_id = 1 and a history in both tables

CREATE ROLE client_mary_smith LOGIN;

GRANT CONNECT ON DATABASE dvd_rental TO client_mary_smith;

-- ALLOWED: connect (result: true)
SELECT has_database_privilege('client_mary_smith', 'dvd_rental', 'CONNECT');

SET ROLE client_mary_smith;

-- DENIED: no access to tables yet
SELECT * FROM rental;
-- ERROR:  permission denied for table rental

RESET ROLE;


---------------------------------------------------------------------------
-- TASK 3  Row-level security: Mary sees only her own data
---------------------------------------------------------------------------
ALTER TABLE rental  ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment ENABLE ROW LEVEL SECURITY;

-- Mary can see only rows with her customer_id
CREATE POLICY mary_rental ON rental
    FOR SELECT TO client_mary_smith
    USING (customer_id = 1);

CREATE POLICY mary_payment ON payment
    FOR SELECT TO client_mary_smith
    USING (customer_id = 1);

-- With RLS on, a role without a policy sees no rows.
-- This policy keeps the "rental" group from Task 2 working.
CREATE POLICY rental_group ON rental
    TO rental
    USING (true)
    WITH CHECK (true);

-- Give SELECT only after the policies exist
GRANT SELECT ON rental, payment TO client_mary_smith;

SET ROLE client_mary_smith;

-- ALLOWED: only Mary's rows are returned
SELECT * FROM rental;
SELECT * FROM payment;

-- Check: the only customer_id in the results is 1
SELECT DISTINCT customer_id FROM rental;
SELECT DISTINCT customer_id FROM payment;

-- DENIED: rows of another customer (result: 0 rows)
SELECT * FROM rental  WHERE customer_id = 2;
SELECT * FROM payment WHERE customer_id = 2;

-- DENIED: change data
UPDATE payment SET amount = 0;
-- ERROR:  permission denied for table payment

RESET ROLE;
