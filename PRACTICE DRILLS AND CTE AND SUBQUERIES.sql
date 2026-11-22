select * from order_items;
select * from customers;
select * from order_status_history;
select * from orders;
select * from payment_staging;
select * from payments;
select * from product_price_history;
select * from products;

--Practice drills
--list products whose unit_price 
--is above the average unit_price of all the products.show the most expensive,
--then on a second query the count

with product_exp as(
select product_id,product_name,category, unit_price,avg(unit_price)
from products  
where unit_price > (select avg(unit_price) as avg from products)
group by product_id,product_name,category, unit_price)
select product_id,product_name,category, unit_price,avg(unit_price)
from product_exp
group by product_id,product_name,category, unit_price
order by unit_price desc
limit 1;

with product_exp as(
select product_id,product_name,category, unit_price,avg(unit_price)
from products  
where unit_price > (select avg(unit_price) as avg from products)
group by product_id,product_name,category, unit_price),
ranked as (
select product_id,product_name,category, unit_price,avg(unit_price), rank () over (order by unit_price desc)  as priced_rank
from product_exp
group by product_id,product_name,category, unit_price)
select * from ranked where priced_rank =1;

select count(*) as product_count
from products p 
where unit_price > (select avg(unit_price) as avg from products);

--2.list customers living in Mombasa who placed at least one order (any status) in December 2025.

with customers_mbs as
(select c.customer_id,c.first_name,c.last_name,c.email,c.county,count(o.order_id) as total_orders
from customers c
join orders o
on c.customer_id = o.customer_id 
where c.county = 'Mombasa'
and o.order_date >= date '2025-12-01'
and o.order_date < date '2026-01-01'
group by c.customer_id,c.first_name,c.last_name,c.email,c.county)
select *
from customers_mbs
where total_orders >= 1;

--3. How many customers living in Kisumu have at least one payment with payment_status = 'failed'?
SELECT COUNT(*) AS failed_customers
FROM customers c
WHERE c.county = 'Kisumu'
AND EXISTS (
    SELECT 1
    FROM orders o
    JOIN payment_staging ps ON o.order_id = ps.order_id
    WHERE o.customer_id = c.customer_id
    AND ps.payment_status = 'failed');

--without the exist
WITH failed_status AS (
    SELECT
        ps.order_id,
        ps.payment_status,
        o.customer_id
    FROM payment_staging ps
    JOIN orders o
        ON ps.order_id = o.order_id
    WHERE ps.payment_status = 'failed')
SELECT COUNT(DISTINCT fs.customer_id)
FROM failed_status fs
JOIN customers c
    ON fs.customer_id = c.customer_id
WHERE c.county = 'Kisumu';

--4. For each order_status, show the number of orders, the average number of lines per order and the average number of units per order. Compute the per-order figures in a subquery in FROM

--5. Top 5 shipping counties by number of completed orders in 2026. Put the filtered orders in a CTE.

with complete_orders as
(select order_id,order_status,shipping_county,order_date 
from orders o 
where lower(trim(order_status)) = 'completed'
and order_date >= '2026-01-01' and order_date < '2027-01-01')
select shipping_county,count(order_id) as completed_orders
from complete_orders 
group by shipping_county 
order by completed_orders desc
limit 5;

SELECT DISTINCT order_status
FROM orders;

--6.For 2025: completed orders per month, the 2025 monthly average, and whether each month is above average or at/below average. Use two CTEs (monthly counts, then the stats).
with monthly_counts as(
select date_trunc('month',order_date)::date as month,count(order_id) as total_orders
from orders
where order_status ='completed'
and order_date >= '2025-01-01' and order_date < '2026-01-01'
group by month),
monthly_stats as (select avg(total_orders) as monthly_avg
from monthly_counts)
select m.month,m.total_orders,round(s.monthly_avg,2) as monthly_avg,
case when m.total_orders > s.monthly_avg
             then 'Above Average'
     else 'At/Below Average'
end as performance
from  monthly_counts m
cross join monthly_stats s
order by m.month asc;

--7.Write sokomart.fn_order_count(p_customer_id INTEGER) RETURNS INTEGER — the number of orders (any status) a customer has. Call it for customer 177 and for a customer that does not exist (-1).
create or replace function sokomart.fn_order_count(p_customer_id int)
returns int
language plpgsql
as $$
declare v_order_count int;
begin 
	select count(*) into v_order_count
	from orders
	where customer_id = p_customer_id;
	return v_order_count;
end;
$$;
	
select * from sokomart.fn_order_count(177);
select * from sokomart.fn_order_count (-1);


--8.Write sokomart.sp_set_customer_status(p_customer_id INTEGER, p_status VARCHAR). It raises an exception for a status other than active / inactive / suspended, and for a customer that does not exist. Inside BEGIN … ROLLBACK, set customer 177 to suspended, show it, roll back, show it is active again. Then show the exception for status 'vip'.

