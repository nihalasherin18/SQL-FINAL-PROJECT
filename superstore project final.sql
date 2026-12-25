
CREATE DATABASE project_superstore;
USE project_superstore;

DROP TABLE IF EXISTS superstore_raw;
CREATE TABLE superstore_raw (
  ID VARCHAR(20), ShipMode VARCHAR(30), Segment VARCHAR(30), Country VARCHAR(30),
  City VARCHAR(60), State VARCHAR(40), PostalCode VARCHAR(10), Region VARCHAR(15),
  Category VARCHAR(30), SubCategory VARCHAR(30), SellingPrice VARCHAR(20),
  Quantity VARCHAR(10), Discount VARCHAR(10)
);

SELECT COUNT(*) AS raw_rows FROM superstore_raw;         
DESCRIBE superstore_raw;
SELECT * FROM superstore_raw LIMIT 10;

SELECT column_name, data_type FROM information_schema.columns
WHERE table_schema='project_superstore' AND table_name='superstore_raw';

SELECT MIN(SellingPrice+0) mn_p, MAX(SellingPrice+0) mx_p, AVG(SellingPrice+0) avg_p,
       MIN(Quantity+0) mn_q, MAX(Quantity+0) mx_q, AVG(Quantity+0) avg_q,
       MIN(Discount+0) mn_d, MAX(Discount+0) mx_d, AVG(Discount+0) avg_d
FROM superstore_raw;

SELECT ShipMode, COUNT(*) n FROM superstore_raw GROUP BY ShipMode ORDER BY n DESC;
SELECT Segment, COUNT(*) n FROM superstore_raw GROUP BY Segment ORDER BY n DESC;
SELECT Country, COUNT(*) n FROM superstore_raw GROUP BY Country ORDER BY n DESC;
SELECT Region, COUNT(*) n FROM superstore_raw GROUP BY Region ORDER BY n DESC;
SELECT Category, COUNT(*) n FROM superstore_raw GROUP BY Category ORDER BY n DESC;
SELECT SubCategory, COUNT(*) n FROM superstore_raw GROUP BY SubCategory ORDER BY n DESC;

SELECT City, COUNT(*) n FROM superstore_raw
WHERE City <> TRIM(City) OR ASCII(LEFT(City,1)) BETWEEN 97 AND 122 OR BINARY City = 'SAn Francisco'
GROUP BY City;

SELECT LENGTH(PostalCode) len, COUNT(*) n FROM superstore_raw GROUP BY LENGTH(PostalCode);

SELECT COUNT(*) total, COUNT(DISTINCT ID) distinct_ids FROM superstore_raw;  

 -- DATA CLEANING 
DROP TABLE IF EXISTS cleaning_log;
CREATE TABLE cleaning_log (step INT AUTO_INCREMENT PRIMARY KEY, description VARCHAR(200),
rows_before INT, rows_after INT, affected INT);

SELECT SUM(ID IS NULL OR TRIM(ID)='')                     AS null_id,
       SUM(ShipMode IS NULL OR TRIM(ShipMode)='')         AS null_shipmode,
       SUM(Segment IS NULL OR TRIM(Segment)='')           AS null_segment,
       SUM(City IS NULL OR TRIM(City)='')                 AS null_city,
       SUM(State IS NULL OR TRIM(State)='')               AS null_state,
       SUM(PostalCode IS NULL OR TRIM(PostalCode)='')     AS null_postal,
       SUM(SellingPrice IS NULL OR TRIM(SellingPrice)='') AS null_price,
       SUM(Quantity IS NULL OR TRIM(Quantity)='')         AS null_qty,
       SUM(Discount IS NULL OR TRIM(Discount)='')         AS null_discount    
FROM superstore_raw;

