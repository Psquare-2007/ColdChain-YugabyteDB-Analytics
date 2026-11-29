-- DA3 Business Analytics: run in YugabyteDB YSQL (PostgreSQL-compatible)

-- 1. Cold-chain risk leaderboard: breach count and breach percentage by shipment.
WITH evaluated AS (
 SELECT so.shipment_id, so.shipment_status, so.priority, el.log_id,
        CASE WHEN (tp.temp_min IS NOT NULL AND el.temperature < tp.temp_min)
                   OR (tp.temp_max IS NOT NULL AND el.temperature > tp.temp_max)
             THEN 1 ELSE 0 END AS breach
 FROM shipment_order so
 JOIN environmental_log el ON el.shipment_id=so.shipment_id
 LEFT JOIN shipment_cargo sc ON sc.shipment_id=so.shipment_id
 LEFT JOIN cargo c ON c.cargo_id=sc.cargo_id
 LEFT JOIN threshold_profile tp ON tp.profile_id=c.profile_id
)
SELECT shipment_id, shipment_status, priority, COUNT(DISTINCT log_id) AS readings,
       COUNT(DISTINCT CASE WHEN breach=1 THEN log_id END) AS breach_readings,
       ROUND(100.0*COUNT(DISTINCT CASE WHEN breach=1 THEN log_id END)/NULLIF(COUNT(DISTINCT log_id),0),2) AS breach_pct
FROM evaluated GROUP BY shipment_id,shipment_status,priority ORDER BY breach_pct DESC NULLS LAST;

-- 2. Monthly shipment revenue/value and average order value.
SELECT DATE_TRUNC('month',order_date)::date AS month,
       COUNT(*) AS shipments, SUM(total_amount) AS shipment_value,
       ROUND(AVG(total_amount),2) AS average_order_value
FROM shipment_order WHERE shipment_status <> 'CANCELLED'
GROUP BY DATE_TRUNC('month',order_date)::date ORDER BY month;

-- 3. Facility throughput: shipments, cargo units, and total billed value.
WITH shipment_totals AS (
  SELECT facility_id, COUNT(*) AS shipments_handled, SUM(total_amount) AS total_shipment_value
  FROM shipment_order GROUP BY facility_id
), cargo_totals AS (
  SELECT so.facility_id, SUM(sc.quantity) AS cargo_units
  FROM shipment_order so JOIN shipment_cargo sc ON sc.shipment_id=so.shipment_id GROUP BY so.facility_id
)
SELECT sf.facility_name, COALESCE(st.shipments_handled,0) AS shipments_handled,
       COALESCE(ct.cargo_units,0) AS cargo_units, COALESCE(st.total_shipment_value,0) AS total_shipment_value
FROM storage_facility sf LEFT JOIN shipment_totals st ON st.facility_id=sf.facility_id
LEFT JOIN cargo_totals ct ON ct.facility_id=sf.facility_id ORDER BY shipments_handled DESC;

-- 4. Cargo category profitability/value and perishable exposure.
SELECT cc.category_name, cc.is_perishable, COUNT(DISTINCT so.shipment_id) AS shipments,
       SUM(sc.quantity) AS units_shipped, ROUND(SUM(sc.quantity*sc.unit_price),2) AS cargo_line_value,
       COUNT(DISTINCT CASE WHEN so.shipment_status='IN_TRANSIT' THEN so.shipment_id END) AS in_transit_shipments
FROM cargo_category cc JOIN cargo c ON c.category_id=cc.category_id
JOIN shipment_cargo sc ON sc.cargo_id=c.cargo_id JOIN shipment_order so ON so.shipment_id=sc.shipment_id
GROUP BY cc.category_name,cc.is_perishable ORDER BY cargo_line_value DESC;

-- 5. On-time delivery KPI: compare delivery date with required date.
SELECT so.shipment_id, so.required_date, dr.delivery_date,
       CASE WHEN dr.delivery_date IS NULL THEN 'NOT DELIVERED'
            WHEN dr.delivery_date <= so.required_date THEN 'ON TIME'
            ELSE 'LATE' END AS delivery_performance,
       (dr.delivery_date-so.required_date) AS days_vs_due,
       so.total_amount
FROM shipment_order so LEFT JOIN delivery_record dr ON dr.shipment_id=so.shipment_id
ORDER BY so.order_date;
