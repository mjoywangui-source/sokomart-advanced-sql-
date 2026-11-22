select * from order_items;
select * from customers;
select * from order_status_history;
select * from orders;
select * from payment_staging;
select * from payments;
select * from product_price_history;
select * from products;
select * from audit_logs;
/* Question 16 — Customer summary view and monthly category materialized view (Medium)
Scenario. Analysts keep rewriting the same customer and category queries.
Task.
(a) Create the view sokomart.v_customer_purchase_summary, built on CTEs, with one row for
every customer — including the ones with no completed orders (0 orders, 0 spent, NULL dates).
days_since_last_order is counted to 31 October 2026. Then: the top 10 customers living in
Kiambu by lifetime_spent; and a query returning the number of rows in the view and the number
of customers with completed_orders = 0.
(b) Create the materialized view sokomart.mv_monthly_category_sales: one row per month and
category for completed orders, with a unique index on (sales_month, category). Show the
December 2025 rows ordered by revenue.
Required concept. CREATE VIEW over CTEs + LEFT JOIN; CREATE MATERIALIZED VIEW.
Expected output.
(a) customer_id, full_name, county, registration_date, completed_orders, lifetime_spent, avg_order_value, first_order_date, last_order_date, days_since_last_order
(b) sales_month, category, orders, units_sold, revenue, gross_profit
*/
create view all_customer_orders as 
with customer_orders as(
select customer_id,first_name ||' '|| last_name as full_name,county,registration_date
from customers)
select co.customer_id,co.full_name,co.county,
co.registration_date,
count(order_id)filter (where o.order_status = 'completed')as completed_orders,
sum(o.total_amount) as lifetime_spent,
round(avg(total_amount),2) as avg_order_value,
min(o.order_date) as first_order_date,
max(o.order_date) as last_order_date
from customer_orders co
left join orders o on co.customer_id = o.customer_id
where o.order_date <= '2026-10-31'
group by co.customer_id,co.full_name,co.county,co.registration_date;

drop view all_customer_orders;
select * from all_customer_orders;

select * from all_customer_orders 
where county = 'Kiambu'
order by lifetime_spent desc
limit 10;

select count(*) from all_customer_orders;

select count(*) as completed_orders
from all_customer_orders 
where completed_orders = 0;

--Materialized view
create materialized view sokomart.mv_monthly_category_sales as
select date_trunc('month',o.order_date)::date as sales_month, p.category,count(o.order_id) as orders,
sum(oi.quantity) as units_sold,
round(sum(oi.line_total),2) as revenue,
round(sum(oi.line_total) - sum(oi.quantity * p.cost_price)) as gross_profit
from orders o 
join order_items oi on o.order_id = oi.order_id
join products p on oi.product_id = p.product_id
where order_status = 'completed'
group by sales_month,category
order by sales_month desc;

drop materialized view sokomart.mv_monthly_category_sales;

select * from sokomart.mv_monthly_category_sales
where sales_month = '2025-12-01'
order by revenue desc;

create unique index idx_month
on order_date(sales_month,category);

refresh materialized view concurrently sokomart.mv_monthly_category_sales;
-- View 
create or replace view sokomart.v_customer_purchase_summary as
with completed as (                                   -- one row per customer who has completed orders
    select customer_id,
           count(*)          as completed_orders,
           sum(total_amount) as lifetime_spent,
           avg(total_amount) as avg_order_value,
           min(order_date)   as first_order_date,
           max(order_date)   as last_order_date
    from orders
    where order_status = 'completed'
    group by customer_id)
select c.customer_id,
       c.first_name || ' ' || c.last_name as full_name,
       c.county,
       c.registration_date,
       coalesce(co.completed_orders, 0)as completed_orders,
       coalesce(co.lifetime_spent, 0) as lifetime_spent,
       round(co.avg_order_value, 2)as avg_order_value,   -- NULL when there are no orders
       co.first_order_date,
       co.last_order_date,
       (date '2026-10-31' - co.last_order_date::date) as days_since_last_order
from customers c
left join completed co on c.customer_id = co.customer_id;

