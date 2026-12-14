-- CMP 320 Project - Fall 2026
-- HEM-Track: Hospital Equipment Maintenance Database

-- drops the old tables and views, so the script can be run again.
--

-- Drop old objects for convenience
BEGIN
   FOR v IN (SELECT view_name FROM user_views
             WHERE view_name IN ('V_EQUIPMENT_OVERVIEW','V_JOB_COST_SUMMARY')) LOOP
      EXECUTE IMMEDIATE 'DROP VIEW ' || v.view_name;
   END LOOP;
   FOR t IN (SELECT table_name FROM user_tables
             WHERE table_name IN ('PART_SOURCING','PART_MODEL','JOB_PART_CONSUMPTION',
                                  'WARRANTY_CONTRACT','MAINTENANCE_JOB',
                                  'USER_EQUIPMENT_OPERATION','AUDIT_LOG','USER_CONTACT',
                                  'VENDOR','SPARE_PART','EQUIPMENT','USERS',
                                  'TEMP_PRICE_IMPORT')) LOOP
      EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
   END LOOP;
END;
/


------------------------------------------------------------
-- CREATE TABLES
------------------------------------------------------------

CREATE TABLE USERS (
   User_ID      NUMBER(5)      CONSTRAINT pk_users PRIMARY KEY,
   First_Name   VARCHAR2(40)   NOT NULL,
   Last_Name    VARCHAR2(40)   NOT NULL,
   Email        VARCHAR2(100)  NOT NULL
                CONSTRAINT uq_users_email UNIQUE
                CONSTRAINT ck_users_email CHECK (Email LIKE '%_@_%._%'),
   Role         VARCHAR2(20)   DEFAULT 'Operator' NOT NULL
                CONSTRAINT ck_users_role
                CHECK (Role IN ('Administrator','Manager','Technician','Operator')),
   Manager_ID   NUMBER(5),
   CONSTRAINT fk_users_manager FOREIGN KEY (Manager_ID)
      REFERENCES USERS(User_ID) ON DELETE SET NULL,
   CONSTRAINT ck_users_not_own_mgr CHECK (Manager_ID IS NULL OR Manager_ID <> User_ID)
);

CREATE TABLE EQUIPMENT (
   Asset_ID       VARCHAR2(10)  CONSTRAINT pk_equipment PRIMARY KEY,
   Serial_Number  VARCHAR2(30)  NOT NULL
                  CONSTRAINT uq_equipment_serial UNIQUE,
   Building       VARCHAR2(40)  NOT NULL,
   Floor          NUMBER(2)     DEFAULT 0 NOT NULL
                  CONSTRAINT ck_equipment_floor CHECK (Floor BETWEEN -2 AND 20),
   Room           VARCHAR2(10)  NOT NULL,
   Purchase_Date  DATE          NOT NULL
);

CREATE TABLE SPARE_PART (
   Part_ID     VARCHAR2(10)   CONSTRAINT pk_spare_part PRIMARY KEY,
   Part_Name   VARCHAR2(60)   NOT NULL,
   Unit_Price  NUMBER(10,2)   NOT NULL
               CONSTRAINT ck_spare_part_price CHECK (Unit_Price > 0)
);

CREATE TABLE VENDOR (
   Vendor_ID      VARCHAR2(10)   CONSTRAINT pk_vendor PRIMARY KEY,
   Vendor_Name    VARCHAR2(60)   NOT NULL,
   Support_Email  VARCHAR2(100)  NOT NULL
                  CONSTRAINT uq_vendor_email UNIQUE
                  CONSTRAINT ck_vendor_email CHECK (Support_Email LIKE '%_@_%._%')
);

CREATE TABLE WARRANTY_CONTRACT (
   Contract_ID     VARCHAR2(10)   CONSTRAINT pk_warranty PRIMARY KEY,
   Provider_Name   VARCHAR2(60)   NOT NULL,
   Coverage_Terms  VARCHAR2(200),
   Expiry_Date     DATE           NOT NULL,
   Asset_ID        VARCHAR2(10)   NOT NULL
                   CONSTRAINT uq_warranty_asset UNIQUE,
   CONSTRAINT fk_warranty_equipment FOREIGN KEY (Asset_ID)
      REFERENCES EQUIPMENT(Asset_ID) ON DELETE CASCADE
);


CREATE TABLE MAINTENANCE_JOB (
   Job_ID      NUMBER(6)      CONSTRAINT pk_maintenance_job PRIMARY KEY,
   Job_Date    DATE           DEFAULT SYSDATE NOT NULL,
   Labor_Cost  NUMBER(10,2)   DEFAULT 0 NOT NULL
               CONSTRAINT ck_job_labor CHECK (Labor_Cost >= 0),
   User_ID     NUMBER(5)      NOT NULL,
   Asset_ID    VARCHAR2(10)   NOT NULL,
   CONSTRAINT fk_job_user FOREIGN KEY (User_ID)
      REFERENCES USERS(User_ID),
   CONSTRAINT fk_job_equipment FOREIGN KEY (Asset_ID)
      REFERENCES EQUIPMENT(Asset_ID)
);


CREATE TABLE AUDIT_LOG (
   User_ID             NUMBER(5)       NOT NULL,
   Log_Timestamp       TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,
   Action_Description  VARCHAR2(200)   NOT NULL,
   CONSTRAINT pk_audit_log PRIMARY KEY (User_ID, Log_Timestamp),
   CONSTRAINT fk_audit_user FOREIGN KEY (User_ID)
      REFERENCES USERS(User_ID) ON DELETE CASCADE
);


CREATE TABLE USER_CONTACT (
   User_ID         NUMBER(5)      NOT NULL,
   Contact_Number  VARCHAR2(20)   NOT NULL
                   CONSTRAINT ck_contact_format
                   CHECK (REGEXP_LIKE(Contact_Number, '^\+?[0-9 -]{7,20}$')),
   CONSTRAINT pk_user_contact PRIMARY KEY (User_ID, Contact_Number),
   CONSTRAINT fk_contact_user FOREIGN KEY (User_ID)
      REFERENCES USERS(User_ID) ON DELETE CASCADE
);