DROP TABLE IF EXISTS superstore_clean;
CREATE TABLE superstore_clean AS
SELECT TRIM(ID) AS sale_id,
       TRIM(ShipMode) AS ship_mode,
       TRIM(Segment) AS segment,
       TRIM(Country) AS country,
       REGEXP_REPLACE(TRIM(City), '[[:space:]]+', ' ') AS city,
       TRIM(State) AS state,
       TRIM(PostalCode) AS postal_code,
       TRIM(Region) AS region,
       TRIM(Category) AS category,
       TRIM(SubCategory) AS sub_category,
       CAST(SellingPrice AS DECIMAL(12,4)) AS selling_price,
       CAST(Quantity AS UNSIGNED) AS quantity,
       CAST(Discount AS DECIMAL(4,2)) AS discount
FROM superstore_raw;

INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
SELECT 'Typed/trimmed copy created; city whitespace collapsed',
       (SELECT COUNT(*) FROM superstore_raw),(SELECT COUNT(*) FROM superstore_clean),
       (SELECT COUNT(*) FROM superstore_raw WHERE City <> REGEXP_REPLACE(TRIM(City), '[[:space:]]+', ' '));

SELECT COUNT(*) AS nulls_found FROM superstore_clean
WHERE sale_id IS NULL OR selling_price IS NULL OR quantity IS NULL OR discount IS NULL OR city IS NULL;   -- expect 0
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('NULL/blank check on all columns - none found',(SELECT COUNT(*) FROM superstore_clean),
        (SELECT COUNT(*) FROM superstore_clean),0);

SELECT ship_mode, COUNT(*) FROM superstore_clean GROUP BY ship_mode;   
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('ShipMode: 2ND CLASS -> Second Class',(SELECT COUNT(*) FROM superstore_clean),
        (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean WHERE ship_mode='2ND CLASS'));
set sql_safe_updates=0;
UPDATE superstore_clean SET ship_mode = 'Second Class' WHERE ship_mode = '2ND CLASS';
SELECT ship_mode, COUNT(*) FROM superstore_clean GROUP BY ship_mode; 

SELECT segment, COUNT(*) FROM superstore_clean GROUP BY segment;      
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('Segment: ConS -> Consumer',(SELECT COUNT(*) FROM superstore_clean),
        (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean WHERE segment='ConS'));
UPDATE superstore_clean SET segment = 'Consumer' WHERE segment = 'ConS';
SELECT segment, COUNT(*) FROM superstore_clean GROUP BY segment;     

SELECT country, COUNT(*) FROM superstore_clean GROUP BY country;    
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('Country: U.S -> United States',(SELECT COUNT(*) FROM superstore_clean),
        (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean WHERE country='U.S'));
UPDATE superstore_clean SET country = 'United States' WHERE country = 'U.S';
SELECT country, COUNT(*) FROM superstore_clean GROUP BY country;      

SELECT city COLLATE utf8mb4_bin AS city, COUNT(*) FROM superstore_clean
WHERE LOWER(city) IN ('fort lauderdale','west jordan','san francisco') GROUP BY city COLLATE utf8mb4_bin; 
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
SELECT 'City spelling/case unified to most frequent form (per state)',
       (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean),
       (SELECT COUNT(*) FROM superstore_clean s JOIN (
            SELECT lc, state, city AS good_city FROM (
              SELECT LOWER(city) lc, state, city COLLATE utf8mb4_bin AS city, COUNT(*) n,
                     ROW_NUMBER() OVER (PARTITION BY LOWER(city), state ORDER BY COUNT(*) DESC, MIN(city COLLATE utf8mb4_bin)) rn
              FROM superstore_clean GROUP BY LOWER(city), state, city COLLATE utf8mb4_bin) z WHERE rn = 1) g
          ON g.lc = LOWER(s.city) AND g.state = s.state AND s.city COLLATE utf8mb4_bin <> g.good_city COLLATE utf8mb4_bin);
UPDATE superstore_clean s
JOIN (SELECT lc, state, city AS good_city FROM (
        SELECT LOWER(city) lc, state, city COLLATE utf8mb4_bin AS city, COUNT(*) n,
               ROW_NUMBER() OVER (PARTITION BY LOWER(city), state ORDER BY COUNT(*) DESC, MIN(city COLLATE utf8mb4_bin)) rn
        FROM superstore_clean GROUP BY LOWER(city), state, city COLLATE utf8mb4_bin) z WHERE rn = 1) g
  ON g.lc = LOWER(s.city) AND g.state = s.state