-- Top 10 Kiambu customers
select *
from sokomart.v_customer_purchase_summary
where lower(trim(county)) = 'kiambu'
order by lifetime_spent desc, customer_id
limit 10;

-- Row count and customers with no completed orders, in one query
select count(*) as total_rows,
       count(*) filter (where completed_orders = 0) as customers_with_no_orders
from sokomart.v_customer_purchase_summary;

--Materialized view
drop materialized view if exists sokomart.mv_monthly_category_sales;

create materialized view sokomart.mv_monthly_category_sales as
select date_trunc('month', o.order_date)::date   as sales_month,
       p.category,
       count(distinct o.order_id)as orders,
       sum(oi.quantity) as units_sold,
       round(sum(oi.line_total), 2) as revenue,
       round(sum(oi.line_total) - sum(oi.quantity * p.cost_price), 2) as gross_profit
from orders o
join order_items oi on o.order_id    = oi.order_id
join products p  on oi.product_id = p.product_id
where o.order_status = 'completed'
group by sales_month,p.category;

create unique index ux_mv_monthly_category_sales
    on sokomart.mv_monthly_category_sales (sales_month, category);

select *
from sokomart.mv_monthly_category_sales
where sales_month = '2025-12-01'
order by revenue desc;

-- later, when the data changes:
refresh materialized view concurrently sokomart.mv_monthly_category_sales;

/* 17.Function: customer spend for a date range (Medium)
Scenario. Customer care needs "how much has this customer spent between these dates?" on demand.
Task. Write sokomart.fn_customer_spend(p_customer_id INTEGER, p_start_date DATE, p_end_date DATE) RETURNS NUMERIC — completed revenue for orders placed from p_start_date to p_end_date
inclusive of the whole end day. Return 0 (not NULL) when there is nothing. Raise an exception
when the end date is before the start date. Then:

Call it for customer 4000 for: 2025; Jan–Oct 2026; 1 Jan 2025–31 Oct 2026; December 2025; and for customer -1.
Show that the all-time value equals lifetime_spent for customer 4000 in your Q16 view.
Use it inside a query: top 5 customers living in Nairobi by December 2025 spend.
Show the exception for ('2026-02-01', '2026-01-01').
Required concept. PL/pgSQL function with parameters, validation, RAISE EXCEPTION.
Expected output. (1) five numbers; (2) customer_id, lifetime_spent, fn_value, matches;
(3) customer_id, full_name, december_2025_spend; (4) the error message.
*/

create or replace function sokomart.fn_customer_spend(
    p_customer_id integer,
    p_start_date  date,
    p_end_date   date)
returns numeric
language plpgsql                                
as $$
declare
    v_total numeric;
begin
    if p_end_date < p_start_date then
        raise exception 'End date % is before start date %', p_end_date, p_start_date;
    end if;
    select coalesce(sum(o.total_amount), 0)
    into v_total
    from orders o
    where o.customer_id  = p_customer_id
      and o.order_status = 'completed'
      and o.order_date  >= p_start_date
      and o.order_date  <  p_end_date + 1;   
    return v_total;
end;
$$;

--1. five numbers
select sokomart.fn_customer_spend(4000, '2025-01-01', '2025-12-31') as spend_2025,
       sokomart.fn_customer_spend(4000, '2026-01-01', '2026-10-31') as spend_jan_oct_2026,
       sokomart.fn_customer_spend(4000, '2025-01-01', '2026-10-31') as spend_2025_to_oct_2026,
       sokomart.fn_customer_spend(4000, '2025-12-01', '2025-12-31') as spend_dec_2025,
       sokomart.fn_customer_spend(-1,   '2025-01-01', '2026-10-31') as spend_unknown_customer;

--2.The function matches the view
select v.customer_id, v.lifetime_spent,
       sokomart.fn_customer_spend(v.customer_id, '1900-01-01', '2100-12-31') as fn_value,
       v.lifetime_spent = sokomart.fn_customer_spend(v.customer_id, '1900-01-01', '2100-12-31') as matches
from sokomart.v_customer_purchase_summary v
where v.customer_id = 4000;