CREATE TABLE PART_MODEL (
   Part_ID           VARCHAR2(10)  NOT NULL,
   Compatible_Model  VARCHAR2(60)  NOT NULL,
   CONSTRAINT pk_part_model PRIMARY KEY (Part_ID, Compatible_Model),
   CONSTRAINT fk_part_model_part FOREIGN KEY (Part_ID)
      REFERENCES SPARE_PART(Part_ID) ON DELETE CASCADE
);


CREATE TABLE USER_EQUIPMENT_OPERATION (
   User_ID   NUMBER(5)     NOT NULL,
   Asset_ID  VARCHAR2(10)  NOT NULL,
   CONSTRAINT pk_user_equipment_op PRIMARY KEY (User_ID, Asset_ID),
   CONSTRAINT fk_ueo_user FOREIGN KEY (User_ID)
      REFERENCES USERS(User_ID) ON DELETE CASCADE,
   CONSTRAINT fk_ueo_equipment FOREIGN KEY (Asset_ID)
      REFERENCES EQUIPMENT(Asset_ID) ON DELETE CASCADE
);


CREATE TABLE JOB_PART_CONSUMPTION (
   Job_ID   NUMBER(6)     NOT NULL,
   Part_ID  VARCHAR2(10)  NOT NULL,
   CONSTRAINT pk_job_part PRIMARY KEY (Job_ID, Part_ID),
   CONSTRAINT fk_jpc_job FOREIGN KEY (Job_ID)
      REFERENCES MAINTENANCE_JOB(Job_ID) ON DELETE CASCADE,
   CONSTRAINT fk_jpc_part FOREIGN KEY (Part_ID)
      REFERENCES SPARE_PART(Part_ID)
);


CREATE TABLE PART_SOURCING (
   Vendor_ID  VARCHAR2(10)  NOT NULL,
   Part_ID    VARCHAR2(10)  NOT NULL,
   Asset_ID   VARCHAR2(10)  NOT NULL,
   CONSTRAINT pk_part_sourcing PRIMARY KEY (Vendor_ID, Part_ID, Asset_ID),
   CONSTRAINT fk_ps_vendor FOREIGN KEY (Vendor_ID)
      REFERENCES VENDOR(Vendor_ID) ON DELETE CASCADE,
   CONSTRAINT fk_ps_part FOREIGN KEY (Part_ID)
      REFERENCES SPARE_PART(Part_ID) ON DELETE CASCADE,
   CONSTRAINT fk_ps_equipment FOREIGN KEY (Asset_ID)
      REFERENCES EQUIPMENT(Asset_ID) ON DELETE CASCADE
);


------------------------------------------------------------
-- ALTER TABLE
------------------------------------------------------------

-- Model name was missing from EQUIPMENT; we need it to find compatible parts
ALTER TABLE EQUIPMENT ADD (Model_Name VARCHAR2(60));

-- A job can use more than one unit of the same part
ALTER TABLE JOB_PART_CONSUMPTION ADD (
   Quantity NUMBER(4) DEFAULT 1 NOT NULL
            CONSTRAINT ck_jpc_quantity CHECK (Quantity > 0)
);

-- Indexes on the job FKs since they are used in most joins
CREATE INDEX ix_job_asset ON MAINTENANCE_JOB(Asset_ID);
CREATE INDEX ix_job_user  ON MAINTENANCE_JOB(User_ID);


------------------------------------------------------------
-- DROP (test table)
------------------------------------------------------------

-- Temporary table for importing vendor price lists, dropped after testing
CREATE TABLE TEMP_PRICE_IMPORT (
   Part_ID    VARCHAR2(10),
   New_Price  NUMBER(10,2)
);
INSERT INTO TEMP_PRICE_IMPORT VALUES ('SP-301', 90.00);
SELECT * FROM TEMP_PRICE_IMPORT;
DROP TABLE TEMP_PRICE_IMPORT PURGE;


------------------------------------------------------------
-- SAMPLE DATA
------------------------------------------------------------

-- synthetic data created by using Google Gemini
INSERT INTO USERS VALUES (1,  'Omar',    'Haddad',   'omar.haddad@hemtrack.example.ae',   'Administrator', NULL);
INSERT INTO USERS VALUES (2,  'Layla',   'Mansour',  'layla.mansour@hemtrack.example.ae', 'Manager',       1);
INSERT INTO USERS VALUES (3,  'Karim',   'Farouk',   'karim.farouk@hemtrack.example.ae',  'Manager',       1);
INSERT INTO USERS VALUES (4,  'Sara',    'Nasser',   'sara.nasser@hemtrack.example.ae',   'Technician',    2);
INSERT INTO USERS VALUES (5,  'Yousef',  'Khalil',   'yousef.khalil@hemtrack.example.ae', 'Technician',    2);
INSERT INTO USERS VALUES (6,  'Mariam',  'Saleh',    'mariam.saleh@hemtrack.example.ae',  'Technician',    3);
INSERT INTO USERS VALUES (7,  'Hassan',  'Darwish',  'hassan.darwish@hemtrack.example.ae','Technician',    3);
INSERT INTO USERS VALUES (8,  'Noura',   'Aziz',     'noura.aziz@hemtrack.example.ae',    'Technician',    2);
INSERT INTO USERS VALUES (9,  'Rami',    'Qasim',    'rami.qasim@hemtrack.example.ae',    'Operator',      2);
INSERT INTO USERS VALUES (10, 'Dana',    'Fares',    'dana.fares@hemtrack.example.ae',    'Operator',      3);
INSERT INTO USERS VALUES (11, 'Tariq',   'Ibrahim',  'tariq.ibrahim@hemtrack.example.ae', 'Operator',      3);
INSERT INTO USERS VALUES (12, 'Huda',    'Rahman',   'huda.rahman@hemtrack.example.ae',   'Operator',      2);

