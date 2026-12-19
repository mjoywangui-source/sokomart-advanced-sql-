select * from order_items;
select * from customers;
select * from order_status_history;
select * from orders;
select * from payment_staging;
select * from payments;
select * from product_price_history;
select * from products;

/*Section C — Advanced aggregation with subqueries
Question 11 — Customer tiers (Medium)
Scenario. The loyalty programme has four tiers by lifetime revenue:
Platinum ≥ KES 1,000,000; Gold ≥ 500,000; Silver ≥ 100,000; Bronze below 100,000.
Task. For customers with at least one completed order: compute lifetime revenue in an inner
derived table, assign the tier with CASE in a second derived table around it, then aggregate
per tier. revenue_share_pct is the tier's share of total completed revenue — compute that total
with a scalar subquery. Order from Platinum to Bronze.
Required concept. Nested derived tables, CASE, scalar subquery.
Expected output. tier, customer_count, min_spent, max_spent, avg_spent, revenue_share_pct (4 rows)
*/
    
select tiers,count(*) as customer_count,
round(min(lifetime_revenue),2)as min_spent,
round(max(lifetime_revenue),2) as max_spent,
round(avg(lifetime_revenue),2) as avg_spent,
round(100.0 * sum(lifetime_revenue)/(select sum(oi.line_total) 
                                     from orders o join order_items oi 
                                     on o.order_id = oi.order_id 
                                      where order_status = 'completed'),2) as revenue_share_pct
 from (select customer_id,lifetime_revenue,
      case 
	  when lifetime_revenue >= 1000000 then 'Platinum'
       when lifetime_revenue >= 500000 then 'Gold'
        when lifetime_revenue >= 100000 then 'Silver'
       else 'Bronze'
       end as tiers 
       from (   
         select o.customer_id,sum(oi.line_total) as lifetime_revenue
             from orders o
             join order_items oi on o.order_id = oi.order_id 
               where order_status = 'completed'
                 group by o.customer_id) as customer_revenue)as customer_tiers
group by tiers
order by case tiers 
            when 'Platinum' then 1
            when 'Gold' then 2
            when 'Silver' then 3
            else 4
            end;
/*Question 12 — What did Mombasa buy in October? (Medium)
Scenario. The Mombasa team wants a one-line shopping list per customer for October 2026.
Task. For customers living in Mombasa who have at least one non-cancelled order placed
in October 2026 (check this with EXISTS), list the distinct products on those October orders
as one string, alphabetical, separated by '; '. Order by product_count descending, then
customer_id. Second query: the number of customers that qualify.
Required concept. STRING_AGG(DISTINCT … ORDER BY …), EXISTS.
Expected output. customer_id, full_name, product_count, products_ordered
*/

select c.customer_id,c.first_name ||' '|| c.last_name as full_name, count(distinct p.product_name) as product_count,
string_agg(distinct p.product_name,'; ' order by p.product_name)as products_ordered
from customers c
join orders o on c.customer_id = o.customer_id
       join order_items oi on o.order_id = oi.order_id
       join products p on oi.product_id = p.product_id 
 where order_date >= '2026-10-01' and order_date < '2026-11-01'
 and trim(lower(c.county)) ='mombasa'
 and o.order_status <> 'cancelled'
 and exists(select 1 from orders o2 where o2.customer_id = c.customer_id  
                 and o2.order_date >= '2026-10-01' and o2.order_date < '2026-11-01'
                   and o2.order_status <> 'cancelled')
 group by c.customer_id,full_name
 order by product_count desc,customer_id;

 
select count(*) as qualifying_customers
from customers c
where lower(trim(c.county)) = 'mombasa'
  and exists (
        select 1
        from orders o
        where o.customer_id  = c.customer_id
          and o.order_status <> 'cancelled'
          and o.order_date  >= '2026-10-01'
          and o.order_date  <  '2026-11-01');

/* Question 13 — Payment health by method, 2026 (Medium)
Scenario. The payments team suspects one channel fails more often than the others.
Task. Put 2026 payments (by payment_date) in a CTE. Per payment_method: total payments,
successful, failed, pending (each with COUNT(*) FILTER (WHERE …)), success rate %, and the total
amount of failed payments. Order by total_payments descending.
Required concept. FILTER clause, CTE.
Expected output. payment_method, total_payments, successful, failed, pending, success_rate_pct, failed_amount (4 rows)
*/