--3.Using it inside a query: top 5 in Nairobi for December 2025
select c.customer_id, c.first_name || ' ' || c.last_name  as full_name,
       sokomart.fn_customer_spend(c.customer_id, '2025-12-01', '2025-12-31') as december_2025_spend
from customers c
where lower(trim(c.county)) = 'nairobi'
order by december_2025_spend desc, c.customer_id
limit 5;

--4.the exception
select sokomart.fn_customer_spend(4000, '2026-02-01', '2026-01-01'); 

/* 18.Question 18 — Procedure: change a price and keep its history (5 marks · Medium)
Scenario. The supplier of Pwani Golden Cooking Oil 3L (product 71) has raised prices. Every price change must be recorded. 
Task. Write sokomart.sp_update_product_price(p_product_id INTEGER, p_new_price NUMERIC, p_reason VARCHAR).
 It must: lock the product row (SELECT … FOR UPDATE); raise an exception if the product does not exist, 
 if the new price is ≤ 0, or if it is below the product's cost_price; update products.unit_price; insert a row into product_price_history (old price, new price, reason); and insert a row into audit_logs (table_name = 'products', action = 'UPDATE', old and new price as JSONB). Then:

Show product 71's price and cost. CALL the procedure to set it to KES 1,099.00, reason 'Supplier price increase - Nov 2026'. Show the new price, the history row and the audit row.
CALL it with KES 500.00 and show it is rejected and that no extra history row was written. Required concept. Stored procedure, FOR UPDATE, validation, writing to several tables. Expected output. product_id, product_name, unit_price, cost_price (before/after); price_history_id, product_id, old_price, new_price, change_reason; table_name, record_id, action, old_data, new_data.
*/

create or replace procedure sokomart.sp_update_product_price
(p_product_id INTEGER, p_new_price NUMERIC, p_reason VARCHAR)
language plpgsql
as $$
declare v_old_price numeric;
        v_cost_price numeric;
begin
select unit_price,cost_price
         into v_old_price, v_cost_price
         from products
         where product_id = p_product_id
       for update;
       if not found then 
                       raise exception 'products % does not exist',p_product_id;
                       end if;
       if p_new_price <= 0 then
                         raise exception 'new price must be greater than zero';
                         end if;
       if p_new_price < v_cost_price then 
                        raise exception 'new price cannot be below cost price';
                        end if;
update products 
            set unit_price = p_new_price
	        where product_id = p_product_id;
insert into product_price_history (product_id,old_price,new_price,change_reason)
	values(p_product_id,v_old_price,p_new_price,p_reason);	
insert into audit_logs (table_name,record_id,action,old_data, new_data)
	values('products', p_product_id,'UPDATE',
        jsonb_build_object('unit_price', v_old_price),
        jsonb_build_object('unit_price', p_new_price));                           
end;
$$;


--show product 71s price and cost
select product_id,product_name,unit_price,cost_price
from products p 
where product_id =71;

--call the procedure and set to 1099
call sokomart.sp_update_product_price
(71, 1099.00, 'Supplier price increase - Nov 2026');

SELECT product_id, product_name, unit_price, cost_price
FROM sokomart.products
WHERE product_id = 71;

--check price history
SELECT *
FROM sokomart.product_price_history
WHERE product_id = 71
ORDER BY price_history_id DESC;


--check audit logs
SELECT *
FROM audit_logs
WHERE table_name = 'products'
  AND record_id = 71
ORDER BY record_id;

--2.call it with  ksh 500 and show it is rejected and that no extra history row was written .test the rejected price

CALL sokomart.sp_update_product_price(
    71,
    500.00,
    'Testing invalid price'
);

drop procedure sokomart.sp_update_product_price;