INSERT INTO USER_CONTACT VALUES (1,  '+971-50-1000001');
INSERT INTO USER_CONTACT VALUES (1,  '+971-6-5150001');
INSERT INTO USER_CONTACT VALUES (2,  '+971-50-1000002');
INSERT INTO USER_CONTACT VALUES (3,  '+971-55-1000003');
INSERT INTO USER_CONTACT VALUES (3,  '+971-6-5150003');
INSERT INTO USER_CONTACT VALUES (4,  '+971-56-1000004');
INSERT INTO USER_CONTACT VALUES (5,  '+971-50-1000005');
INSERT INTO USER_CONTACT VALUES (5,  '+971-52-2000005');
INSERT INTO USER_CONTACT VALUES (6,  '+971-55-1000006');
INSERT INTO USER_CONTACT VALUES (7,  '+971-56-1000007');
INSERT INTO USER_CONTACT VALUES (8,  '+971-50-1000008');
INSERT INTO USER_CONTACT VALUES (9,  '+971-52-1000009');
INSERT INTO USER_CONTACT VALUES (10, '+971-55-1000010');
INSERT INTO USER_CONTACT VALUES (11, '+971-50-1000011');
INSERT INTO USER_CONTACT VALUES (12, '+971-56-1000012');
INSERT INTO USER_CONTACT VALUES (12, '+971-6-5150012');

INSERT INTO EQUIPMENT VALUES ('EQ-1001', 'PHX-XLP-19-0001',  'Emergency Wing',    1, 'ER-101',  DATE '2019-03-15', 'Philips HeartStart XL+');
INSERT INTO EQUIPMENT VALUES ('EQ-1002', 'PHX-XLP-19-0002',  'Emergency Wing',    2, 'ER-204',  DATE '2019-03-15', 'Philips HeartStart XL+');
INSERT INTO EQUIPMENT VALUES ('EQ-1003', 'SYS-XN550-20-7781','Outpatient Clinic', 0, 'OP-010',  DATE '2020-09-01', 'Sysmex XN-550');
INSERT INTO EQUIPMENT VALUES ('EQ-1004', 'SYS-XN550-21-8120','Laboratory Wing',   1, 'LAB-112', DATE '2021-01-20', 'Sysmex XN-550');
INSERT INTO EQUIPMENT VALUES ('EQ-1005', 'DRG-V500-16-0455', 'Surgical Wing',     3, 'OR-305',  DATE '2016-06-10', 'Drager Evita V500');
INSERT INTO EQUIPMENT VALUES ('EQ-1006', 'DRG-V500-17-0611', 'ICU Wing',          2, 'ICU-220', DATE '2017-05-05', 'Drager Evita V500');
INSERT INTO EQUIPMENT VALUES ('EQ-1007', 'FRK-AGVP-22-3301', 'ICU Wing',          1, 'ICU-115', DATE '2022-02-14', 'Fresenius Agilia VP');
INSERT INTO EQUIPMENT VALUES ('EQ-1008', 'FRK-AGVP-22-3302', 'ICU Wing',          1, 'ICU-115', DATE '2022-02-14', 'Fresenius Agilia VP');
INSERT INTO EQUIPMENT VALUES ('EQ-1009', 'PHM-MX450-21-5540','Outpatient Clinic', 1, 'OP-120',  DATE '2021-08-30', 'Philips IntelliVue MX450');
INSERT INTO EQUIPMENT VALUES ('EQ-1010', 'PHM-MX450-23-6012','Emergency Wing',    3, 'ER-310',  DATE '2023-01-10', 'Philips IntelliVue MX450');
INSERT INTO EQUIPMENT VALUES ('EQ-1011', 'STR-A400-20-0091', 'Laboratory Wing',   0, 'LAB-005', DATE '2020-11-11', 'Steris Amsco 400');
INSERT INTO EQUIPMENT VALUES ('EQ-1012', 'STR-A400-25-0144', 'Surgical Wing',     0, 'OR-002',  DATE '2025-04-01', 'Steris Amsco 400');

-- Warranties (the two ventilators EQ-1005 and EQ-1006 have none)
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2001', 'Philips Healthcare Care', 'Parts and labor, on-site next business day',       DATE '2022-03-15', 'EQ-1001');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2002', 'Philips Healthcare Care', 'Extended 8-year parts, labor and battery cover',   DATE '2027-03-15', 'EQ-1002');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2003', 'Sysmex Service',          'Parts only, return-to-depot',                      DATE '2023-09-01', 'EQ-1003');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2004', 'Sysmex Service',          'Parts and labor, on-site 4-hour response',         DATE '2026-12-31', 'EQ-1004');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2005', 'Fresenius Kabi Service',  'Annual calibration and repair, 5 years',           DATE '2027-02-14', 'EQ-1007');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2006', 'Fresenius Kabi Service',  'Annual calibration and repair, 5 years',           DATE '2027-02-14', 'EQ-1008');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2007', 'Philips Healthcare Care', 'Parts and labor, next business day',               DATE '2024-08-30', 'EQ-1009');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2008', 'Philips Healthcare Care', 'Premium cover, accidental damage included',        DATE '2028-01-10', 'EQ-1010');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2009', 'Steris ProCare',          '8x5 next business day parts replacement',          DATE '2025-11-11', 'EQ-1011');
INSERT INTO WARRANTY_CONTRACT VALUES ('WC-2010', 'Steris ProCare',          '24x7 4-hour response, validation included',        DATE '2030-04-01', 'EQ-1012');

-- Spare parts
INSERT INTO SPARE_PART VALUES ('SP-301', 'Defibrillator Battery Pack',     85.00);
INSERT INTO SPARE_PART VALUES ('SP-302', 'Defibrillator Paddle Set',      120.00);
INSERT INTO SPARE_PART VALUES ('SP-303', 'Analyzer Reagent Tubing Kit',   310.00);
INSERT INTO SPARE_PART VALUES ('SP-304', 'Analyzer Aspiration Probe',     650.00);
INSERT INTO SPARE_PART VALUES ('SP-305', 'Ventilator Expiratory Filter',   95.00);
INSERT INTO SPARE_PART VALUES ('SP-306', 'Ventilator HEPA Filter Set',     60.00);
INSERT INTO SPARE_PART VALUES ('SP-307', 'Ventilator O2 Sensor Cell',     420.00);
INSERT INTO SPARE_PART VALUES ('SP-308', 'Infusion Pump Door Assembly',   180.00);
INSERT INTO SPARE_PART VALUES ('SP-309', 'Infusion Pump Battery Module',  240.00);
INSERT INTO SPARE_PART VALUES ('SP-310', 'Monitor Power Supply Board',    210.00);
INSERT INTO SPARE_PART VALUES ('SP-311', 'SpO2 Sensor Cable',             190.00);
INSERT INTO SPARE_PART VALUES ('SP-312', 'Sterilizer Door Gasket',        350.00);

