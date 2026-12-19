DROP SCHEMA IF EXISTS sokomart cascade;
CREATE SCHEMA sokomart;
COMMENT ON SCHEMA sokomart IS 'SokoMart Kenya e-commerce data (synthetic, for teaching)';
COMMIT;

select * from audit_logs;
select * from customers;
select * from order_items;
select * from orders;
select * from payments;
select * from products;

/*
Question 21 — Read a query plan (2 marks · Medium)
Scenario. The Kisumu dashboard query feels slow. Task. Run EXPLAIN (ANALYZE, BUFFERS) on this query, then run the query itself:

SELECT c.customer_id, c.first_name, c.last_name, SUM(i.line_total) AS revenue
FROM sokomart.customers c
JOIN sokomart.orders o      ON o.customer_id = c.customer_id
JOIN sokomart.order_items i ON i.order_id = o.order_id
WHERE c.county = 'Kisumu'
  AND o.order_status = 'completed'
  AND o.order_date >= '2026-09-01' AND o.order_date < '2026-10-01'
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY revenue DESC;

In your SQL file, under the plan, add a comment block filling in this table from your plan: top_node | join_methods_used | scan_on_orders | scan_on_customers | estimated_vs_actual_rows_orders | planning_ms | execution_ms | result_rows. Required concept. EXPLAIN ANALYZE, BUFFERS. Expected output. The plan (screenshot) + the filled-in table + the query's row count.
*/
explain(analyze,buffers)
SELECT c.customer_id, c.first_name, c.last_name, SUM(i.line_total) AS revenue
FROM sokomart.customers c
JOIN sokomart.orders o      ON o.customer_id = c.customer_id
JOIN sokomart.order_items i ON i.order_id = o.order_id
WHERE c.county = 'Kisumu'
  AND o.order_status = 'completed'
  AND o.order_date >= '2026-09-01' AND o.order_date < '2026-10-01'
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY revenue DESC;

/*
PERFORMANCE ANALYSIS: KISUMU DASHBOARD

top_node:
join_methods_used:
scan_on_orders:
scan_on_customers:
estimated_vs_actual_rows_orders:
planning_ms:
execution_ms:
result_rows:
*/

SELECT c.customer_id, c.first_name, c.last_name, SUM(i.line_total) AS revenue
FROM sokomart.customers c
JOIN sokomart.orders o      ON o.customer_id = c.customer_id
JOIN sokomart.order_items i ON i.order_id = o.order_id
WHERE c.county = 'Kisumu'
  AND o.order_status = 'completed'
  AND o.order_date >= '2026-09-01' AND o.order_date < '2026-10-01'
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY revenue DESC;

with kisumu as (SELECT c.customer_id, c.first_name, c.last_name, SUM(i.line_total) AS revenue
FROM sokomart.customers c
JOIN sokomart.orders o      ON o.customer_id = c.customer_id
JOIN sokomart.order_items i ON i.order_id = o.order_id
WHERE c.county = 'Kisumu'
  AND o.order_status = 'completed'
  AND o.order_date >= '2026-09-01' AND o.order_date < '2026-10-01'
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY revenue DESC)
select count(*)
from kisumu;

/*Question 22 — Prove the indexes help (3 marks · Hard)
Scenario. You must convince the team lead that 05_indexes.sql is worth deploying. 
Task. (a) Drop the indexes (the commented DROP INDEX block at the bottom of 05_indexes.sql) and run ANALYZE.
 Run EXPLAIN ANALYZE on: (1) SELECT order_id, order_date, total_amount FROM sokomart.orders WHERE customer_id = 408 ORDER BY order_date;
  (2) SELECT * FROM sokomart.payments WHERE order_id = 25000; (3) SELECT order_id, quantity, line_total FROM sokomart.order_items WHERE product_id = 71;
   (b) Run 05_indexes.sql again, and repeat the three plans. (c) Create a partial index idx_orders_pending_date on orders(order_date) WHERE order_status = 'pending', 
   show a plan that uses it for WHERE order_status = 'pending' AND order_date < '2026-10-25', and compare its size with idx_orders_order_date using pg_relation_size. 
   Record a comparison table in a comment: query | scan_before | execution_ms_before | scan_after | execution_ms_after | rows. Required concept. Index design, before/after plans, partial index. Expected output. 6 plans + the partial-index plan + partial_index_size, full_index_size + the comparison table.
*/
--a) drop the indexes
explain(analyze)
SELECT order_id, order_date, total_amount 
FROM sokomart.orders
WHERE customer_id = 408 ORDER BY order_date;