/*Question 19 — Trigger + procedure: order status changes are always logged (5 marks · Hard)
Scenario. Disputes keep coming up about who changed an order's status and when. 
Task. (a) Write a trigger function and the trigger trg_orders_status_audit (AFTER INSERT OR UPDATE OF order_status ON sokomart.orders FOR EACH ROW). 
On insert it writes an order_status_history row with old_status NULL;
 on an update that actually changes the status it writes the old and new status. 
 Both cases also write an audit_logs row. (b) Write sokomart.sp_update_order_status(p_order_id INTEGER, p_new_status VARCHAR) that allows only pending → 
 completed, pending → cancelled and completed → returned, and raises an exception for anything else.
  When an order becomes completed its payment becomes successful; when it becomes cancelled an unpaid payment becomes failed. 
  (c) Prove it on order 48882 (pending): show order + payment status, CALL the procedure to complete it, show both again, 
  the history row and the audit row. Then run a plain UPDATE setting it to returned and show that the trigger logged that too. 
  Then run an UPDATE that sets shipping_county = shipping_county and show that no new history row appeared (still 2). Finally show the exception for CALL sokomart.sp_update_order_status(49961, 'completed') (a cancelled order). Required concept. Trigger function, TG_OP, OLD/NEW, IS DISTINCT FROM; procedure with rules. Expected output. order_id, order_status, payment_status; order_id, old_status, new_status; table_name, record_id, action, old_data, new_data; the error message.
*/


create or replace function sokomart.fn_orders_status_audit()
returns trigger
language plpgsql
as $$
begin 
	if TG_OP = 'INSERT' then 
	       insert into sokomart.order_status_history(order_id,old_status,new_status)
	        values (new.order_id,null,new.order_status);
   insert into sokomart.audit_logs(table_name,record_id,action,old_data,new_data)
         values('orders',new.order_id,'INSERT',null,jsonb_build_object('order_status',new.order_status));
elsif TG_OP = 'UPDATE' and old.order_status is distinct from new.order_status then 
    insert into sokomart.order_status_history (order_id,old_status,new_status)
    values (new.order_id,old.order_status,new.order_status);
insert into sokomart.audit_logs(table_name,record_id,action,old_data,new_data)
   values ('orders',new.order_id,'UPDATE', jsonb_build_object('order_status',old.order_status),
             jsonb_build_object('order_status',new.order_status));
end if;
return null;
end;
$$;

drop trigger if exists trg_orders_status_audit on sokomart.orders;

create trigger trg_orders_status_audit after insert or update of order_status on sokomart.orders 
for each row execute function sokomart.fn_orders_status_audit();

--b) the procedure with the allowed transitions

create or replace procedure sokomart.sp_update_order_status(
    p_order_id   integer,
    p_new_status varchar)
language plpgsql
as $$
declare
    v_current_status varchar;
begin
    select order_status
      into v_current_status
      from sokomart.orders
     where order_id = p_order_id
       for update;

    if not found then
        raise exception 'Order % does not exist', p_order_id;
    end if;
    if not (
           (v_current_status = 'pending'   and p_new_status in ('completed', 'cancelled'))
        or (v_current_status = 'completed' and p_new_status = 'returned')) then
        raise exception 'Invalid status change for order %: % -> %',
                        p_order_id, v_current_status, p_new_status;
    end if;
    update sokomart.orders
       set order_status = p_new_status
     where order_id = p_order_id;
    if p_new_status = 'completed' then
        update sokomart.payments
           set payment_status = 'successful'
         where order_id = p_order_id;
 elsif p_new_status = 'cancelled' then
        update sokomart.payments
           set payment_status = 'failed'
         where order_id = p_order_id
           and payment_status = 'pending';          -- "unpaid" only
    end if;
end;
$$;

select distinct payment_status
from payments;

--c) the proof in order
-- 1. Before
select o.order_id, o.order_status, p.payment_status
from orders o
join payments p on p.order_id = o.order_id
where o.order_id = 48882;
-- expect: pending | pending

-- 2. Complete it through the procedure
call sokomart.sp_update_order_status(48882, 'completed');

-- 3. After: same select as step 1
-- expect: completed | successful

-- 4. History row and audit row
select order_id, old_status, new_status
from sokomart.order_status_history
where order_id = 48882;
-- expect: 48882 | pending | completed

select table_name, record_id, action, old_data, new_data
from audit_logs
where table_name = 'orders' and record_id = 48882;
-- expect: orders | 48882 | UPDATE | {"order_status":"pending"} | {"order_status":"completed"}

-- 5. A plain UPDATE (bypassing the procedure) is still logged
update orders set order_status = 'returned' where order_id = 48882;