INSERT INTO PART_MODEL VALUES ('SP-301', 'Philips HeartStart XL+');
INSERT INTO PART_MODEL VALUES ('SP-301', 'Philips HeartStart MRx');
INSERT INTO PART_MODEL VALUES ('SP-302', 'Philips HeartStart XL+');
INSERT INTO PART_MODEL VALUES ('SP-303', 'Sysmex XN-550');
INSERT INTO PART_MODEL VALUES ('SP-303', 'Sysmex XN-350');
INSERT INTO PART_MODEL VALUES ('SP-304', 'Sysmex XN-550');
INSERT INTO PART_MODEL VALUES ('SP-305', 'Drager Evita V500');
INSERT INTO PART_MODEL VALUES ('SP-305', 'Drager Evita V800');
INSERT INTO PART_MODEL VALUES ('SP-306', 'Drager Evita V500');
INSERT INTO PART_MODEL VALUES ('SP-307', 'Drager Evita V500');
INSERT INTO PART_MODEL VALUES ('SP-307', 'Drager Evita V800');
INSERT INTO PART_MODEL VALUES ('SP-308', 'Fresenius Agilia VP');
INSERT INTO PART_MODEL VALUES ('SP-308', 'Fresenius Agilia SP');
INSERT INTO PART_MODEL VALUES ('SP-309', 'Fresenius Agilia VP');
INSERT INTO PART_MODEL VALUES ('SP-310', 'Philips IntelliVue MX450');
INSERT INTO PART_MODEL VALUES ('SP-311', 'Philips IntelliVue MX450');
INSERT INTO PART_MODEL VALUES ('SP-311', 'Philips IntelliVue MX550');
INSERT INTO PART_MODEL VALUES ('SP-312', 'Steris Amsco 400');
INSERT INTO PART_MODEL VALUES ('SP-312', 'Steris Amsco 600');

INSERT INTO VENDOR VALUES ('V-01', 'Gulf Medical Supplies',       'support@gulfmedical.example.ae');
INSERT INTO VENDOR VALUES ('V-02', 'Emirates Biomedical Trading', 'help@emiratesbiomed.example.ae');
INSERT INTO VENDOR VALUES ('V-03', 'Al Noor Medical Electronics', 'service@alnoor-medical.example.ae');
INSERT INTO VENDOR VALUES ('V-04', 'Desert Respiratory Care',     'support@desertrespiratory.example.ae');
INSERT INTO VENDOR VALUES ('V-05', 'ProCare Infusion Systems',    'care@procareinfusion.example.ae');
INSERT INTO VENDOR VALUES ('V-06', 'SterilTech Distribution',     'service@steriltech.example.ae');
INSERT INTO VENDOR VALUES ('V-07', 'Sharjah Lab Solutions',       'support@shjlab.example.ae');
INSERT INTO VENDOR VALUES ('V-08', 'Falcon Medical Spares',       'orders@falconmedical.example.ae');
INSERT INTO VENDOR VALUES ('V-09', 'CardioServ Middle East',      'support@cardioserv.example.ae');
INSERT INTO VENDOR VALUES ('V-10', 'Coastal Healthcare Supply',   'service@coastalhealth.example.ae');

-- Who operates which device
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (9,  'EQ-1001');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (9,  'EQ-1002');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (9,  'EQ-1010');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (10, 'EQ-1005');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (10, 'EQ-1007');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (10, 'EQ-1008');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (11, 'EQ-1003');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (11, 'EQ-1004');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (11, 'EQ-1009');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (12, 'EQ-1006');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (12, 'EQ-1011');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (12, 'EQ-1012');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (4,  'EQ-1007');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (5,  'EQ-1001');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (6,  'EQ-1005');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (7,  'EQ-1011');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (2,  'EQ-1004');
INSERT INTO USER_EQUIPMENT_OPERATION VALUES (3,  'EQ-1009');

INSERT INTO MAINTENANCE_JOB VALUES (5001, DATE '2025-01-12', 150.00, 5, 'EQ-1001');
INSERT INTO MAINTENANCE_JOB VALUES (5002, DATE '2025-02-03', 200.00, 6, 'EQ-1005');
INSERT INTO MAINTENANCE_JOB VALUES (5003, DATE '2025-03-18', 120.00, 4, 'EQ-1003');
INSERT INTO MAINTENANCE_JOB VALUES (5004, DATE '2025-04-22', 350.00, 6, 'EQ-1006');
INSERT INTO MAINTENANCE_JOB VALUES (5005, DATE '2025-05-09',  90.00, 4, 'EQ-1007');
INSERT INTO MAINTENANCE_JOB VALUES (5006, DATE '2025-06-15', 400.00, 7, 'EQ-1005');
INSERT INTO MAINTENANCE_JOB VALUES (5007, DATE '2025-07-01',  80.00, 5, 'EQ-1009');
INSERT INTO MAINTENANCE_JOB VALUES (5008, DATE '2025-08-19', 110.00, 7, 'EQ-1011');
INSERT INTO MAINTENANCE_JOB VALUES (5009, DATE '2025-09-25', 250.00, 6, 'EQ-1006');
INSERT INTO MAINTENANCE_JOB VALUES (5010, DATE '2025-10-30',  75.00, 4, 'EQ-1004');
INSERT INTO MAINTENANCE_JOB VALUES (5011, DATE '2026-01-14', 180.00, 5, 'EQ-1002');
INSERT INTO MAINTENANCE_JOB VALUES (5012, DATE '2026-03-08', 300.00, 6, 'EQ-1005');
INSERT INTO MAINTENANCE_JOB VALUES (5013, DATE '2026-05-21', 130.00, 7, 'EQ-1010');
INSERT INTO MAINTENANCE_JOB VALUES (5014, DATE '2026-07-11',  95.00, 4, 'EQ-1008');
INSERT INTO MAINTENANCE_JOB VALUES (5015, DATE '2026-09-02', 160.00, 3, 'EQ-1003');