create or replace procedure sokomart.sp_set_customer_status(p_customer_id int, p_status varchar)
language plpgsql
as $$
begin 
	if lower(trim(p_status)) not in ('active','inactive','suspended')
	then 
	raise exception 'invalid status: %.Allowed statuses are active,inactive,suspended',p_status;
end if ;
    if not exists(select 1 from customers where customer_id = p_customer_id)
    then raise exception 'customer id % does not exist.',p_customer_id;
end if;
     update customers set customer_status =lower(trim(p_status))
     where customer_id = p_customer_id;
end;
$$;

begin;
call sokomart.sp_set_customer_status (177,'active');

select customer_id,customer_status
from customers
where customer_id = 177;

rollback;
--vip
call sokomart.sp_set_customer_status (177,'vip');

--9. Beauty products whose stock_quantity is below the average Beauty stock. Put the Beauty products in a CTE and compare with a scalar subquery on that CTE.
with beauty_products as(
select product_id,product_name,stock_quantity
from products p 
where category = 'Beauty'),
avg_beauty_stock as(
select round(avg(stock_quantity),2) as beauty_avg_stock
from beauty_products)
select bp.product_id,bp.product_name,bp.stock_quantity,av.beauty_avg_stock
from beauty_products bp
cross join avg_beauty_stock av
where bp.stock_quantity < av.beauty_avg_stock;

--10.Write sokomart.sp_county_summary(IN p_county VARCHAR, OUT p_customers INTEGER, OUT p_revenue NUMERIC) returning the number of customers living in the county and their completed revenue. CALL sokomart.sp_county_summary('Nakuru', NULL, NULL);
create or replace procedure sokomart.sp_county_summary(in p_county varchar,
out p_customers int,out p_revenue numeric)
language plpgsql
as $$
begin 
	select count(distinct c.customer_id),coalesce(sum(o.total_amount),0) 
	into p_customers, p_revenue
	from customers c
	left join orders o
	on c.customer_id = o.customer_id
	and o.order_status = 'completed'
	where c.county =p_county;
end;
$$;

call sokomart.sp_county_summary('Nakuru',null,null);


--CTE AND SUBQUERIES
--QUESTION 1.Big spenders of 2025 (medium)
with customer_revenue as (
    select c.customer_id,
           c.first_name || ' ' || c.last_name as full_name,
           c.county,
           sum(oi.line_total) as total_spent_2025
    from customers c
    join orders o       on c.customer_id = o.customer_id
    join order_items oi on o.order_id    = oi.order_id
    where o.order_date >= '2025-01-01'
      and o.order_date <  '2026-01-01'
      and o.order_status = 'completed'
    group by c.customer_id, c.first_name, c.last_name, c.county
),
avg_revenue as (
    select avg(total_spent_2025) as avg_spent_2025
    from customer_revenue)
select cr.customer_id,
       cr.full_name,
       cr.county,
       cr.total_spent_2025,
       round(ar.avg_spent_2025, 2)as avg_spent_2025,
       round(cr.total_spent_2025 - ar.avg_spent_2025, 2) as amount_above_avg
from customer_revenue cr
cross join avg_revenue ar
where cr.total_spent_2025 > ar.avg_spent_2025
order by cr.total_spent_2025 desc;


WITH customer_revenue AS (
    SELECT
        c.customer_id,
        SUM(oi.line_total) AS total_spent_2025
        FROM customers c
       JOIN orders o
        ON c.customer_id = o.customer_id
        join order_items oi on o.order_id = oi.order_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= '2025-01-01'
      AND o.order_date < '2026-01-01'
      GROUP BY c.customer_id),
customer_stats AS (
        SELECT
        COUNT(*) AS customers_bought_2025,
        round(AVG(total_spent_2025),2)AS avg_spent_2025
        FROM customer_revenue)
SELECT
    customers_bought_2025, avg_spent_2025,
    (SELECT COUNT(*) FROM customer_revenue WHERE total_spent_2025 > customer_stats.avg_spent_2025
    ) AS customers_above_average
FROM customer_stats;

/* 
Question 2 — Premium-priced products (Medium)
Scenario. The pricing team wants every active product that is priced above the average
price of its own category.
Task. Use a correlated subquery that computes the category average for each product's
category (average over all products in the category, any status). Show the gap. Order by
category, then price_gap descending. Add a second query counting the rows per category.
Required concept. Correlated subquery (in WHERE and in SELECT). No window functions.
Expected output. product_id, product_name, category, unit_price, category_avg_price, price_gap
*/
with active_products as (
    select product_id, product_name, category, unit_price
    from products
    where product_status = 'active'
),
category_avg as (
    select category, avg(unit_price) as avg_price
    from active_products
    group by category
)
select a.product_id,
       a.product_name,
       a.category,
       a.unit_price,
       round(c.avg_price, 2)                as category_avg_price,
       round(a.unit_price - c.avg_price, 2) as price_gap