select order_id, old_status, new_status
from order_status_history
where order_id = 48882;
-- expect 2 rows: pending→completed, completed→returned

-- 6. An update that doesn't change the status logs nothing
update orders set shipping_county = shipping_county where order_id = 48882;

select count(*) as history_rows
from order_status_history
where order_id = 48882;
-- expect: still 2

-- 7. Invalid transition: a cancelled order can't become completed
call sokomart.sp_update_order_status(49961, 'completed');
-- ERROR: Invalid status change for order 49961: cancelled -> completed

/* Question 20 — Procedure: place an order atomically (6 marks · Hard)
Scenario. The new checkout service will call one database procedure to place an order. Either the whole order is saved — order, lines, payment, stock — or nothing is. 
Task. Write sokomart.sp_place_order(p_customer_id INTEGER, p_product_ids INTEGER[], p_quantities INTEGER[], p_payment_method VARCHAR, INOUT p_order_id INTEGER DEFAULT NULL). 
It must:
reject a customer who does not exist or is not active, and arrays of different lengths;
insert the order (pending, today, shipping_county = the customer's county);
for each product, decrease stock with a conditional UPDATE (… WHERE stock_quantity >= qty AND product_status = 'active'); if no row was updated, RAISE EXCEPTION with the product id, requested and available quantity — this undoes everything done so far;
insert each order line at the product's current price, no discount;
set delivery_fee with the SokoMart rule (docs/data_dictionary.md: free from KES 5,000 of items; otherwise Nairobi 200, Kiambu/Kajiado/Machakos 250, elsewhere 350) and total_amount;
insert a pending payment for the full amount (a transaction reference for every method except cash on delivery);
return the new order_id. Then:
Show products 6, 73, 82 (price, stock). CALL sokomart.sp_place_order(177, ARRAY[6,73,82], ARRAY[1,2,3], 'M-Pesa', NULL); Show the order (with its items total), its lines, its payment, the new stock, and the status-history row your Q19 trigger wrote.
Show the order count and stock for products 6 and 59. CALL sokomart.sp_place_order(408, ARRAY[6,59], ARRAY[1,2], 'card', NULL); (product 59 has only 1 unit). Show the error, then show the order count and both stock levels unchanged.
Complete your new order with sp_update_order_status, REFRESH MATERIALIZED VIEW CONCURRENTLY sokomart.mv_monthly_category_sales, and show the November 2026 rows that now exist. Required concept. Atomic stored procedure, arrays, INOUT, RETURNING … INTO, conditional update as a stock lock, materialized view refresh. Expected output. order_id, customer_id, order_status, shipping_county, delivery_fee, total_amount, items_total; order_id, product_id, quantity, unit_price, line_total; order_id, payment_method, amount, payment_status, has_reference; the error message; sales_month, category, orders, units_sold, revenue, gross_profit.
*/
create or replace procedure sokomart.sp_place_order(p_customer_id INTEGER,
                         p_product_ids INTEGER[], p_quantities INTEGER[],
                              p_payment_method VARCHAR, INOUT p_order_id INTEGER DEFAULT NULL)
language plpgsql
as $$
declare v_customer_status varchar,v_shipping_county varchar,
    v_stock_quantity int,v_current_price numeric,v_product_id int, v_qty int,v_index int,v_rows_updated int;
    v_items_total numeric :=0; 
    v_delivery_fee numeric := 0;
begin 
              SELECT customer_status, county
              INTO v_customer_status, v_shipping_county
              FROM customers
              WHERE customer_id = p_customer_id
              for update;
              IF NOT FOUND THEN
                 RAISE EXCEPTION 'Customer % does not exist', p_customer_id;
              END IF;
if v_customer_status is distinct from 'active' then raise exception 'Customer % is not active',p_customer_id;
    end if;  
  if coalesce(array_length(p_product_ids,1),0) <> coalesce (array_length(p_quantities,1),0) then
            raise exception 'Product and quantity arrays must have equal lengths';
            end if;
 for v_index IN 1..array_length(p_product_id,1) LOOP v_product_id := p_product_ids[v_index];
                 v_qty := p_quantities[v_index];
         if v_qty <= 0 then 
                          raise exception 'Quantity must be greater than zero';
                          end if;