INSERT INTO JOB_PART_CONSUMPTION VALUES (5001, 'SP-301', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5002, 'SP-305', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5002, 'SP-306', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5003, 'SP-303', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5004, 'SP-307', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5004, 'SP-306', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5005, 'SP-308', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5006, 'SP-305', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5006, 'SP-307', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5006, 'SP-306', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5007, 'SP-310', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5008, 'SP-312', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5009, 'SP-306', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5010, 'SP-303', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5010, 'SP-304', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5011, 'SP-302', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5011, 'SP-301', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5012, 'SP-307', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5013, 'SP-311', 2);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5014, 'SP-309', 1);
INSERT INTO JOB_PART_CONSUMPTION VALUES (5015, 'SP-304', 1);

INSERT INTO PART_SOURCING VALUES ('V-09', 'SP-301', 'EQ-1001');
INSERT INTO PART_SOURCING VALUES ('V-09', 'SP-301', 'EQ-1002');
INSERT INTO PART_SOURCING VALUES ('V-09', 'SP-302', 'EQ-1002');
INSERT INTO PART_SOURCING VALUES ('V-07', 'SP-303', 'EQ-1003');
INSERT INTO PART_SOURCING VALUES ('V-07', 'SP-303', 'EQ-1004');
INSERT INTO PART_SOURCING VALUES ('V-07', 'SP-304', 'EQ-1003');
INSERT INTO PART_SOURCING VALUES ('V-01', 'SP-304', 'EQ-1004');
INSERT INTO PART_SOURCING VALUES ('V-04', 'SP-305', 'EQ-1005');
INSERT INTO PART_SOURCING VALUES ('V-08', 'SP-305', 'EQ-1006');
INSERT INTO PART_SOURCING VALUES ('V-04', 'SP-306', 'EQ-1006');
INSERT INTO PART_SOURCING VALUES ('V-04', 'SP-307', 'EQ-1005');
INSERT INTO PART_SOURCING VALUES ('V-10', 'SP-307', 'EQ-1006');
INSERT INTO PART_SOURCING VALUES ('V-05', 'SP-308', 'EQ-1007');
INSERT INTO PART_SOURCING VALUES ('V-05', 'SP-309', 'EQ-1008');
INSERT INTO PART_SOURCING VALUES ('V-03', 'SP-310', 'EQ-1009');
INSERT INTO PART_SOURCING VALUES ('V-03', 'SP-311', 'EQ-1009');
INSERT INTO PART_SOURCING VALUES ('V-01', 'SP-311', 'EQ-1010');
INSERT INTO PART_SOURCING VALUES ('V-06', 'SP-312', 'EQ-1011');
INSERT INTO PART_SOURCING VALUES ('V-06', 'SP-312', 'EQ-1012');

INSERT INTO AUDIT_LOG VALUES (1, TIMESTAMP '2025-01-05 08:30:00', 'Created user accounts for biomedical engineering team');
INSERT INTO AUDIT_LOG VALUES (1, TIMESTAMP '2025-04-02 10:12:45', 'Registered new sterilizer EQ-1012 in Surgical Wing');
INSERT INTO AUDIT_LOG VALUES (2, TIMESTAMP '2025-01-12 09:00:10', 'Assigned job 5001 to technician 5');
INSERT INTO AUDIT_LOG VALUES (2, TIMESTAMP '2025-10-30 14:22:03', 'Approved labor cost for job 5010');
INSERT INTO AUDIT_LOG VALUES (3, TIMESTAMP '2025-02-03 07:45:00', 'Assigned job 5002 to technician 6');
INSERT INTO AUDIT_LOG VALUES (3, TIMESTAMP '2026-09-02 11:05:30', 'Logged job 5015 for EQ-1003');
INSERT INTO AUDIT_LOG VALUES (4, TIMESTAMP '2025-03-18 13:40:00', 'Completed job 5003 - replaced reagent tubing');
INSERT INTO AUDIT_LOG VALUES (5, TIMESTAMP '2025-01-12 16:15:20', 'Completed job 5001 - replaced defibrillator battery');
INSERT INTO AUDIT_LOG VALUES (5, TIMESTAMP '2026-01-14 12:00:00', 'Completed job 5011 on EQ-1002');
INSERT INTO AUDIT_LOG VALUES (6, TIMESTAMP '2025-04-22 15:30:00', 'Replaced O2 sensor cell on ventilator EQ-1006');
INSERT INTO AUDIT_LOG VALUES (6, TIMESTAMP '2026-03-08 10:10:10', 'Completed job 5012 on EQ-1005');
INSERT INTO AUDIT_LOG VALUES (7, TIMESTAMP '2025-08-19 09:25:00', 'Replaced door gaskets on sterilizer EQ-1011');
INSERT INTO AUDIT_LOG VALUES (9, TIMESTAMP '2025-12-01 08:05:00', 'Reported defibrillator self-test failure in ER-204');
INSERT INTO AUDIT_LOG VALUES (10, TIMESTAMP '2026-02-20 11:45:00', 'Reported ventilator alarm fault in OR-305');
INSERT INTO AUDIT_LOG VALUES (11, TIMESTAMP '2026-08-28 15:00:00', 'Reported sample probe clog on EQ-1003');

COMMIT;


------------------------------------------------------------
-- these were done by us

-- New technician joins Karim's team
INSERT INTO USERS (User_ID, First_Name, Last_Name, Email, Role, Manager_ID)
VALUES (13, 'Fatima', 'Zayed', 'fatima.zayed@hemtrack.example.ae', 'Technician', 3);
INSERT INTO USER_CONTACT VALUES (13, '+971-50-1000013');

