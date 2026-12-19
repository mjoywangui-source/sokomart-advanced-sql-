select * from order_items;
select * from customers;
select * from order_status_history;
select * from orders;
select * from payment_staging;
select * from payments;
select * from product_price_history;
select * from products;


--DAY 2 QUERY
/* Question 6 — County leaderboards (Medium)
Scenario. Each county manager wants their top 3 customers by lifetime revenue.
Task. Compute every customer's lifetime revenue (completed orders), rank customers within
their county with DENSE_RANK(), and keep ranks 1–3. Order by county, rank, customer_id.
Required concept. DENSE_RANK() OVER (PARTITION BY … ORDER BY …) over a CTE.
Expected output. county, county_rank, customer_id, full_name, total_spent
*/
with customer_spend as 
(select c.customer_id,c.first_name ||' '||c.last_name as full_name, c.county,
sum (oi.line_total)as total_spent
from customers c
join orders o on c.customer_id = o.customer_id
join order_items oi on o.order_id = oi.order_id
where o.order_status = 'completed'
group by c.customer_id,full_name,county),
ranked as (select customer_id,full_name,county,total_spent,
dense_rank() over (partition by county order by total_spent desc) as county_rank
from customer_spend)
select customer_id,full_name,county,county_rank,total_spent
from ranked
where county_rank <= 3
order by customer_id,county,county_rank;

/*Question 7 — Best sellers per category, 2025 (Medium)
Scenario. Category buyers are planning 2026 stock and want 2025's top 3 products in each category.
Task. 2025 revenue and units sold per product (completed orders in 2025), numbered within
category by revenue with ROW_NUMBER() (tie-break on product_id). Keep 1–3.
Required concept. ROW_NUMBER() top-N per group.
Expected output. category, rank_in_category, product_id, product_name, revenue, units_sold (15 rows)
*/
with products_sale_2025 as  
         (select p.product_id,p.product_name,p.category,sum(oi.line_total) as revenue,
         sum(oi.quantity) as units_sold
         from products p
          join order_items oi on p.product_id = oi.product_id 
          join orders o on oi.order_id= o.order_id
           where order_status = 'completed'
          and order_date >= '2025-01-01' and order_date < '2026-01-01'
        group by p.product_id,p.product_name,p.category),
 ranked as(select product_id, product_name,category,revenue,units_sold,
         row_number() over (partition by category order by revenue desc,product_id asc) as category_ranked
           from products_sale_2025)
select product_id,product_name,category,revenue,category_ranked,units_sold
from ranked 
where category_ranked <=3
order by category,category_ranked;
 
/*Question 8 — Month-over-month growth (Medium)
Scenario. The CEO's dashboard shows revenue growth versus the previous month.
Task. Monthly revenue for every month in the data (January 2025 – October 2026), the
previous month's revenue with LAG(), and growth %. The first month has no previous month (NULL).
Required concept. LAG(), NULLIF to avoid division by zero.
Expected output. month, revenue, prev_month_revenue, growth_pct
*/
         
with revenue_growth as (
  select date_trunc('month',order_date):: date as month,sum(oi.line_total) as revenue
from order_items oi
join orders o on oi.order_id = o.order_id
where order_status = 'completed'
and order_date >= '2025-01-01' and order_date < '2026-11-01'
group by month)
select month,revenue,lag(revenue) over (order by month) as prev_month_revenue,
(revenue - lag(revenue) over (order by month)) as gross_profit,
round(100.0 * (revenue - lag(revenue) over(order by month)) / nullif(lag(revenue) over(order by month),0),2)
as pct_change
from revenue_growth 
order by month;

/*Question 9 — Is each order bigger than the last? (Hard)
Scenario. Customer success in Nyeri wants to see whether customers are spending more or
less per order through 2026.
Task. For customers living in Nyeri, list every completed order placed in 2026, with
the customer's previous 2026 completed order amount (total_amount), the change, and a
direction label first order / up / down / same. Order by customer, then order date. Then a
summary query: total rows, distinct customers, first orders, orders bigger than the previous,
orders smaller than the previous.
Required concept. LAG() OVER (PARTITION BY customer_id ORDER BY order_date).
Expected output. customer_id, order_id, order_date, total_amount, previous_order_amount, change_amount, direction
*/

with nyeri_orders as (select c.customer_id,o.order_id,o.order_date,o.total_amount,
         lag(o.total_amount) over (partition by c.customer_id order by o.order_date) as previous_order_amount
      from orders o
      join customers c on o.customer_id = c.customer_id
      where order_status = 'completed'
      and order_date >= '2026-01-01'
      and lower(trim(c.county)) = 'nyeri'),
 labelled as ( select customer_id,order_id,order_date,total_amount,
          previous_order_amount, (total_amount - previous_order_amount) as change_amount,
          case when previous_order_amount is null then 'first order' 
               when total_amount > previous_order_amount then 'up'
               when total_amount < previous_order_amount then 'down'
               else 'same'
           end as direction
        from nyeri_orders)
 select * from labelled 
order by customer_id,order_date,order_id;

--summary query
with nyeri_orders as (select c.customer_id,c.county,o.order_id,o.order_date,o.total_amount,
    lag(o.total_amount) over(partition by c.customer_id order by o.order_date) as previous_order_amount,
    total_amount - lag(o.total_amount) over(partition by c.customer_id order by o.order_date) as change 
from orders o
join customers c on o.customer_id = c.customer_id
where order_status = 'completed'
and order_date >= '2026-01-01'
and lower(trim(c.county)) = 'nyeri'),
labelled as ( select customer_id,order_id,order_date,total_amount,
          previous_order_amount, (total_amount - previous_order_amount) as change_amount,
          case when previous_order_amount is null then 'first order' 
               when total_amount > previous_order_amount then 'up'
               when total_amount < previous_order_amount then 'down'
               else 'same'
           end as direction
        from nyeri_orders)
select count(*) as total_rows,count(distinct customer_id) as customer_id,
       count(*) filter(where direction = 'first order') as first_orders,
       count(*) filter(where direction = 'up') as order_bigger,
      count(*) filter(where direction = 'down') as orders_smaller
from labelled;

/*Question 10 — Year-to-date revenue (Medium)
Scenario. Finance reports cumulative revenue that restarts every January.
Task. Monthly revenue with a running total that resets each calendar year, and a second running
total that never resets. Use an explicit frame (ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW).
Required concept. SUM() OVER (PARTITION BY year ORDER BY month ROWS …).
Expected output. year, month, monthly_revenue, running_revenue_ytd, running_revenue_all_time (22 rows)
*/

with yr_mth_revenue as 
(select extract(year from o.order_date)::int as year,
date_trunc('month',o.order_date)::date as month, sum(oi.line_total) as monthly_revenue
from orders o
join order_items oi on o.order_id = oi.order_id
where order_status = 'completed'
group by year,month)
select year,month,monthly_revenue,
   sum(monthly_revenue) over (partition by year order by month rows between unbounded preceding and current row) as running_revenue_ytd,
    sum(monthly_revenue) over (order by month rows between unbounded preceding and current row) as running_revenue_all_time
from yr_mth_revenue
order by month;