from active_products a
join category_avg c
  on a.category = c.category          -- compare to its OWN category only
where a.unit_price > c.avg_price
order by a.category, price_gap desc;


--query 2
with active_products as (
    select product_id, product_name, category, unit_price
    from products
    where product_status = 'active'
)
select category,
       count(*) as rows_per_category
from active_products
group by category
order by rows_per_category desc;   

/* question 3
Question 3 — 2026 monthly profit and loss (Medium)
Scenario. Finance needs a monthly P&L for January–October 2026.
Task. Build it with at least three chained CTEs: (1) the completed order lines with
their month and line cost; (2) monthly revenue and cost; (3) gross profit. Final SELECT adds
the margin. One row per month, in month order.
Required concept. Multiple chained CTEs.
Expected output. month, revenue, cost, gross_profit, margin_pct
*/
with completed_order_lines as (          
    select date_trunc('month', o.order_date)::date as month,
           oi.line_total,
           (oi.quantity * p.cost_price)as line_cost
    from order_items oi
    join orders   o on oi.order_id   = o.order_id
    join products p on oi.product_id = p.product_id
    where o.order_status = 'completed'
      and o.order_date >= '2026-01-01'
      and o.order_date <  '2026-11-01'),
monthly_totals as (                     
    select month,
           sum(line_total) as revenue,
           sum(line_cost)  as cost
    from completed_order_lines
    group by month),
monthly_profit as (                      
    select month, revenue, cost,
           (revenue - cost) as gross_profit
    from monthly_totals)
select month,
       round(revenue, 2)      as revenue,
       round(cost, 2)         as cost,
       round(gross_profit, 2) as gross_profit,
       round(100.0 * gross_profit / nullif(revenue, 0), 2) as margin_pct
from monthly_profit
order by month;

/*Question 4 — Cross-category shoppers in Nakuru (Medium)
Scenario. The Nakuru regional manager wants customers who already shop across several
departments, for a bundle campaign.
Task. In a derived table (a subquery in FROM), compute for every customer the number of
distinct product categories in their completed orders and their total revenue. Join it to
customers and keep customers living in Nakuru with 3 or more categories. Order by
category_count descending, then total_spent descending. Second query: how many Nakuru
customers qualify, and how many of them bought from all five categories.
Required concept. Derived table, COUNT(DISTINCT …).
Expected output. customer_id, full_name, county, category_count, total_spent
*/

          
select c.customer_id,c.first_name ||' '|| c.last_name as full_name,
        c.county,customer_stats.category_count,round(customer_stats.total_spent,2) as total_spent
from customers c
join (select o.customer_id,count(distinct p.category) as category_count,sum(oi.line_total) as total_spent
        from orders o 
         join order_items oi on o.order_id = oi.order_id
       join products p on oi.product_id = p.product_id
        where o.order_status = 'completed'
        group by o.customer_id) as customer_stats   --derived table
on c.customer_id = customer_stats.customer_id 
where c.county = 'Nakuru'
          and customer_stats.category_count >= 3
order by customer_stats.category_count desc,
             customer_stats.total_spent desc;  
           
--query 2
--How many Nakuru customers qualify and how many of them bought from all 5 categories
with customer_spend as(
select c.customer_id,c.first_name ||' '|| c.last_name as full_name,
        c.county,customer_stats.category_count,round(customer_stats.total_spent,2) as total_spent
from customers c
join (select o.customer_id,count(distinct p.category) as category_count,sum(oi.line_total) as total_spent
        from orders o 
         join order_items oi on o.order_id = oi.order_id
       join products p on oi.product_id = p.product_id
        where o.order_status = 'completed'
        group by o.customer_id) as customer_stats   --derived table table
on c.customer_id = customer_stats.customer_id 
where c.county = 'Nakuru'
          and customer_stats.category_count >= 3)
select count(*)as qualifying_customers,
count(*) filter (where category_count = 5) as bought_all_five
from customer_spend;

/* Question 5 — Products nobody has ordered (Easy)
Scenario. The warehouse is reviewing shelf space: which products have never appeared on
any order (any status)?
Task. Use NOT EXISTS (or LEFT JOIN … IS NULL). NOT IN is not allowed — it returns
nothing at all if the subquery ever yields a NULL. Order by category, then product name.
Required concept. Anti-join with NOT EXISTS.
Expected output. product_id, product_name, category, product_status, stock_quantity, created_at
*/

select p.product_id,p.product_name, p.category, 
p.product_status,p.stock_quantity,p.created_at
from products p
where not exists(select 1 from order_items oi where oi.product_id = p.product_id)
order by p.category,p.product_name;