SET s.city = g.good_city;
SELECT city COLLATE city, COUNT(*) FROM superstore_clean
WHERE LOWER(city) IN ('fort lauderdale','west jordan','san francisco') GROUP BY city COLLATE utf8mb4_bin;  
-- 'SAn Francisco' is a typo with no correct twin in the same state -> fix explicitly
UPDATE superstore_clean SET city = 'San Francisco' WHERE BINARY city = 'SAn Francisco';


SELECT postal_code, state, COUNT(*) FROM superstore_clean WHERE LENGTH(postal_code) < 5 GROUP BY postal_code, state LIMIT 10;
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('PostalCode: left-padded to 5 digits with 0',(SELECT COUNT(*) FROM superstore_clean),
        (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean WHERE LENGTH(postal_code)<5));
UPDATE superstore_clean SET postal_code = LPAD(postal_code, 5, '0') WHERE LENGTH(postal_code) < 5;
SELECT LENGTH(postal_code) len, COUNT(*) FROM superstore_clean GROUP BY LENGTH(postal_code);   

SELECT sale_id, COUNT(*) c FROM superstore_clean GROUP BY sale_id HAVING COUNT(*)>1;   

ALTER TABLE superstore_clean ADD COLUMN row_num INT AUTO_INCREMENT PRIMARY KEY FIRST;
SELECT COUNT(*) AS rows_before_dedupe FROM superstore_clean;
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
SELECT 'Exact duplicate rows removed (kept first of each)',
       (SELECT COUNT(*) FROM superstore_clean), (SELECT COUNT(*) FROM superstore_clean) - COUNT(*), COUNT(*)
FROM (SELECT row_num, ROW_NUMBER() OVER (PARTITION BY sale_id, ship_mode, segment, country, city, state,
              postal_code, region, category, sub_category, selling_price, quantity, discount
              ORDER BY row_num) rn FROM superstore_clean) d WHERE d.rn > 1;
DELETE t FROM superstore_clean t
JOIN (SELECT row_num, ROW_NUMBER() OVER (PARTITION BY sale_id, ship_mode, segment, country, city, state,
              postal_code, region, category, sub_category, selling_price, quantity, discount
              ORDER BY row_num) rn FROM superstore_clean) d
  ON d.row_num = t.row_num
WHERE d.rn > 1;
SELECT COUNT(*) AS rows_after_dedupe, COUNT(DISTINCT sale_id) AS distinct_ids FROM superstore_clean;  
ALTER TABLE superstore_clean DROP COLUMN row_num;

SELECT SUM(selling_price <= 0) bad_price, SUM(quantity <= 0 OR quantity > 100) bad_qty,
       SUM(discount < 0 OR discount > 1) bad_discount,
       SUM(selling_price > 10000) very_high_price
FROM superstore_clean;

SELECT sale_id, sub_category, quantity, discount, selling_price FROM superstore_clean
WHERE selling_price > 10000 ORDER BY selling_price DESC;

SELECT sub_category, COUNT(DISTINCT category) cats FROM superstore_clean GROUP BY sub_category HAVING cats > 1;
SELECT state, COUNT(DISTINCT region) regs FROM superstore_clean GROUP BY state HAVING regs > 1;
INSERT INTO cleaning_log(description,rows_before,rows_after,affected)
VALUES ('Outlier/consistency check (price, qty, discount range, category & region mapping) - none removed',
        (SELECT COUNT(*) FROM superstore_clean),(SELECT COUNT(*) FROM superstore_clean),0);

ALTER TABLE superstore_clean ADD PRIMARY KEY (sale_id);
SELECT * FROM cleaning_log;
 -- PHASE 4: TABLE RELATIONSHIPS & JOINS 
DROP TABLE IF EXISTS sales, locations, sub_categories, categories, segments, ship_modes;

