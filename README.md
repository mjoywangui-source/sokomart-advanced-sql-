# SokoMart Kenya Advanced SQL Project

**Name:** Joy Wangui
**Cohort:** 9
**Date:** 16 December 2026

## How to Run

1. Set up the SokoMart database by running the project package scripts in this order: `03`, then `04`, then `05`. See [the database setup guide](docs/database_setup.md).
2. Run the SQL files in this order:
   1. Section A (practice drills, CTEs and subqueries): `sql/section_a_ctes_subqueries.sql`
   2. Section B: `Window Functions.sql`
   3. Section C: `AGGREGATION AND SUBQUERIES.sql`
   4. Section D: `VIEWS,FUNCTIONS,SP AND TRIGGERS.sql`
   5. Section E: `optimization and transactions.sql`
3. Questions run from Q1 to Q25. Each query is labelled with its question number, and so are the screenshots.

**Note:** Q24 deletes duplicate rows from `payment_staging` and adds a unique index. Reload the data before running it again.

## Results

| Q | File | Rows | Screenshot |
|---|------|------|------------|
| 1 | `sql/section_a_ctes_subqueries.sql` | 1 | [q01](screenshots/q01.png) |
| 2 | `sql/section_a_ctes_subqueries.sql` | 103 | [Q2](screenshots/q2.png) |
| 3 | `sql/section_a_ctes_subqueries.sql` | 10 | [q03](screenshots/q03.png) |
| 4 | `sql/section_a_ctes_subqueries.sql` | 4 | [Q4](screenshots/q4.png) | 
| 5 | `sql/section_a_ctes_subqueries.sql` | 5 | [Q5](screenshots/q5.png) |
| 6 | `sql/section_b-Window Functions.sql` |  42 | [Q6](screenshots/q6.png) |
| 7 | `sql/section_b-Window Functions.sql` | 15 | [Q7](screenshots/q7.png) |
| 8 | `sql/section_b-Window Functions.sql` | 22 | [q8](screenshots/Q8_.png) |
| 9 | `sql/section_b-Window Functions.sql` | 393 | [Q9](screenshots/q9.png) |
| 10 | `sql/section_b-Window Functions.sql` | 22 | [Q10](screenshots/q10.png) |
| 11 | `sql/section_c-AGGREGATION AND SUBQUERIES.sql` | 4 | [Q11](screenshots/q11.png) |
| 12 | `sql/section_c-AGGREGATION AND SUBQUERIES.sql` | 1  | [Q12](screenshots/q12.png) |
| 13 | `sql/section_c-AGGREGATION AND SUBQUERIES.sql` | 4 | [Q13](screenshots/q13.png) |
| 14 | `sql/section_c-AGGREGATION AND SUBQUERIES.sql` | 2 | [Q14](screenshots/q14.png) |
| 15 | `sql/section_c-AGGREGATION AND SUBQUERIES.sql` | 36 | [Q15](screenshots/q15.png) |
| 16 | `sql/section_d-optimization and transactions.sql`| 5 | [Q16](screenshots/q16.png) |
| 17 | `sql/section_d-optimization and transactions.sql`| 2  | [Q17](screenshots/q17.png) |
| 23| `sql/section_d-optimization and transactions.sql`| 10  | [Q23](screenshots/q1.png) |
| 24 | `sql/section_d-optimization and transactions.sql`| 1 | [Q24](screenshots/q24.png) |
| 25 | `sql/section_d-optimization and transactions.sql`| 10 | [Q25](screenshots/q25.png) |
## Business Insights and Recommendations

1. **Seasonality (Q8):** December 2025 revenue was KES 72,805,462.45, 9.61% above November, which was itself 70.69% above October. Recommendation: have holiday stock in place by mid-October.
2. **Profit by category (Q14):** Electronic had a gross margin of 13.37%, compared with 44.54% for Fashion. Recommendation:Invest more on electronic since it has more revenue and gross profit.
3. **Payment failures (Q13):** Failed mpesa method payments were worth KES 1,373 . Recommendation: Since most transactions are done via M-pesa and it has the highest rate of failure, consider to check and how to improve the transfer method.
4. **Repeat buying (Q24):** 1459 customers bought 22 consecutive months, which was the longest streak. Recommendation: offer these customers the subscription first.
5. **Duplicate payments (Q24):** 200 payments were duplicated, adding 240 extra rows. Recommendation: keep a unique index on `payment_id` so a re-sent file cannot be double-counted.


## What I Found Hard

Views, functions and procedures that use loops and CTEs were challenging. They are complex, and  need more practice with them.