explain(analyze)
SELECT * FROM sokomart.payments WHERE order_id = 25000; 

explain(analyze)
SELECT order_id, quantity, line_total FROM sokomart.order_items WHERE product_id = 71;

--b) run 05_indexes.sql
explain(analyze)
SELECT order_id, order_date, total_amount 
FROM sokomart.orders
WHERE customer_id = 408 ORDER BY order_date;

explain(analyze)
SELECT * FROM sokomart.payments WHERE order_id = 25000; 

explain(analyze)
SELECT order_id, quantity, line_total FROM sokomart.order_items WHERE product_id = 71;

--c) create a partial index
create partial index idx_orders_pending_date
on orders(order_date)
 WHERE order_status = 'pending'
 
 
 
 /* Question 23 — Transactions you can see (3 marks · Medium)
Scenario. The merchandising team wants to try out price and stock changes safely. 
Task. (a) Show the average Beauty price. BEGIN; cut every Beauty price by 10% (round to 2 dp); show the average inside the transaction;
 ROLLBACK; show it is back to the original. (b) Show stock for products 59 and 166. BEGIN; add 40 units to product 59 and 
 insert an audit_logs row recording the restock; SAVEPOINT after_restock; set product 166's stock to 0 by mistake; show both;
  ROLLBACK TO SAVEPOINT after_restock; 
  COMMIT. Show that 59 kept its +40 and 166 is unchanged. 
  (c) BEGIN; add 1 to product 166's stock; then try to set it to −5 (breaks chk_products_stock); COMMIT.
   Show the error, that COMMIT reported ROLLBACK, and that product 166's stock is unchanged. Required concept. BEGIN / COMMIT / ROLLBACK / SAVEPOINT / ROLLBACK TO SAVEPOINT, aborted transactions. Expected output. before/inside/after values for each part, and the error message in (c).
*/
 
 -- Average unit price
 select round(avg(unit_price),2) from products
 where category = 'Beauty';
 
 -- BEGIN; cut every Beauty price by 10% (round to 2 dp); show the average inside the transaction;
rollback;
 begin;
 update products
 set unit_price = round(unit_price - (unit_price * 0.10),2)
 where category = 'Beauty';
 
 select round(avg(unit_price),2) from products
 where category = 'Beauty';
 
 rollback;
 -- (b) Show stock for products 59 and 166. 
 --BEGIN; add 40 units to product 59 and insert an audit_logs row recording the restock;
 -- SAVEPOINT after_restock; set product 166's stock to 0 by mistake; show both; ROLLBACK TO SAVEPOINT after_restock; COMMIT. Show that 59 kept its +40 and 166 is unchanged. 
 
select stock_quantity from products 
where product_id = 59;

select stock_quantity from products 
where product_id = 166;

BEGIN;
with old_stock as (
select stock_quantity 
from products 
where product_id = 59),
updated_stock as(
UPDATE products
SET stock_quantity = stock_quantity + 40
WHERE product_id = 59
returning stock_quantity)
INSERT INTO audit_logs
(table_name, record_id, action, old_data, new_data)
select 
    'products',
    59,
    'UPDATE',
    jsonb_build_object('stock_quantity', old_stock.stock_quantity),
    jsonb_build_object('stock_quantity', updated_stock.stock_quantity)
from old_stock,updated_stock;

rollback;
savepoint after_restock;

begin;
select * from audit_logs;
update products 
set stock_quantity = 0
where product_id = 166;
rollback;
rollback to savepoint after_restock;

commit;

--c) BEGIN; add 1 to product 166's stock; 
-- then try to set it to −5 (breaks chk_products_stock); COMMIT. Show the error, that COMMIT reported ROLLBACK, 
--and that product 166's stock is unchanged.
begin;
update products
set stock_quantity = stock_quantity + 1
where product_id = 166;


update products
set stock_quantity = -5
where product_id = 166;

commit;

rollback;

select stock_quantity from products 
where product_id = 166;

/* Question 24 — Clean up the duplicate payments (3 marks · Hard)
Scenario. 
Some settlement files were sent twice (or three times), so payment_staging has duplicate rows. 
Finance must not double-count them. Task. 
A duplicate is a row with the same payment_id, order_id, payment_date, payment_method, amount, payment_status,
 transaction_reference as an earlier row. Keep the first-loaded copy (earliest loaded_at, then lowest staging_id). 
 (a) Count the duplicated payments, the extra rows to delete and the most copies of one payment. 
 */

select * from payment_staging;
--duplicate values, extra rows, maxcopies
with groups as (
select count(*) as copies 
from payment_staging 
group by payment_id, order_id, payment_date, payment_method,
amount, payment_status, transaction_reference)
select count(*) filter (where copies > 1) as duplicate_payments, 
sum(copies -1 ) as extra_rows, max(copies) as max_copies 
from groups;