-- New job on the sterilizer in the Surgical Wing.
-- Job_Date and Quantity are left out so the defaults are used.
INSERT INTO MAINTENANCE_JOB (Job_ID, Labor_Cost, User_ID, Asset_ID)
VALUES (5016, 140.00, 13, 'EQ-1012');
INSERT INTO JOB_PART_CONSUMPTION (Job_ID, Part_ID) VALUES (5016, 'SP-312');

-- Audit entry, timestamp filled in by default
INSERT INTO AUDIT_LOG (User_ID, Action_Description)
VALUES (3, 'Assigned job 5016 to new technician 13');

-- Supplier raised ventilator part prices by 8%
UPDATE SPARE_PART
SET    Unit_Price = ROUND(Unit_Price * 1.08, 2)
WHERE  Part_ID IN (SELECT Part_ID FROM PART_MODEL WHERE Compatible_Model LIKE 'Drager%');

-- Warranty on defibrillator EQ-1001 renewed for 2 more years
UPDATE WARRANTY_CONTRACT
SET    Expiry_Date    = ADD_MONTHS(DATE '2026-11-01', 24),
       Coverage_Terms = 'Renewed: parts and labor, on-site next business day'
WHERE  Asset_ID = 'EQ-1001';

-- Noura moves to Karim's team
UPDATE USERS SET Manager_ID = 3 WHERE User_ID = 8;

-- Yousef no longer uses his second number
DELETE FROM USER_CONTACT
WHERE  User_ID = 5 AND Contact_Number = '+971-52-2000005';

-- Job 5016 was entered by mistake. Its row in JOB_PART_CONSUMPTION
-- is deleted too because of ON DELETE CASCADE.
DELETE FROM MAINTENANCE_JOB WHERE Job_ID = 5016;

-- Fatima leaves before doing any jobs, her phone number goes with her.
DELETE FROM AUDIT_LOG WHERE Action_Description LIKE '%technician 13%';
DELETE FROM USERS WHERE User_ID = 13;
-- DELETE FROM USERS WHERE User_ID = 6;

COMMIT;


------------------------------------------------------------
-- VIEWS
------------------------------------------------------------

-- One row per device: age, warranty status and number of jobs.
-- Left join so devices without a warranty still show up.
CREATE OR REPLACE VIEW V_EQUIPMENT_OVERVIEW AS
SELECT e.Asset_ID,
       e.Model_Name,
       e.Serial_Number,
       e.Building,
       e.Floor,
       e.Room,
       e.Purchase_Date,
       TRUNC(MONTHS_BETWEEN(SYSDATE, e.Purchase_Date) / 12) AS Age_In_Years,
       w.Provider_Name,
       w.Expiry_Date,
       CASE
          WHEN w.Contract_ID IS NULL THEN 'No Warranty'
          WHEN w.Expiry_Date >= TRUNC(SYSDATE) THEN 'Active'
          ELSE 'Expired'
       END AS Warranty_Status,
       (SELECT COUNT(*) FROM MAINTENANCE_JOB j
        WHERE  j.Asset_ID = e.Asset_ID) AS Job_Count
FROM   EQUIPMENT e
       LEFT OUTER JOIN WARRANTY_CONTRACT w ON w.Asset_ID = e.Asset_ID;

-- One row per job: parts cost and total cost (labor + parts)
CREATE OR REPLACE VIEW V_JOB_COST_SUMMARY AS
SELECT j.Job_ID,
       j.Job_Date,
       j.Asset_ID,
       e.Model_Name,
       e.Building,
       u.User_ID AS Technician_ID,
       u.First_Name || ' ' || u.Last_Name AS Technician_Name,
       j.Labor_Cost,
       NVL(SUM(c.Quantity * p.Unit_Price), 0) AS Parts_Cost,
       j.Labor_Cost + NVL(SUM(c.Quantity * p.Unit_Price), 0) AS Total_Cost
FROM   MAINTENANCE_JOB j
       JOIN USERS u      ON u.User_ID  = j.User_ID
       JOIN EQUIPMENT e  ON e.Asset_ID = j.Asset_ID
       LEFT JOIN JOB_PART_CONSUMPTION c ON c.Job_ID  = j.Job_ID
       LEFT JOIN SPARE_PART p           ON p.Part_ID = c.Part_ID
GROUP BY j.Job_ID, j.Job_Date, j.Asset_ID, e.Model_Name, e.Building,
         u.User_ID, u.First_Name, u.Last_Name, j.Labor_Cost;


------------------------------------------------------------
-- Queries on the views
------------------------------------------------------------

-- Equipment older than 5 years whose warranty is no longer active
--    (replacement / service-contract candidates)
SELECT Asset_ID, Model_Name, Building, Age_In_Years, Warranty_Status, Job_Count
FROM   V_EQUIPMENT_OVERVIEW
WHERE  Age_In_Years >= 5
AND    Warranty_Status <> 'Active'
ORDER BY Age_In_Years DESC;

-- Number of assets per warranty status
SELECT Warranty_Status, COUNT(*) AS Num_Assets
FROM   V_EQUIPMENT_OVERVIEW
GROUP BY Warranty_Status;

-- Top 5 most expensive maintenance jobs
SELECT Job_ID, Job_Date, Model_Name, Technician_Name, Labor_Cost, Parts_Cost, Total_Cost
FROM   V_JOB_COST_SUMMARY
ORDER BY Total_Cost DESC
FETCH FIRST 5 ROWS ONLY;

-- Maintenance spending per building
SELECT Building, COUNT(*) AS Jobs, SUM(Total_Cost) AS Total_Spent
FROM   V_JOB_COST_SUMMARY
GROUP BY Building
ORDER BY Total_Spent DESC;

------------------------------------------------------------
-- All queries we did on the dataset

-- Q1: High-cost labor jobs (> 150 AED) carried out since June 2025
SELECT Job_ID, Job_Date, Labor_Cost, Asset_ID
FROM   MAINTENANCE_JOB
WHERE  Labor_Cost > 150
AND    Job_Date >= DATE '2025-06-01'
ORDER BY Labor_Cost DESC;

-- Q2: All filter-type spare parts
SELECT Part_ID, Part_Name, Unit_Price
FROM   SPARE_PART
WHERE  Part_Name LIKE '%Filter%'
ORDER BY Part_Name;