update products 
  set stock_quantity = stock_quantity - v_qty
  where product_id = v_product_id
      and stock_quantity >= qty
      and product_status = 'active'
      returning unit_price INTO v_current_price;
      GET DIAGNOSTICS v_rows_updated = row_count;
       
    IF v_rows_updated = 0 THEN
        SELECT stock_quantity
        INTO v_stock_quantity
        FROM sokomart.products
        WHERE product_id = v_product_id;

        RAISE EXCEPTION
            'Product %, requested quantity %, available quantity %',
            v_product_id, v_qty, COALESCE(v_stock_quantity, 0);
    END IF;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price, line_total)
    VALUES (
        p_order_id,
        v_product_id,
        v_qty,
        v_current_price,
        v_current_price * v_qty);
   v_items_total := v_items_total + (v_current_price * v_qty);
END LOOP;

IF v_items_total >= 5000 THEN 
                          v_delivery_fee := 0;
       else v_delivery_fee := 
           case 
                when lower(v_shipping_county) = 'nairobi' THEN 200
                when lower(v_shipping_county) IN ('kiambu','kajiado','machakos') THEN 250
                ELSE 350
                END;
END IF;
update orders 
set delivery_fee = v_delivery_fee,
     total_amount =v_items_total + v_delivery_fee
where order_id = p_order_id; 
INSERT INTO payments (
    order_id,
    payment_method,
    amount,
    payment_status,
    transaction_reference)
VALUES (
    p_order_id,
    p_payment_method,
    v_items_total + v_delivery_fee,
    'pending',
    CASE
        WHEN LOWER(REPLACE(p_payment_method, ' ', '_')) = 'cash_on_delivery'
        THEN NULL
        ELSE gen_random_uuid()::VARCHAR
    END
);
                              
drop  PROCEDURE sokomart.sp_place_order;