--b) List the first 10 rows that will be deleted, with their copy number (ROW_NUMBER()).
with numbered as (
    select staging_id, payment_id, loaded_at,
           row_number() over (
               partition by payment_id, order_id, payment_date, payment_method,
                            amount, payment_status, transaction_reference
               order by loaded_at, staging_id
           ) as copy_number
    from payment_staging
)
select *
from numbered
where copy_number > 1
order by payment_id, copy_number
limit 10;
--c) Show row count and distinct payment_id count. In a transaction: delete the extra rows using the ROW_NUMBER() 
--CTE; check that rows = distinct payments and that the staged amount equals the sum of the same payments in sokomart.payments; then COMMIT
select count(*) as total_rows,count(distinct payment_id) as distinct_payments
from payment_staging;

begin;
with numbered as(
select staging_id,row_number() over 
(partition by payment_id,order_id, payment_date, payment_method,
                            amount, payment_status, transaction_reference
                            order by loaded_at, staging_id) as copy_number
from payment_staging)
delete from payment_staging 
where staging_id in (select staging_id from numbered where copy_number > 1);

--check whether both pairs must match
select count(*) as total_rows, count(distinct payment_id) as distinct_payment,
sum(amount) as staged_amount, (select sum(p.amount) from payments p 
       where payment_id in (select payment_id from payment_staging))as payments_amount
       from payment_staging;

commit;

-- d) (d) Add a unique index on payment_staging(payment_id) and show that re-inserting a payment now fails. Touch only payment_staging.
create unique index ux_payment_staging_payment_id
on payment_staging (payment_id);
--should fail with a unique violation 
insert into payment_staging 
      (payment_id, order_id, payment_date, payment_method, amount,
     payment_status, transaction_reference, loaded_at) 
     select payment_id, order_id, payment_date, payment_method, amount,
     payment_status, transaction_reference, loaded_at
     from payment_staging ps 
     limit 1;


/* 25. Three months in a row (4 marks · Hard)
Scenario. Retention wants customers who bought (completed orders) 
in at least 3 consecutive calendar months — the habit the subscription offer is aimed at.
 Task. Build distinct customer-months in a CTE, find runs of consecutive months 
 (gaps-and-islands: month − ROW_NUMBER() months is constant along a run, or use LAG), 
 and for each qualifying customer return their longest run (earliest one if tied). 
 Show the top 10 by streak_length (then customer_id), and a second query with the number of 
 qualifying customers and the longest streak in the data.
  Required concept. Chained CTEs + window functions (gaps and islands).
   Expected output. customer_id, full_name, county, streak_start_month, 
   streak_end_month, streak_length; then customers_with_3plus_streak, longest_streak.
   */
select * from customers;
-- query 1; top 10 customers by longest streak
with customer_months as (
   select distinct customer_id, date_trunc('month', order_date):: date as order_month
  from orders o 
  where lower(order_status) = 'completed'), 
numbered as (
  select customer_id, order_month,(order_month - row_number() over 
  (partition by customer_id order by order_month) * interval '1 month'):: date as island_key
     from customer_months),
  streaks as(select customer_id,
              min(order_month) as streak_start_month,  
              max(order_month) as streak_end_month,
              count(*) as streak_length
        from numbered 
        group by customer_id,island_key),
 ranked as (select *,row_number() over(partition by customer_id 
            order by streak_length desc,streak_start_month) as rn 
            from streaks 
            where streak_length >= 3)
 select r.customer_id,
         c.first_name||' '||c.last_name as full_name,
         c.county,
         r.streak_start_month,
         r.streak_end_month,
         r.streak_length
  from ranked r 
  join customers c on c.customer_id = r.customer_id 
  where r.rn = 1
  order by r.streak_length desc, r.customer_id 
  limit 10;

-- Query 2: number of qualifying customers and longest streak
with customer_months as (
    select distinct
           customer_id,
           date_trunc('month', order_date)::date as order_month
    from sokomart.orders
    where lower(order_status) = 'completed'),
numbered as (
    select customer_id,
           order_month,
           (order_month - row_number() over (
                partition by customer_id order by order_month
            ) * interval '1 month')::date as island_key
    from customer_months),
streaks as (
    select customer_id, count(*) as streak_length
    from numbered
    group by customer_id, island_key)
select count(distinct customer_id) filter (where streak_length >= 3)
           as customers_with_3plus_streak,
       max(streak_length) as longest_streak
from streaks;