-- Q3: Equipment located in the two critical-care buildings (Emergency and ICU)
SELECT Asset_ID, Model_Name, Building, Floor, Room
FROM   EQUIPMENT
WHERE  Building IN ('Emergency Wing', 'ICU Wing')
ORDER BY Building, Floor, Room;

-- Q4: Jobs performed during calendar year 2025
SELECT Job_ID, Job_Date, Labor_Cost
FROM   MAINTENANCE_JOB
WHERE  Job_Date BETWEEN DATE '2025-01-01' AND DATE '2025-12-31'
ORDER BY Job_Date;

-- Q5: Top-level staff with no manager
SELECT User_ID, First_Name, Last_Name, Role
FROM   USERS
WHERE  Manager_ID IS NULL;

-- Q6: Contracts that have documented coverage terms
SELECT Contract_ID, Provider_Name, Coverage_Terms
FROM   WARRANTY_CONTRACT
WHERE  Coverage_Terms IS NOT NULL
ORDER BY Provider_Name;


-- Q7: Spare-part prices including UAE 5% VAT
SELECT Part_ID,
       Part_Name,
       Unit_Price                    AS Price_Excl_VAT,
       ROUND(Unit_Price * 1.05, 2)   AS Price_Incl_VAT
FROM   SPARE_PART
ORDER BY Price_Incl_VAT DESC;

-- Q8: Days remaining on each warranty (negative = already expired)
SELECT Contract_ID,
       Asset_ID,
       Expiry_Date,
       Expiry_Date - TRUNC(SYSDATE) AS Days_Remaining
FROM   WARRANTY_CONTRACT
ORDER BY Days_Remaining;


-- Q9: Each job with the technician who performed it
SELECT j.Job_ID, j.Job_Date,
       u.First_Name || ' ' || u.Last_Name AS Technician,
       j.Asset_ID, j.Labor_Cost
FROM   MAINTENANCE_JOB j
       INNER JOIN USERS u ON j.User_ID = u.User_ID
ORDER BY j.Job_Date;

-- Q10: Equipment with its warranty contract
SELECT Asset_ID, Model_Name, Contract_ID, Provider_Name, Expiry_Date
FROM   EQUIPMENT NATURAL JOIN WARRANTY_CONTRACT
ORDER BY Asset_ID;

-- Q11: ALL equipment, including assets with no warranty
SELECT e.Asset_ID, e.Model_Name,
       NVL(w.Provider_Name, '-- none --') AS Warranty_Provider,
       w.Expiry_Date
FROM   EQUIPMENT e
       LEFT OUTER JOIN WARRANTY_CONTRACT w ON e.Asset_ID = w.Asset_ID
ORDER BY e.Asset_ID;

-- Q12: Workload of every technician, including technicians with no jobs
--    yet
SELECT u.User_ID, u.First_Name || ' ' || u.Last_Name AS Technician,
       COUNT(j.Job_ID) AS Jobs_Done
FROM   USERS u
       LEFT OUTER JOIN MAINTENANCE_JOB j ON u.User_ID = j.User_ID
WHERE  u.Role = 'Technician'
GROUP BY u.User_ID, u.First_Name, u.Last_Name
ORDER BY Jobs_Done DESC;

-- Q13: Every staff member with the name of their manager
SELECT s.User_ID,
       s.First_Name || ' ' || s.Last_Name AS Staff_Member,
       s.Role,
       m.First_Name || ' ' || m.Last_Name AS Manager
FROM   USERS s
       JOIN USERS m ON s.Manager_ID = m.User_ID
ORDER BY Manager, s.Role;

-- Q14: Itemised parts report for every job
SELECT j.Job_ID, j.Job_Date,
       u.First_Name || ' ' || u.Last_Name AS Technician,
       e.Model_Name, e.Building,
       p.Part_Name, c.Quantity, p.Unit_Price,
       c.Quantity * p.Unit_Price          AS Line_Total
FROM   MAINTENANCE_JOB j
       JOIN USERS u                  ON u.User_ID  = j.User_ID
       JOIN EQUIPMENT e              ON e.Asset_ID = j.Asset_ID
       JOIN JOB_PART_CONSUMPTION c   ON c.Job_ID   = j.Job_ID
       JOIN SPARE_PART p             ON p.Part_ID  = c.Part_ID
ORDER BY j.Job_ID, p.Part_Name;

-- Q15: Which vendor supplies which part for which asset
SELECT v.Vendor_Name, p.Part_Name, e.Asset_ID, e.Model_Name, e.Building
FROM   PART_SOURCING ps
       JOIN VENDOR v     ON v.Vendor_ID = ps.Vendor_ID
       JOIN SPARE_PART p ON p.Part_ID   = ps.Part_ID
       JOIN EQUIPMENT e  ON e.Asset_ID  = ps.Asset_ID
ORDER BY v.Vendor_Name, e.Asset_ID;


-- Q16: Overall labor cost statistics
SELECT COUNT(*)                AS Total_Jobs,
       SUM(Labor_Cost)         AS Total_Labor,
       ROUND(AVG(Labor_Cost),2) AS Avg_Labor,
       MIN(Labor_Cost)         AS Min_Labor,
       MAX(Labor_Cost)         AS Max_Labor
FROM   MAINTENANCE_JOB;

-- Q17: Jobs and labor billed per technician
SELECT u.First_Name || ' ' || u.Last_Name AS Technician,
       COUNT(*)            AS Jobs,
       SUM(j.Labor_Cost)   AS Total_Labor,
       ROUND(AVG(j.Labor_Cost), 2) AS Avg_Labor
FROM   MAINTENANCE_JOB j
       JOIN USERS u ON u.User_ID = j.User_ID
GROUP BY u.First_Name, u.Last_Name
ORDER BY Total_Labor DESC;

-- Q18: Spare-parts spending per building
SELECT e.Building,
       SUM(c.Quantity)                 AS Units_Used,
       SUM(c.Quantity * p.Unit_Price)  AS Parts_Spend
FROM   JOB_PART_CONSUMPTION c
       JOIN SPARE_PART p      ON p.Part_ID  = c.Part_ID
       JOIN MAINTENANCE_JOB j ON j.Job_ID   = c.Job_ID
       JOIN EQUIPMENT e       ON e.Asset_ID = j.Asset_ID
