-- DA3: Cold Chain Logistics Monitoring & Traceability System
-- YugabyteDB YSQL (PostgreSQL-compatible). Run against a fresh demo database.
CREATE TABLE IF NOT EXISTS location (
  pincode VARCHAR(10) PRIMARY KEY, city VARCHAR(50) NOT NULL,
  state VARCHAR(50) NOT NULL, country VARCHAR(50) NOT NULL DEFAULT 'India'
);
CREATE TABLE IF NOT EXISTS cargo_category (
  category_id VARCHAR(10) PRIMARY KEY, category_name VARCHAR(50) NOT NULL UNIQUE,
  category_description VARCHAR(200), is_perishable CHAR(1) DEFAULT 'N' CHECK (is_perishable IN ('Y','N'))
);
CREATE TABLE IF NOT EXISTS threshold_profile (
  profile_id VARCHAR(10) PRIMARY KEY, profile_name VARCHAR(50) NOT NULL,
  description VARCHAR(200), temp_min NUMERIC(6,2), temp_max NUMERIC(6,2),
  humidity_min NUMERIC(6,2), humidity_max NUMERIC(6,2),
  CHECK (temp_min IS NULL OR temp_max IS NULL OR temp_max >= temp_min),
  CHECK (humidity_min IS NULL OR humidity_max IS NULL OR humidity_max >= humidity_min)
);
CREATE TABLE IF NOT EXISTS organisation (
  org_id VARCHAR(10) PRIMARY KEY, org_type VARCHAR(20) NOT NULL,
  contact_person VARCHAR(50), email VARCHAR(100), phone VARCHAR(20),
  address_line1 VARCHAR(100), pincode VARCHAR(10) REFERENCES location(pincode)
);
CREATE TABLE IF NOT EXISTS transport_unit (
  unit_id VARCHAR(10) PRIMARY KEY, unit_type VARCHAR(20) NOT NULL,
  vehicle_no VARCHAR(20) NOT NULL UNIQUE, capacity NUMERIC(10,2), fuel_type VARCHAR(20),
  make_model VARCHAR(50), assigned_driver VARCHAR(50), driver_contact VARCHAR(20),
  status VARCHAR(20) DEFAULT 'ACTIVE'
);
CREATE TABLE IF NOT EXISTS cargo (
  cargo_id VARCHAR(10) PRIMARY KEY, cargo_name VARCHAR(50) NOT NULL,
  description VARCHAR(200), unit_of_measure VARCHAR(20), weight NUMERIC(10,2), volume NUMERIC(10,2),
  shelf_life NUMERIC(5), is_hazardous CHAR(1) DEFAULT 'N', org_id VARCHAR(10) REFERENCES organisation(org_id),
  category_id VARCHAR(10) REFERENCES cargo_category(category_id), profile_id VARCHAR(10) REFERENCES threshold_profile(profile_id)
);
CREATE TABLE IF NOT EXISTS storage_facility (
  facility_id VARCHAR(10) PRIMARY KEY, facility_name VARCHAR(50) NOT NULL,
  facility_type VARCHAR(30), address_line1 VARCHAR(100), capacity NUMERIC(10,2),
  pincode VARCHAR(10) REFERENCES location(pincode)
);
CREATE TABLE IF NOT EXISTS shipment_order (
  shipment_id VARCHAR(10) PRIMARY KEY, order_date DATE NOT NULL DEFAULT CURRENT_DATE,
  required_date DATE, shipment_status VARCHAR(20) DEFAULT 'PENDING' CHECK (shipment_status IN ('PENDING','IN_TRANSIT','DELIVERED','CANCELLED')),
  order_type VARCHAR(20), priority VARCHAR(10), payment_terms VARCHAR(30), total_amount NUMERIC(12,2) DEFAULT 0,
  remarks VARCHAR(200), facility_id VARCHAR(10) REFERENCES storage_facility(facility_id),
  unit_id VARCHAR(10) REFERENCES transport_unit(unit_id), discount_applied NUMERIC(5,2) DEFAULT 0
);
CREATE TABLE IF NOT EXISTS shipment_cargo (
  shipment_cargo_id VARCHAR(10) PRIMARY KEY, shipment_id VARCHAR(10) REFERENCES shipment_order(shipment_id) ON DELETE CASCADE,
  cargo_id VARCHAR(10) REFERENCES cargo(cargo_id), quantity NUMERIC(10,2) NOT NULL CHECK (quantity > 0),
  unit_price NUMERIC(10,2), net_weight NUMERIC(10,2), remarks VARCHAR(200), UNIQUE(shipment_id,cargo_id)
);
CREATE TABLE IF NOT EXISTS monitoring_device (
  device_id VARCHAR(10) PRIMARY KEY, device_type VARCHAR(30), sensor_type VARCHAR(30), serial_no VARCHAR(30) UNIQUE,
  installation_date DATE, status VARCHAR(20) DEFAULT 'ACTIVE', unit_id VARCHAR(10) REFERENCES transport_unit(unit_id)
);
CREATE TABLE IF NOT EXISTS environmental_log (
  log_id VARCHAR(10) PRIMARY KEY, log_timestamp TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  temperature NUMERIC(6,2), humidity NUMERIC(6,2), pressure NUMERIC(8,2), gas_level NUMERIC(8,2),
  battery_level NUMERIC(5,2), signal_strength NUMERIC(5,2), location VARCHAR(100), remarks VARCHAR(200),
  device_id VARCHAR(10) REFERENCES monitoring_device(device_id), shipment_id VARCHAR(10) REFERENCES shipment_order(shipment_id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS receiver (
  receiver_contact VARCHAR(20) PRIMARY KEY, received_by VARCHAR(100) NOT NULL
);
CREATE TABLE IF NOT EXISTS delivery_record (
  delivery_id VARCHAR(10) PRIMARY KEY, delivery_date DATE, delivery_time VARCHAR(10),
  receiver_contact VARCHAR(20) REFERENCES receiver(receiver_contact), received_quantity NUMERIC(10,2),
  condition_on_arrival VARCHAR(50), delivery_status VARCHAR(20) DEFAULT 'PENDING', remarks VARCHAR(200),
  delivery_document_no VARCHAR(30), proof_of_delivery VARCHAR(100), notes VARCHAR(200),
  shipment_id VARCHAR(10) REFERENCES shipment_order(shipment_id)
);
CREATE TABLE IF NOT EXISTS compliance_audit (
  audit_id VARCHAR(20) PRIMARY KEY, audit_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  auditor_name VARCHAR(50), audit_type VARCHAR(30), compliance_status VARCHAR(20),
  non_conformities VARCHAR(200), corrective_action VARCHAR(200), audit_report_no VARCHAR(30),
  next_audit_date DATE, shipment_id VARCHAR(10) REFERENCES shipment_order(shipment_id)
);

-- Idempotent seed data: clear demo rows in dependency order, then insert.
DELETE FROM compliance_audit; DELETE FROM delivery_record; DELETE FROM environmental_log;
DELETE FROM shipment_cargo; DELETE FROM shipment_order; DELETE FROM cargo; DELETE FROM storage_facility;
DELETE FROM monitoring_device; DELETE FROM transport_unit; DELETE FROM organisation; DELETE FROM receiver;
DELETE FROM threshold_profile; DELETE FROM cargo_category; DELETE FROM location;
INSERT INTO location VALUES ('600001','Chennai','Tamil Nadu','India'),('400001','Mumbai','Maharashtra','India'),('560001','Bengaluru','Karnataka','India'),('110001','New Delhi','Delhi','India');
INSERT INTO cargo_category VALUES ('CAT01','Frozen Food','Frozen/chilled perishable food items','Y'),('CAT02','Pharmaceuticals','Temperature-sensitive medicines and vaccines','Y'),('CAT03','Electronics','Non-perishable electronic components','N');
INSERT INTO threshold_profile VALUES ('TP01','Frozen Food Profile','Safe range for frozen food',-18,-10,80,95),('TP02','Vaccine Profile','Cold chain range for vaccines',2,8,40,60),('TP03','Ambient Profile','General ambient cargo',10,30,20,80);
INSERT INTO organisation VALUES ('ORG01','SUPPLIER','Anand Traders','anand@traders.com','9111100001','12 Anna Salai','600001'),('ORG02','CARRIER','Speedy Logistics','ops@speedy.com','9111100002','45 Anna Nagar','600001'),('ORG03','WAREHOUSE','ColdStore Hub','info@coldstore.com','9111100003','7 MIDC Road','400001'),('ORG04','CONSIGNEE','FreshMart Retail','purchase@freshmart.com','9111100004','88 MG Road','560001');
INSERT INTO transport_unit VALUES ('TU01','TRUCK','TN01AB1234',5000,'DIESEL','Tata 1109','Ravi Kumar','9000011111','ACTIVE'),('TU02','REFRIGERATED_VAN','TN02CD5678',2000,'DIESEL','Ashok Leyland Reefer','Vijay S','9000022222','ACTIVE'),('TU03','CONTAINER','TN03EF9012',8000,'DIESEL','Volvo Container Truck','Karthik R','9000033333','ACTIVE');
INSERT INTO cargo VALUES ('C01','Frozen Peas','Frozen green peas, 1kg packs','KG',1000,1.2,180,'N','ORG01','CAT01','TP01'),('C02','Vaccine Vials','Temperature-sensitive vaccine vials','BOX',50,0.5,90,'Y','ORG01','CAT02','TP02'),('C03','Circuit Boards','PCB assemblies','UNIT',200,2,NULL,'N','ORG01','CAT03','TP03');
INSERT INTO storage_facility VALUES ('F01','Chennai Cold Warehouse','COLD_STORAGE','9 Ambattur Estate',50000,'600001'),('F02','Mumbai Distribution Hub','GENERAL','21 Andheri East',80000,'400001');
INSERT INTO shipment_order VALUES ('S01',DATE '2026-08-01',DATE '2026-08-05','IN_TRANSIT','SALE','HIGH','NET30',22000,'Frozen food delivery','F01','TU02',0),('S02',DATE '2026-08-03',DATE '2026-08-10','PENDING','SALE','MEDIUM','NET45',60000,'Vaccine batch shipment','F01','TU02',0),('S03',DATE '2026-08-04',DATE '2026-08-09','DELIVERED','SALE','LOW','ADVANCE',15000,'Electronics restock','F02','TU03',0),('S04',DATE '2026-09-02',DATE '2026-09-06','DELIVERED','SALE','HIGH','NET30',32000,'Chilled vaccine delivery','F01','TU02',0),('S05',DATE '2026-09-08',DATE '2026-09-13','IN_TRANSIT','SALE','MEDIUM','NET45',18000,'Produce delivery','F02','TU01',0);
INSERT INTO shipment_cargo VALUES ('SC01','S01','C01',500,20,600,'Batch 1'),('SC02','S02','C02',40,1200,20,'Cold chain critical'),('SC03','S03','C03',100,150,200,'Standard packing'),('SC04','S01','C02',10,1200,5,'Add-on vaccine crate'),('SC05','S04','C02',20,1400,10,'Vaccine lot B'),('SC06','S05','C01',300,18,360,'Fresh produce');
INSERT INTO monitoring_device VALUES ('MD01','TEMPERATURE_SENSOR','THERMISTOR','SN-T-001',DATE '2026-01-10','ACTIVE','TU02'),('MD02','HUMIDITY_SENSOR','CAPACITIVE','SN-H-001',DATE '2026-01-10','ACTIVE','TU02'),('MD03','MULTI_SENSOR','MULTI-IOT','SN-M-001',DATE '2026-02-01','ACTIVE','TU03'),('MD04','MULTI_SENSOR','MULTI-IOT','SN-M-002',DATE '2026-03-01','ACTIVE','TU01');
INSERT INTO environmental_log VALUES ('L01',TIMESTAMP '2026-08-02 08:00:00',-15,85,1000,2,90,80,'Chennai Highway','Normal reading','MD01','S01'),('L02',TIMESTAMP '2026-08-02 12:00:00',-5,85,1000,2,85,78,'Chennai Highway','Temperature rise breach','MD01','S01'),('L03',TIMESTAMP '2026-08-04 09:00:00',5,50,1000,1,95,90,'Mumbai Hub','Vaccine box normal','MD01','S02'),('L04',TIMESTAMP '2026-08-04 15:00:00',10,68,1010,1,60,70,'Enroute','Temperature breach for vaccine','MD02','S02'),('L05',TIMESTAMP '2026-09-03 09:00:00',6,50,1000,1,90,88,'Bengaluru Road','Within range','MD01','S04'),('L06',TIMESTAMP '2026-09-03 13:00:00',9,63,1005,1,88,82,'Highway checkpoint','High temperature','MD01','S04'),('L07',TIMESTAMP '2026-09-09 10:00:00',-14,88,990,1,80,75,'Mumbai Highway','Within frozen range','MD04','S05'),('L08',TIMESTAMP '2026-09-09 14:00:00',-8,89,990,1,78,72,'Mumbai Highway','Temperature above limit','MD04','S05'),('L09',TIMESTAMP '2026-09-10 09:00:00',20,45,1000,0,90,90,'Mumbai Hub','Ambient reading','MD03','S03');
INSERT INTO receiver VALUES ('9840011111','R. Suresh'),('9884022222','K. Priya'),('9900033333','M. Arjun');
INSERT INTO delivery_record VALUES ('D01',DATE '2026-08-09','14:30','9900033333',100,'GOOD','DELIVERED','Received in good condition','DOC-1001','POD-1001.pdf','No issues','S03'),('D02',DATE '2026-08-05','11:00','9840011111',500,'GOOD','DELIVERED','Minor delay','DOC-1002','POD-1002.pdf','Minor delay','S01'),('D03',DATE '2026-09-06','12:15','9884022222',20,'TEMP_REVIEW','DELIVERED','Temperature excursion reviewed','DOC-1003','POD-1003.pdf','QA notified','S04');
INSERT INTO compliance_audit VALUES ('AUD001',TIMESTAMP '2026-08-06 10:00:00','Faculty Auditor','MANUAL','COMPLIANT','None','NA','RPT-001',DATE '2026-11-06','S01'),('AUD002',TIMESTAMP '2026-08-06 11:00:00','Faculty Auditor','MANUAL','COMPLIANT','None','NA','RPT-002',DATE '2026-11-06','S03');
CREATE INDEX IF NOT EXISTS idx_env_shipment_time ON environmental_log(shipment_id, log_timestamp DESC);
CREATE INDEX IF NOT EXISTS idx_shipment_status_date ON shipment_order(shipment_status, order_date);