CREATE OR REPLACE PROCEDURE sokomart.sp_place_order(
    p_customer_id INTEGER,
    p_product_ids INTEGER[],
    p_quantities INTEGER[],
    p_payment_method VARCHAR,
    INOUT p_order_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_customer_status VARCHAR;
    v_shipping_county VARCHAR;
    v_stock_quantity INTEGER;
    v_current_price NUMERIC;
    v_product_id INTEGER;
    v_qty INTEGER;
    v_index INTEGER;
    v_rows_updated INTEGER;
    v_items_total NUMERIC := 0;
    v_delivery_fee NUMERIC := 0;

BEGIN
    SELECT customer_status, county
    INTO v_customer_status, v_shipping_county
    FROM customers
    WHERE customer_id = p_customer_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer % does not exist', p_customer_id;
    END IF;

    IF v_customer_status IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'Customer % is not active', p_customer_id;
    END IF;
    IF p_product_ids IS NULL OR p_quantities IS NULL
       OR cardinality(p_product_ids) = 0
       OR cardinality(p_product_ids) <> cardinality(p_quantities) THEN
        RAISE EXCEPTION 'Product and quantity arrays must have equal, non-empty lengths';
    END IF;

    INSERT INTO orders (
        customer_id,
        order_status,
        order_date,
        shipping_county,
        delivery_fee,
        total_amount)
    VALUES (
        p_customer_id,
        'pending',
        CURRENT_DATE,
        v_shipping_county,0,0)
    RETURNING order_id INTO p_order_id;

    FOR v_index IN 1..cardinality(p_product_ids) LOOP
        v_product_id := p_product_ids[v_index];
        v_qty := p_quantities[v_index];

        IF v_qty is null or  v_qty <= 0 THEN
            RAISE EXCEPTION 'Quantity for product % must be greater than zero',v_product_id;
        END IF;

        UPDATE products
        SET stock_quantity = stock_quantity - v_qty
        WHERE product_id = v_product_id
          AND stock_quantity >= v_qty
          AND product_status = 'active'
        RETURNING unit_price INTO v_current_price;

        GET DIAGNOSTICS v_rows_updated = ROW_COUNT;

        IF v_rows_updated = 0 THEN

            SELECT stock_quantity
            INTO v_stock_quantity
            FROM sokomart.products
            WHERE product_id = v_product_id;

            RAISE EXCEPTION
                'Product %, requested quantity %, available quantity %',
                v_product_id,
                v_qty,
                COALESCE(v_stock_quantity, 0);
        END IF;

        INSERT INTO order_items (
            order_id,
            product_id,
            quantity,
            unit_price,
            line_total)
        VALUES (
            p_order_id,
            v_product_id,
            v_qty,
            v_current_price,
            v_current_price * v_qty);

        v_items_total := v_items_total + (v_current_price * v_qty);

    END LOOP;

    IF v_items_total >= 5000 THEN
        v_delivery_fee := 0;
    ELSE
        v_delivery_fee :=
            CASE
                WHEN LOWER(v_shipping_county) = 'nairobi' THEN 200
                WHEN LOWER(v_shipping_county) IN
                     ('kiambu', 'kajiado', 'machakos') THEN 250
                ELSE 350
            END;
    END IF;

    UPDATE orders
    SET delivery_fee = v_delivery_fee,
        total_amount = v_items_total + v_delivery_fee
    WHERE order_id = p_order_id;

    INSERT INTO payments (
        order_id,
        payment_method,
        amount,
        payment_status,
        transaction_reference)
    VALUES (
        p_order_id,
        p_payment_method,
        v_items_total + v_delivery_fee,
        'pending',
        CASE
            WHEN LOWER(REPLACE(p_payment_method, ' ', '_'))
                 = 'cash_on_delivery'
            THEN NULL
            ELSE LEFT(REPLACE(gen_random_uuid()::TEXT, '-', ''), 30)
        END);

END;
$$;
--1. ahow products 6.73,83
SELECT product_id, product_name, unit_price, stock_quantity
FROM sokomart.products
WHERE product_id IN (6, 73, 82);

call sokomart.sp_place_order(177, ARRAY[6,73,82], ARRAY[1,2,3], 'M-Pesa', NULL);

CALL sokomart.sp_place_order(
    177,
    ARRAY[6,73,82],
    ARRAY[1,2,3],
    'M-Pesa',
    NULL
);

SELECT
    o.order_id,
    o.customer_id,
    o.order_status,
    o.shipping_county,
    o.delivery_fee,
    o.total_amount,
    SUM(oi.line_total) AS items_total
FROM sokomart.orders o
JOIN sokomart.order_items oi
    ON o.order_id = oi.order_id
WHERE o.order_id =  48882
GROUP BY o.order_id;

--2.Show the order count and stock for products 6 and 59. 
--CALL sokomart.sp_place_order(408, ARRAY[6,59], ARRAY[1,2], 'card', NULL); (product 59 has only 1 unit). Show the error, then show the order count and both stock levels unchanged.
SELECT COUNT(*) AS order_count
FROM sokomart.orders;

SELECT product_id, stock_quantity
FROM sokomart.products
WHERE product_id IN (6, 59);

call sokomart.sp_place_order(408, ARRAY[6,59], ARRAY[1,2], 'card', NULL);

--3.
/*Complete your new order with sp_update_order_status, 
 * REFRESH MATERIALIZED VIEW CONCURRENTLY sokomart.mv_monthly_category_sales, 
 * and show the November 2026 rows that now exist. Required concept.
 *  Atomic stored procedure, arrays, INOUT, RETURNING … INTO, conditional update as a stock lock, materialized view refresh.
 *  Expected output. order_id, customer_id, order_status, shipping_county, delivery_fee, total_amount, items_total; order_id, product_id, quantity, unit_price, line_total; order_id, payment_method, amount, payment_status, has_reference; the error message; sales_month, category, orders, units_sold, revenue, gross_profit.
 * */
REFRESH MATERIALIZED VIEW CONCURRENTLY sokomart.mv_monthly_category_sales;

SELECT *
FROM sokomart.mv_monthly_category_sales
WHERE sales_month >= DATE '2026-11-01'
  AND sales_month < DATE '2026-12-01'
ORDER BY category;