GROUP BY e.Building
ORDER BY Parts_Spend DESC;

-- Q19: Problem assets - maintained more than once with total labor above 300 AED
SELECT j.Asset_ID, e.Model_Name,
       COUNT(*)          AS Num_Jobs,
       SUM(j.Labor_Cost) AS Total_Labor
FROM   MAINTENANCE_JOB j
       JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
GROUP BY j.Asset_ID, e.Model_Name
HAVING COUNT(*) > 1 AND SUM(j.Labor_Cost) > 300
ORDER BY Total_Labor DESC;


-- Q20: Parts priced above the average part price
SELECT Part_ID, Part_Name, Unit_Price
FROM   SPARE_PART
WHERE  Unit_Price > (SELECT AVG(Unit_Price) FROM SPARE_PART)
ORDER BY Unit_Price DESC;

-- Q21: Details of the most recent maintenance job
SELECT j.Job_ID, j.Job_Date, j.Asset_ID, u.First_Name || ' ' || u.Last_Name AS Technician
FROM   MAINTENANCE_JOB j
       JOIN USERS u ON u.User_ID = j.User_ID
WHERE  j.Job_Date = (SELECT MAX(Job_Date) FROM MAINTENANCE_JOB);

-- Q22: Technicians who have serviced Drager ventilators
SELECT User_ID, First_Name, Last_Name
FROM   USERS
WHERE  User_ID IN (SELECT j.User_ID
                   FROM   MAINTENANCE_JOB j
                          JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
                   WHERE  e.Model_Name LIKE 'Drager%');

-- Q23: Jobs costlier in labor than EVERY job done in the Outpatient Clinic
SELECT Job_ID, Asset_ID, Labor_Cost
FROM   MAINTENANCE_JOB
WHERE  Labor_Cost > ALL (SELECT j.Labor_Cost
                         FROM   MAINTENANCE_JOB j
                                JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
                         WHERE  e.Building = 'Outpatient Clinic')
ORDER BY Labor_Cost DESC;

-- Q24: Parts cheaper than at least one part compatible with the Philips IntelliVue MX450 patient monitor
SELECT Part_ID, Part_Name, Unit_Price
FROM   SPARE_PART
WHERE  Unit_Price < ANY (SELECT p.Unit_Price
                         FROM   SPARE_PART p
                                JOIN PART_MODEL m ON m.Part_ID = p.Part_ID
                         WHERE  m.Compatible_Model = 'Philips IntelliVue MX450')
ORDER BY Unit_Price;

-- Q25: Jobs whose labor cost exceeds the average labor cost for the SAME asset
SELECT j1.Job_ID, j1.Asset_ID, j1.Labor_Cost
FROM   MAINTENANCE_JOB j1
WHERE  j1.Labor_Cost > (SELECT AVG(j2.Labor_Cost)
                        FROM   MAINTENANCE_JOB j2
                        WHERE  j2.Asset_ID = j1.Asset_ID)
ORDER BY j1.Asset_ID;

-- Q26: Equipment that has never been maintained
SELECT e.Asset_ID, e.Model_Name, e.Purchase_Date
FROM   EQUIPMENT e
WHERE  NOT EXISTS (SELECT 1 FROM MAINTENANCE_JOB j WHERE j.Asset_ID = e.Asset_ID);

-- Q27: Technicians who have done more jobs than the average number of jobs per technician
SELECT u.User_ID, u.First_Name || ' ' || u.Last_Name AS Technician,
       COUNT(*) AS Jobs
FROM   MAINTENANCE_JOB j
       JOIN USERS u ON u.User_ID = j.User_ID
GROUP BY u.User_ID, u.First_Name, u.Last_Name
HAVING COUNT(*) > (SELECT AVG(COUNT(*))
                   FROM   MAINTENANCE_JOB
                   GROUP BY User_ID);

-- Q28: Buildings whose total labor spending is higher than the labor spending of the Outpatient Clinic
SELECT e.Building, SUM(j.Labor_Cost) AS Total_Labor
FROM   MAINTENANCE_JOB j
       JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
GROUP BY e.Building
HAVING SUM(j.Labor_Cost) > (SELECT SUM(j2.Labor_Cost)
                            FROM   MAINTENANCE_JOB j2
                                   JOIN EQUIPMENT e2 ON e2.Asset_ID = j2.Asset_ID
                            WHERE  e2.Building = 'Outpatient Clinic')
ORDER BY Total_Labor DESC;

-- Q29: Vendors that supply any part that was actually consumed in jobs on Surgical Wing equipment
SELECT Vendor_ID, Vendor_Name, Support_Email
FROM   VENDOR
WHERE  Vendor_ID IN (                                   
          SELECT Vendor_ID
          FROM   PART_SOURCING
          WHERE  Part_ID IN (                           
                    SELECT Part_ID
                    FROM   JOB_PART_CONSUMPTION
                    WHERE  Job_ID IN (                  
                              SELECT Job_ID
                              FROM   MAINTENANCE_JOB
                              WHERE  Asset_ID IN (      
                                        SELECT Asset_ID
                                        FROM   EQUIPMENT
                                        WHERE  Building = 'Surgical Wing'))))
ORDER BY Vendor_Name;


-- Q30: Spare parts that fit each asset, with the vendors able to supplythem
SELECT e.Asset_ID, e.Model_Name, p.Part_Name, p.Unit_Price,
       NVL(v.Vendor_Name, '-- no vendor --') AS Vendor
FROM   EQUIPMENT e
       JOIN PART_MODEL m      ON m.Compatible_Model = e.Model_Name
       JOIN SPARE_PART p      ON p.Part_ID = m.Part_ID
       LEFT JOIN PART_SOURCING ps ON ps.Part_ID = p.Part_ID AND ps.Asset_ID = e.Asset_ID
       LEFT JOIN VENDOR v     ON v.Vendor_ID = ps.Vendor_ID
WHERE  e.Building = 'ICU Wing'
ORDER BY e.Asset_ID, p.Part_Name;