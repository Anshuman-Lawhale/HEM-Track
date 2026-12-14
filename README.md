# HEM-Track: Hospital Equipment Maintenance Database

A relational database and desktop app that help hospitals track their medical equipment: where each device is, its warranty status, repair history, the spare parts and vendors involved, and how much maintenance costs across hospital buildings.

![App screenshot](docs/app_screenshot.png)

## Features

- **12-table Oracle schema in third normal form (3NF)**, designed from an EER model
- **Data integrity enforced in the database:** 14 foreign keys, UNIQUE and CHECK constraints (roles, floor ranges, non-negative costs, e-mail and phone formats), default values and indexes
- **Deletion rules that protect history:** dependent records cascade, a deleted manager's staff are kept (set to NULL), and equipment or users with maintenance jobs can't be deleted
- **Views for derived metrics:** `V_EQUIPMENT_OVERVIEW` (equipment age, warranty status: Active / Expired / No Warranty, job count) and `V_JOB_COST_SUMMARY` (parts + labour cost per job)
- **30 SQL queries:** filtering, calculated columns, joins (inner, outer, self, multi-table), aggregates with GROUP BY/HAVING, and correlated and nested subqueries
- **Python desktop app (Tkinter + python-oracledb):** login screen, add/edit/delete forms for 11 tables, live search, input validation, and reports including cost by building. All queries use bind variables to prevent SQL injection.

## Database design

**EER diagram (Chen notation)**

![EER diagram](docs/eer_diagram.png)

**Relational schema**

![Relational schema](docs/relational_schema.png)

## Project structure

```
sql/schema.sql      tables, constraints, indexes, sample data, views and the 30 queries
app/main.py         Tkinter interface (login, sidebar, forms, reports)
app/database.py     Oracle connection and query helpers
app/queries.py      the SELECT queries shown under Reports in the app
docs/               diagrams and screenshot
```

## How to run

1. Run `sql/schema.sql` on an Oracle database (e.g. Oracle XE, or SQL Developer). The script can be re-run safely, since it drops existing objects first.
2. Install the driver and start the app:
   ```bash
   pip install -r requirements.txt
   python app/main.py
   ```
3. Log in with your Oracle username, password and `host:port/service`.

The sample data (about 180 rows) is synthetic.

## Team

Course project for CMP 320 Database Systems, American University of Sharjah (Fall 2026), Group 5:
Adithya Vagheeswar, Anshuman Lawhale, Aaditya Narayan Agarwal, Zeerak Kamil.

My contributions: [e.g. schema design, SQL queries, Python app]