with payments as ( 
            select payment_method,count(payment_method) as total_payment, count(payment_method) filter (where payment_status = 'successful') as successful,
            count(payment_method) filter (where payment_status = 'failed') as failed,
            count(payment_method) filter (where payment_status = 'pending') as pending
            from payments 
            where payment_date >= '2026-01-01' and payment_date < '2027-01-01'
            group by payment_method)
select payment_method,total_payment,successful,failed,pending,round(successful * 100.0 /total_payment,2) as success_rate_pct,(select sum(failed) as failed_amount from payments)
from payments
group by payment_method,total_payment,successful,failed,pending
order by total_payment desc;

/* Question 14 — Which departments carry the profit? (Medium)
Scenario. The board asks which categories earned more gross profit than the average
category in 2025.
Task. CTE with 2025 revenue and gross profit per category. Return only the categories whose
gross profit is above the average category gross profit (use a scalar subquery on the CTE —
not a hard-coded number). Show the margin and how far above the average each one is, in %.
Order by gross_profit descending.
Required concept. CTE + scalar subqueries in SELECT and WHERE.
Expected output. category, revenue, gross_profit, margin_pct, avg_category_gross_profit, pct_above_avg
*/


with rev_gross as (
     select p.category, sum(oi.line_total) as revenue
     ,(sum(oi.line_total) - sum(oi.quantity * p.cost_price))as gross_profit
     from products p
      join order_items oi on p.product_id = oi.product_id 
     join orders o on oi.order_id = o.order_id
    where o.order_date >= '2025-01-01' and o.order_date < '2026-01-01'
       group by p.category)
select category,revenue,gross_profit,round(( gross_profit * 100.0/ revenue),2) as margin_pct,
(select avg(gross_profit) from rev_gross rg )as avg_category_gross_profit,
      round((gross_profit - (select avg(gross_profit)from rev_gross)) * 100/(select avg(gross_profit) from rev_gross),2) as pct_above_avg
from rev_gross 
where gross_profit > (select avg(gross_profit) from rev_gross)
order by gross_profit desc;

/*Question 15 — One sales table with subtotals (Hard)
Scenario. Regional heads want 2026 revenue for Nairobi, Mombasa, Kisumu, Nakuru and Uasin Gishu
by category, with county subtotals, category subtotals and a grand total — in one query.
Task. CTE with the 2026 completed order lines for those five shipping counties. Aggregate
with GROUPING SETS ((county, category), (county), (category), ()). Label each row with
GROUPING(): county x category, county total, category total, grand total; show
ALL COUNTIES / ALL CATEGORIES instead of NULL. order_count = distinct orders.
Required concept. GROUPING SETS, GROUPING().
Expected output. grouping_level, county, category, revenue, order_count (36 rows)
*/

with completed_2026_lines as (
select o.order_id,o.shipping_county as county,oi.line_total,p.category
from orders o
join order_items oi on o.order_id = oi.order_id 
join products p on oi.product_id = p.product_id 
where o.order_date >= '2026-01-01' and o.order_date < '2027-01-01'
and o.order_status = 'completed'
and o.shipping_county in ('Nairobi','Mombasa','Kisumu','Nakuru','Uasin Gishu'))
select 
case when grouping (county) =0 and grouping (category) = 0 then 'county x category'
       when grouping (county) = 0 and grouping (category) = 1 then 'county total'
       when  grouping (county) = 1 and grouping (category) =0 then 'category total'
       else 'Grand Total'
       end as grouping_level,
case 
	when grouping(county) =1 
	      then 'ALL COUNTIES'
	      else county
	      end as county,
 case 
      when grouping(category) =1 
           then 'ALL CATEGORIES'
           else category
           end as category,
 round(sum(line_total),2) as revenue, count(distinct order_id) as order_count
 from completed_2026_lines
 group by grouping sets ((county,category),(county),(category), ())
 order by grouping (county),grouping(category),county,category;