CREATE TABLE ship_modes (ship_mode_id INT AUTO_INCREMENT PRIMARY KEY, ship_mode_name VARCHAR(30) UNIQUE);
CREATE TABLE segments   (segment_id INT AUTO_INCREMENT PRIMARY KEY, segment_name VARCHAR(30) UNIQUE);
CREATE TABLE categories (category_id INT AUTO_INCREMENT PRIMARY KEY, category_name VARCHAR(30) UNIQUE);
CREATE TABLE sub_categories (
  sub_category_id INT AUTO_INCREMENT PRIMARY KEY, sub_category_name VARCHAR(30) UNIQUE, category_id INT,
  FOREIGN KEY (category_id) REFERENCES categories(category_id));
CREATE TABLE locations (
  location_id INT AUTO_INCREMENT PRIMARY KEY, country VARCHAR(30), region VARCHAR(15), state VARCHAR(40),
  city VARCHAR(60), postal_code CHAR(5), UNIQUE KEY uq_loc (city, state, postal_code));

INSERT INTO ship_modes(ship_mode_name) SELECT DISTINCT ship_mode FROM superstore_clean;
INSERT INTO segments(segment_name)     SELECT DISTINCT segment FROM superstore_clean;
INSERT INTO categories(category_name)  SELECT DISTINCT category FROM superstore_clean;
INSERT INTO sub_categories(sub_category_name, category_id)
SELECT DISTINCT s.sub_category, c.category_id FROM superstore_clean s JOIN categories c ON c.category_name = s.category;
INSERT INTO locations(country, region, state, city, postal_code)
SELECT DISTINCT country, region, state, city, postal_code FROM superstore_clean;

CREATE TABLE sales (
  sale_id VARCHAR(20) PRIMARY KEY, ship_mode_id INT, segment_id INT, location_id INT, sub_category_id INT,
  selling_price DECIMAL(12,4), quantity INT, discount DECIMAL(4,2),
  FOREIGN KEY (ship_mode_id)    REFERENCES ship_modes(ship_mode_id),
  FOREIGN KEY (segment_id)      REFERENCES segments(segment_id),
  FOREIGN KEY (location_id)     REFERENCES locations(location_id),
  FOREIGN KEY (sub_category_id) REFERENCES sub_categories(sub_category_id));
INSERT INTO sales
SELECT t.sale_id, sm.ship_mode_id, sg.segment_id, l.location_id, sc.sub_category_id,
       t.selling_price, t.quantity, t.discount
FROM superstore_clean t
JOIN ship_modes sm ON sm.ship_mode_name = t.ship_mode
JOIN segments sg   ON sg.segment_name = t.segment
JOIN locations l   ON l.city = t.city AND l.state = t.state AND l.postal_code = t.postal_code
JOIN sub_categories sc ON sc.sub_category_name = t.sub_category;

SELECT 'sales' tbl, COUNT(*) n FROM sales UNION ALL SELECT 'locations', COUNT(*) FROM locations
UNION ALL SELECT 'sub_categories', COUNT(*) FROM sub_categories UNION ALL SELECT 'categories', COUNT(*) FROM categories
UNION ALL SELECT 'segments', COUNT(*) FROM segments UNION ALL SELECT 'ship_modes', COUNT(*) FROM ship_modes;


SELECT s.sale_id, l.city, l.state, c.category_name, sc.sub_category_name, s.quantity, s.selling_price
FROM sales s JOIN locations l ON l.location_id = s.location_id
JOIN sub_categories sc ON sc.sub_category_id = s.sub_category_id
JOIN categories c ON c.category_id = sc.category_id LIMIT 20;

SELECT s.sale_id FROM sales s LEFT JOIN locations l ON l.location_id = s.location_id WHERE l.location_id IS NULL;
SELECT sc.sub_category_name, COUNT(s.sale_id) AS sale_lines
FROM sub_categories sc LEFT JOIN sales s ON s.sub_category_id = sc.sub_category_id
GROUP BY sc.sub_category_name ORDER BY sale_lines;

SELECT l.region, c.category_name, COUNT(*) sale_lines, ROUND(SUM(s.selling_price),2) revenue,
       ROUND(AVG(s.discount)*100,1) avg_discount_pct
