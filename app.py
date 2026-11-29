import os
import time
from datetime import date, datetime
from decimal import Decimal
from flask import Flask, jsonify, render_template, request, redirect, url_for, flash
import psycopg2
from psycopg2.extras import RealDictCursor

app = Flask(__name__)
app.secret_key = os.getenv('FLASK_SECRET_KEY', 'change-this-for-local-demo')

def get_conn():
    """Set YB_HOST/YB_PORT/YB_DATABASE/YB_USER/YB_PASSWORD as environment variables."""
    return psycopg2.connect(
        host=os.getenv('YB_HOST', '127.0.0.1'),
        port=os.getenv('YB_PORT', '5433'),
        dbname=os.getenv('YB_DATABASE', 'yugabyte'),
        user=os.getenv('YB_USER', 'yugabyte'),
        password=os.getenv('YB_PASSWORD', ''),
        connect_timeout=5,
        sslmode=os.getenv('YB_SSLMODE', 'prefer')
    )

def query(sql, params=None):
    conn = get_conn()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(sql, params or ())
            return cur.fetchall()
    finally:
        conn.close()

def execute(sql, params=None):
    conn = get_conn()
    try:
        with conn:
            with conn.cursor() as cur:
                cur.execute(sql, params or ())
    finally:
        conn.close()

@app.route('/')
def dashboard():
    try:
        kpis = query("""SELECT (SELECT COUNT(*) FROM shipment_order) AS shipments,
          (SELECT COUNT(*) FROM shipment_order WHERE shipment_status='IN_TRANSIT') AS in_transit,
          (SELECT COUNT(*) FROM environmental_log) AS readings,
          (SELECT COUNT(*) FROM compliance_audit WHERE compliance_status='NON_COMPLIANT') AS audit_flags,
          (SELECT COALESCE(SUM(total_amount),0) FROM shipment_order WHERE shipment_status<>'CANCELLED') AS shipment_value""")[0]
        shipments = query("""SELECT so.shipment_id,so.order_date,so.shipment_status,so.priority,so.total_amount,
          sf.facility_name,tu.vehicle_no,tu.assigned_driver,
          (SELECT COUNT(*) FROM environmental_log el WHERE el.shipment_id=so.shipment_id) AS readings
          FROM shipment_order so LEFT JOIN storage_facility sf ON sf.facility_id=so.facility_id
          LEFT JOIN transport_unit tu ON tu.unit_id=so.unit_id ORDER BY so.order_date DESC,so.shipment_id""")
        return render_template('dashboard.html', kpis=kpis, shipments=shipments, reports=ANALYTICS, analytics_details=ANALYTICS_DETAILS, page='dashboard')
    except Exception as e:
        return render_template('setup_error.html', error=str(e)), 500

@app.route('/shipments')
def shipments_page():
    rows = query("""SELECT so.*,sf.facility_name,tu.vehicle_no,tu.assigned_driver FROM shipment_order so
      LEFT JOIN storage_facility sf ON sf.facility_id=so.facility_id LEFT JOIN transport_unit tu ON tu.unit_id=so.unit_id
      ORDER BY order_date DESC""")
    facilities=query('SELECT facility_id,facility_name FROM storage_facility ORDER BY facility_name')
    units=query('SELECT unit_id,vehicle_no,assigned_driver FROM transport_unit ORDER BY vehicle_no')
    return render_template('shipments.html', shipments=rows, facilities=facilities, units=units, page='shipments')

@app.route('/shipments/add', methods=['POST'])
def add_shipment():
    try:
        execute("""INSERT INTO shipment_order(shipment_id,order_date,required_date,shipment_status,order_type,priority,total_amount,remarks,facility_id,unit_id)
          VALUES (%s,%s,%s,%s,'SALE',%s,%s,%s,%s,%s)""",
          (request.form['shipment_id'].strip().upper(), request.form['order_date'], request.form.get('required_date') or None,
           request.form['shipment_status'],request.form['priority'],request.form['total_amount'],request.form.get('remarks',''),
           request.form.get('facility_id') or None,request.form.get('unit_id') or None))
        flash('Shipment created successfully.', 'success')
    except Exception as e: flash(f'Could not create shipment: {e}', 'error')
    return redirect(url_for('shipments_page'))