FROM sales s
JOIN locations l ON l.location_id = s.location_id
JOIN sub_categories sc ON sc.sub_category_id = s.sub_category_id
JOIN categories c ON c.category_id = sc.category_id
GROUP BY l.region, c.category_name ORDER BY revenue DESC;

 -- PHASE 5: USER-DEFINED FUNCTIONS 
DELIMITER $$

DROP FUNCTION fn_price_band;
CREATE FUNCTION fn_price_band(p_price DECIMAL(12,4)) RETURNS VARCHAR(25) DETERMINISTIC
BEGIN
  RETURN CASE WHEN p_price < 50   THEN '1. Low (<50)'
              WHEN p_price < 250  THEN '2. Medium (50-249)'
              WHEN p_price < 1000 THEN '3. High (250-999)'
              ELSE '4. Premium (1000+)' END;
END$$

DROP FUNCTION fn_discount_band;
CREATE FUNCTION fn_discount_band(p_discount DECIMAL(4,2)) RETURNS VARCHAR(20) DETERMINISTIC
BEGIN
  RETURN CASE WHEN p_discount = 0   THEN 'No discount'
              WHEN p_discount <= 0.2 THEN 'Light (<=20%)'
              WHEN p_discount <= 0.4 THEN 'Medium (21-40%)'
              ELSE 'Heavy (>40%)' END;
END$$

DROP FUNCTION IF EXISTS fn_deal_flag$$
CREATE FUNCTION fn_deal_flag(p_price DECIMAL(12,4), p_discount DECIMAL(4,2), p_qty INT)
RETURNS VARCHAR(20) DETERMINISTIC
BEGIN
  DECLARE score INT DEFAULT 0;
  IF p_discount >= 0.4 THEN SET score = score + 2; ELSEIF p_discount >= 0.2 THEN SET score = score + 1; END IF;
  IF p_price >= 500 THEN SET score = score + 1; END IF;
  IF p_qty >= 6 THEN SET score = score + 1; END IF;
  RETURN CASE WHEN score >= 3 THEN 'Review' WHEN score >= 2 THEN 'Watch' ELSE 'Normal' END;
END$$

DELIMITER ;

SELECT s.selling_price, fn_price_band(s.selling_price) price_band, s.discount,
       fn_discount_band(s.discount) disc_band, s.quantity,
       fn_deal_flag(s.selling_price, s.discount, s.quantity) flag
FROM sales s LIMIT 10;

SELECT fn_deal_flag(selling_price, discount, quantity) AS deal_flag,
       COUNT(*) sale_lines, ROUND(AVG(discount)*100,1) avg_discount_pct, ROUND(SUM(selling_price),2) revenue
FROM sales GROUP BY deal_flag ORDER BY avg_discount_pct DESC;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_sales_by_region$$
CREATE PROCEDURE sp_sales_by_region(IN p_region VARCHAR(15))
BEGIN
  SELECT l.region, COUNT(*) sale_lines, SUM(s.quantity) units,
         ROUND(SUM(s.selling_price),2) revenue, ROUND(AVG(s.selling_price),2) avg_line_value,
         ROUND(AVG(s.discount)*100,1) avg_discount_pct
  FROM sales s JOIN locations l ON l.location_id = s.location_id
  WHERE l.region = p_region
  GROUP BY l.region;
END$$

DROP PROCEDURE IF EXISTS sp_top_subcategories$$
CREATE PROCEDURE sp_top_subcategories(IN p_state VARCHAR(40), IN p_limit INT)
BEGIN
  SELECT l.state, sc.sub_category_name, COUNT(*) sale_lines, SUM(s.quantity) units,
         ROUND(SUM(s.selling_price),2) revenue, fn_discount_band(ROUND(AVG(s.discount),2)) typical_discount
  FROM sales s JOIN locations l ON l.location_id = s.location_id
  JOIN sub_categories sc ON sc.sub_category_id = s.sub_category_id
  WHERE l.state = p_state
  GROUP BY l.state, sc.sub_category_name
  ORDER BY revenue DESC LIMIT p_limit;
END$$ 

DELIMITER $$
DROP PROCEDURE sp_heavy_discount_review;

CREATE PROCEDURE sp_heavy_discount_review(IN p_discount DECIMAL(5,2))
BEGIN
    SELECT *
    FROM sales
    WHERE discount >= p_discount
    ORDER BY discount DESC;
END$$

USE project_superstore;

DROP FUNCTION IF EXISTS fn_discount_band;

DELIMITER $$
CREATE FUNCTION fn_discount_band(p_discount DECIMAL(5,2))
RETURNS VARCHAR(20)
DETERMINISTIC
BEGIN
    RETURN CASE
        WHEN p_discount >= 0.7 THEN 'Very High'
        WHEN p_discount >= 0.5 THEN 'High'
        WHEN p_discount >= 0.2 THEN 'Medium'
        ELSE 'Low'
    END;
END$$
DELIMITER ;
CALL sp_sales_by_region('West');
CALL sp_sales_by_region('South');
CALL sp_heavy_discount_review(0.5);
CALL sp_heavy_discount_review(0.7);
CALL sp_top_subcategories('California', 5);
CALL sp_top_subcategories('Texas', 3);

SELECT fn_discount_band(0.8);
SELECT fn_discount_band(0.5);
SELECT fn_discount_band(0.2);

select count(*) from sales;
select* from sales limit 10;
show tables;
describe superstore_raw;
use project_superstore;
select count(*)from superstore_raw;
select*from superstore_raw limit 10;
describe sales;
select count(*)from sales;
show create table sales;
show tables;
SELECT TABLE_NAME,COLUMN_NAME,DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'project_superstore'
ORDER BY TABLE_NAME, ORDINAL_POSITION;
describe locations;
show columns from locations;
select *from locations limit 5;
describe sub_categories;
INSERT INTO locations (country, region, state, city, postal_code)
SELECT DISTINCT Country, Region, State, City, PostalCode FROM superstore_raw;
select count(*)from locations;
SELECT COUNT(*) AS matched_rows
FROM superstore_raw r
JOIN ship_modes sm
    ON r.ShipMode = sm.ship_mode_name
JOIN segments s
    ON r.Segment = s.segment_name
JOIN locations l
    ON r.Country = l.country
    AND r.Region = l.region
    AND r.State = l.state
    AND r.City = l.city
    AND r.PostalCode <=> l.postal_code
JOIN sub_categories sc
    ON r.SubCategory = sc.sub_category_name;
    SELECT
(SELECT COUNT(*)
 FROM superstore_raw r
 JOIN ship_modes sm
 ON TRIM(r.ShipMode) = TRIM(sm.ship_mode_name)
) AS ship_mode_matches,

(SELECT COUNT(*)
 FROM superstore_raw r
 JOIN segments s
 ON TRIM(r.Segment) = TRIM(s.segment_name)
) AS segment_matches,

(SELECT COUNT(*)
 FROM superstore_raw r
 JOIN sub_categories sc
 ON TRIM(r.SubCategory) = TRIM(sc.sub_category_name)
) AS subcategory_matches,

(SELECT COUNT(*)
 FROM superstore_raw r
 JOIN locations l
 ON TRIM(r.Country) = TRIM(l.country)
 AND TRIM(r.Region) = TRIM(l.region)
 AND TRIM(r.State) = TRIM(l.state)
 AND TRIM(r.City) = TRIM(l.city)
 AND r.PostalCode <=> l.postal_code
) AS location_matches;
select *from ship_modes;
select*from segments;
select*from sub_categories;
INSERT INTO ship_modes (ship_mode_name)
SELECT DISTINCT TRIM(ShipMode)
FROM superstore_raw
WHERE ShipMode IS NOT NULL
AND TRIM(ShipMode) <> '';
INSERT INTO segments (segment_name)
SELECT DISTINCT TRIM(Segment)
FROM superstore_raw
WHERE Segment IS NOT NULL
AND TRIM(Segment) <> '';
select*from categories;
-- Q1. What is our overall revenue, volume and discount level?
SELECT COUNT(*) sale_lines, SUM(quantity) units, ROUND(SUM(selling_price),2) revenue,
       ROUND(AVG(selling_price),2) avg_line_value, ROUND(100*AVG(discount>0),1) pct_lines_discounted,
       ROUND(AVG(discount)*100,1) avg_discount_pct