@app.route('/environment')
def environment_page():
    logs=query("""SELECT el.*,so.shipment_status,cargo_rollup.cargo_name,cargo_rollup.temp_min,cargo_rollup.temp_max,
      CASE WHEN cargo_rollup.temp_min IS NULL OR el.temperature IS NULL THEN 'NO THRESHOLD'
           WHEN el.temperature<cargo_rollup.temp_min THEN 'LOW BREACH'
           WHEN el.temperature>cargo_rollup.temp_max THEN 'HIGH BREACH' ELSE 'NORMAL' END AS temperature_result
      FROM environmental_log el LEFT JOIN shipment_order so ON so.shipment_id=el.shipment_id
      LEFT JOIN LATERAL (SELECT c.cargo_name,tp.temp_min,tp.temp_max FROM shipment_cargo sc JOIN cargo c ON c.cargo_id=sc.cargo_id
        LEFT JOIN threshold_profile tp ON tp.profile_id=c.profile_id WHERE sc.shipment_id=el.shipment_id ORDER BY c.cargo_id LIMIT 1) cargo_rollup ON TRUE
      ORDER BY el.log_timestamp DESC LIMIT 100""")
    shipments=query("SELECT shipment_id FROM shipment_order ORDER BY shipment_id")
    devices=query("SELECT device_id FROM monitoring_device WHERE status='ACTIVE' ORDER BY device_id")
    return render_template('environment.html', logs=logs, shipments=shipments, devices=devices, page='environment')