FROM sales;

-- Q2. Which category and sub-category earn the most?  (JOIN + window RANK)
SELECT c.category_name, sc.sub_category_name, ROUND(SUM(s.selling_price),2) revenue,
       RANK() OVER (PARTITION BY c.category_name ORDER BY SUM(s.selling_price) DESC) AS rank_in_category
FROM sales s JOIN sub_categories sc ON sc.sub_category_id = s.sub_category_id
JOIN categories c ON c.category_id = sc.category_id
GROUP BY c.category_name, sc.sub_category_name ORDER BY c.category_name, rank_in_category;

-- Q3. Which region performs best?  (JOIN + GROUP BY; or CALL sp_sales_by_region)
SELECT l.region, COUNT(*) sale_lines, ROUND(SUM(s.selling_price),2) revenue,
       ROUND(100*SUM(s.selling_price)/SUM(SUM(s.selling_price)) OVER (),1) AS revenue_share_pct
FROM sales s JOIN locations l ON l.location_id = s.location_id
GROUP BY l.region ORDER BY revenue DESC;

-- Q4. Which customer segment and ship mode combination brings the most revenue?  (3-table JOIN)
SELECT sg.segment_name, sm.ship_mode_name, COUNT(*) sale_lines, ROUND(SUM(s.selling_price),2) revenue,
       ROUND(AVG(s.selling_price),2) avg_line_value
FROM sales s JOIN segments sg ON sg.segment_id = s.segment_id
JOIN ship_modes sm ON sm.ship_mode_id = s.ship_mode_id
GROUP BY sg.segment_name, sm.ship_mode_name ORDER BY revenue DESC;

-- Q5. Do heavier discounts bring bigger orders?  (UDF)
SELECT fn_discount_band(discount) discount_band, COUNT(*) sale_lines,
       ROUND(AVG(quantity),2) avg_quantity, ROUND(AVG(selling_price),2) avg_line_value,
       ROUND(SUM(selling_price),2) revenue
FROM sales GROUP BY discount_band ORDER BY MIN(discount);

-- Q6. Which 10 states generate the most revenue, and what share is that?  (window function)
SELECT * FROM (
  SELECT l.state, ROUND(SUM(s.selling_price),2) revenue,
         ROUND(100*SUM(s.selling_price)/SUM(SUM(s.selling_price)) OVER (),1) AS share_pct,
         RANK() OVER (ORDER BY SUM(s.selling_price) DESC) AS state_rank
  FROM sales s JOIN locations l ON l.location_id = s.location_id GROUP BY l.state) x
WHERE state_rank <= 10 ORDER BY state_rank;

-- Q7. How much of revenue comes from the top 10% of sale lines?  (NTILE + CTE)
WITH ranked AS (
  SELECT sale_id, selling_price, NTILE(10) OVER (ORDER BY selling_price DESC) AS price_decile FROM sales)
SELECT price_decile, COUNT(*) sale_lines, ROUND(SUM(selling_price),2) revenue,
       ROUND(100*SUM(selling_price)/(SELECT SUM(selling_price) FROM sales),1) AS revenue_share_pct
FROM ranked GROUP BY price_decile ORDER BY price_decile;

-- Q8. Which sale lines should management review (heavy discount on big tickets)?
SELECT s.sale_id, l.state, sc.sub_category_name, s.quantity, s.discount, s.selling_price,
       fn_price_band(s.selling_price) price_band
FROM sales s JOIN locations l ON l.location_id = s.location_id
JOIN sub_categories sc ON sc.sub_category_id = s.sub_category_id
WHERE fn_deal_flag(s.selling_price, s.discount, s.quantity) = 'Review'
ORDER BY s.selling_price DESC LIMIT 15;