@app.route('/environment/add', methods=['POST'])
def add_log():
    try:
        execute("""INSERT INTO environmental_log(log_id,log_timestamp,temperature,humidity,location,remarks,device_id,shipment_id)
          VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
          (request.form['log_id'].strip().upper(),request.form['log_timestamp'] or datetime.now().strftime('%Y-%m-%dT%H:%M'),
           request.form.get('temperature') or None,request.form.get('humidity') or None,request.form.get('location',''),
           request.form.get('remarks',''),request.form.get('device_id') or None,request.form['shipment_id']))
        flash('Sensor reading added.', 'success')
    except Exception as e: flash(f'Could not add reading: {e}', 'error')
    return redirect(url_for('environment_page'))

ANALYTICS = {
 'risk': ('Cold-chain risk by shipment', """WITH base AS (SELECT so.shipment_id,so.shipment_status,so.priority,el.log_id,
   CASE WHEN (tp.temp_min IS NOT NULL AND el.temperature<tp.temp_min) OR (tp.temp_max IS NOT NULL AND el.temperature>tp.temp_max) THEN 1 ELSE 0 END breach
   FROM shipment_order so JOIN environmental_log el ON el.shipment_id=so.shipment_id
   LEFT JOIN shipment_cargo sc ON sc.shipment_id=so.shipment_id LEFT JOIN cargo c ON c.cargo_id=sc.cargo_id LEFT JOIN threshold_profile tp ON tp.profile_id=c.profile_id)
   SELECT shipment_id,shipment_status,priority,COUNT(DISTINCT log_id) readings,
   COUNT(DISTINCT CASE WHEN breach=1 THEN log_id END) breach_readings,
   ROUND(100.0*COUNT(DISTINCT CASE WHEN breach=1 THEN log_id END)/NULLIF(COUNT(DISTINCT log_id),0),2) breach_pct
   FROM base GROUP BY shipment_id,shipment_status,priority ORDER BY breach_pct DESC NULLS LAST"""),
 'revenue': ('Monthly shipment value', """SELECT DATE_TRUNC('month',order_date)::date AS month,COUNT(*) shipments,SUM(total_amount) shipment_value,ROUND(AVG(total_amount),2) average_order_value FROM shipment_order WHERE shipment_status<>'CANCELLED' GROUP BY 1 ORDER BY 1"""),
 'facility': ('Facility throughput', """WITH shipment_totals AS (SELECT facility_id,COUNT(*) shipments_handled,SUM(total_amount) total_shipment_value FROM shipment_order GROUP BY facility_id), cargo_totals AS (SELECT so.facility_id,SUM(sc.quantity) cargo_units FROM shipment_order so JOIN shipment_cargo sc ON sc.shipment_id=so.shipment_id GROUP BY so.facility_id) SELECT sf.facility_name,COALESCE(st.shipments_handled,0) shipments_handled,COALESCE(ct.cargo_units,0) cargo_units,COALESCE(st.total_shipment_value,0) total_shipment_value FROM storage_facility sf LEFT JOIN shipment_totals st ON st.facility_id=sf.facility_id LEFT JOIN cargo_totals ct ON ct.facility_id=sf.facility_id ORDER BY shipments_handled DESC"""),
 'category': ('Cargo category performance', """SELECT cc.category_name,cc.is_perishable,COUNT(DISTINCT so.shipment_id) shipments,SUM(sc.quantity) units_shipped,ROUND(SUM(sc.quantity*sc.unit_price),2) cargo_line_value,COUNT(DISTINCT CASE WHEN so.shipment_status='IN_TRANSIT' THEN so.shipment_id END) in_transit_shipments FROM cargo_category cc JOIN cargo c ON c.category_id=cc.category_id JOIN shipment_cargo sc ON sc.cargo_id=c.cargo_id JOIN shipment_order so ON so.shipment_id=sc.shipment_id GROUP BY cc.category_name,cc.is_perishable ORDER BY cargo_line_value DESC"""),
 'delivery': ('Delivery timeliness', """SELECT so.shipment_id,so.required_date,dr.delivery_date,CASE WHEN dr.delivery_date IS NULL THEN 'NOT DELIVERED' WHEN dr.delivery_date<=so.required_date THEN 'ON TIME' ELSE 'LATE' END delivery_performance,(dr.delivery_date-so.required_date) days_vs_due,so.total_amount FROM shipment_order so LEFT JOIN delivery_record dr ON dr.shipment_id=so.shipment_id ORDER BY so.order_date""")
}
ANALYTICS_DETAILS = {
    'risk': {
        'subtitle': 'Sensor threshold analysis',
        'description': 'Find shipments with out-of-range temperature readings. A higher breach percentage indicates greater potential product-quality exposure.',
        'business_question': 'Which shipments show temperature risk, and what share of their recorded readings breached the assigned threshold?',
    },
    'revenue': {
        'subtitle': 'Monthly financial trend',
        'description': 'Compare shipment count, total shipment value and average order value by month.',
        'business_question': 'How is shipment value trending month by month?',
    },
    'facility': {
        'subtitle': 'Warehouse operations',
        'description': 'Compare facility workload, cargo units handled and shipment value.',
        'business_question': 'Which facilities handle the most shipment activity and value?',
    },
    'category': {
        'subtitle': 'Cargo mix and value',
        'description': 'Find categories contributing the most cargo-line value and count shipments still in transit.',
        'business_question': 'Which cargo categories contribute the most value and in-transit workload?',
    },
    'delivery': {
        'subtitle': 'Required date vs actual',
        'description': 'Compare actual delivery dates with requested dates to identify on-time, late and pending deliveries.',
        'business_question': 'Which shipments arrived late, arrived on time, or are still awaiting delivery?',
    },
}

def json_safe(value):
    # Convert database values into JSON-safe values for the browser.
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, Decimal):
        return float(value)
    return value

def build_insight(key, rows):
    # Create a small, data-driven business takeaway from the executed query.
    if not rows:
        return 'The query ran successfully but returned no rows. Add relevant sample records or check the selected report.'
    if key == 'risk':
        total_readings = sum(int(r.get('readings') or 0) for r in rows)
        total_breaches = sum(int(r.get('breach_readings') or 0) for r in rows)
        highest = max(rows, key=lambda r: float(r.get('breach_pct') or 0))
        if total_readings:
            pct = round(100 * total_breaches / total_readings, 2)
            return (f"Across {len(rows)} shipment(s), {total_breaches} of {total_readings} readings were outside the configured temperature range ({pct}%). "
                    f"Shipment {highest.get('shipment_id')} has the highest reported breach rate at {float(highest.get('breach_pct') or 0):.2f}%.")
        return 'No sensor readings were available to calculate a temperature-breach rate.'
    if key == 'revenue':
        top = max(rows, key=lambda r: float(r.get('shipment_value') or 0))
        total = sum(float(r.get('shipment_value') or 0) for r in rows)
        count = sum(int(r.get('shipments') or 0) for r in rows)
        return (f"The result covers {count} shipment(s) with a combined shipment value of ₹{total:,.2f}. "
                f"The highest-value month in this result is {top.get('month')} (₹{float(top.get('shipment_value') or 0):,.2f}).")
    if key == 'facility':
        busiest = max(rows, key=lambda r: int(r.get('shipments_handled') or 0))
        value_leader = max(rows, key=lambda r: float(r.get('total_shipment_value') or 0))
        return (f"{busiest.get('facility_name')} handles the most shipments ({int(busiest.get('shipments_handled') or 0)}). "
                f"The highest shipment value is recorded for {value_leader.get('facility_name')} (₹{float(value_leader.get('total_shipment_value') or 0):,.2f}).")
    if key == 'category':
        leader = max(rows, key=lambda r: float(r.get('cargo_line_value') or 0))
        in_transit = sum(int(r.get('in_transit_shipments') or 0) for r in rows)
        return (f"{leader.get('category_name')} leads cargo-line value at ₹{float(leader.get('cargo_line_value') or 0):,.2f}. "
                f"The result contains {in_transit} category-level in-transit shipment count(s); shipments with multiple categories may be counted in more than one category.")
    if key == 'delivery':
        counts = {'ON TIME': 0, 'LATE': 0, 'NOT DELIVERED': 0}
        for row in rows:
            result = row.get('delivery_performance')
            if result in counts:
                counts[result] += 1
        completed = counts['ON TIME'] + counts['LATE']
        pct = (100 * counts['ON TIME'] / completed) if completed else 0
        return (f"Delivery status: {counts['ON TIME']} on time, {counts['LATE']} late and {counts['NOT DELIVERED']} not delivered. "
                f"On-time rate among shipments with a delivery date: {pct:.1f}%.")
    return f'The query returned {len(rows)} row(s). Review the result table for details.'

@app.route('/analytics')
def analytics_page():
    # Intentionally do not execute analytics on page load: the user runs a report explicitly.
    return render_template('analytics.html', reports=ANALYTICS, details=ANALYTICS_DETAILS, selected='risk', page='analytics')

@app.route('/api/analytics', methods=['POST'])
def run_analytics():
    payload = request.get_json(silent=True) or {}
    key = payload.get('report')
    if key not in ANALYTICS:
        return jsonify({'error': 'Choose one of the available analytics reports.'}), 400
    title, sql = ANALYTICS[key]
    started = time.perf_counter()
    try:
        conn = get_conn()
        try:
            with conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute(sql)
                columns = [desc.name if hasattr(desc, 'name') else desc[0] for desc in cur.description]
                records = cur.fetchall()
        finally:
            conn.close()
        elapsed_ms = round((time.perf_counter() - started) * 1000, 2)
        rows = [{k: json_safe(v) for k, v in dict(row).items()} for row in records]
        insight = build_insight(key, rows)
        return jsonify({
            'report': key,
            'title': title,
            'business_question': ANALYTICS_DETAILS[key]['business_question'],
            'columns': columns,
            'rows': rows,
            'row_count': len(rows),
            'execution_ms': elapsed_ms,
            'insight': insight,
            'sql': sql.strip(),
            'executed_at': datetime.now().astimezone().isoformat(timespec='seconds'),
        })
    except Exception as e:
        app.logger.exception('Analytics query failed for report %s', key)
        return jsonify({'error': f'Query execution failed: {e}. Check the YugabyteDB connection and whether schema.sql has been run.'}), 500

@app.route('/health')
def health():
    try: return {'status':'ok','database':query('SELECT current_database() AS name, version() AS version')[0]},200
    except Exception as e: return {'status':'error','detail':str(e)},500

if __name__ == '__main__':
    app.run(host='127.0.0.1', port=int(os.getenv('PORT','5000')), debug=False)
