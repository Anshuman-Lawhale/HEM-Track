"""All SELECT queries from the HEM-Track hospital equipment maintenance SQL script, shown under Reports in the GUI."""

# Sidebar folders under Reports -> screen names
QUERY_GROUPS = {
    'View Queries': ['Old assets without warranty', 'Assets per warranty status', 'Top 5 costliest jobs', 'Spending per building'],
    'Filtering': ['High labor jobs since Jun 2025', 'Filter-type parts', 'Critical-care equipment', 'Jobs in 2025', 'Staff with no manager', 'Contracts with coverage terms'],
    'Expressions': ['Part prices incl. VAT', 'Warranty days remaining'],
    'Joins': ['Jobs with technician', 'Equipment + warranty', 'All equipment + warranty', 'Technician workload', 'Staff and their managers', 'Parts used per job', 'Vendor / part / asset', 'Compatible parts in ICU'],
    'Aggregates': ['Labor cost statistics', 'Labor per technician', 'Parts spend per building', 'Problem assets'],
    'Subqueries': ['Parts above average price', 'Most recent job', 'Technicians who serviced ventilators', 'Jobs pricier than all Outpatient', 'Parts cheaper than a monitor part', "Jobs above asset's avg labor", 'Never-maintained equipment', 'Above-average technicians', 'Buildings outspending Outpatient', 'Vendors for Surgical parts'],
}

# Screen name -> (purpose, SQL)
QUERIES = {

    # ---------- View Queries ----------
    'Old assets without warranty': (
        'Equipment older than 5 years whose warranty is no longer active (replacement / service-contract candidates)',
        """
        SELECT Asset_ID, Model_Name, Building, Age_In_Years, Warranty_Status, Job_Count
        FROM   V_EQUIPMENT_OVERVIEW
        WHERE  Age_In_Years >= 5
        AND    Warranty_Status <> 'Active'
        ORDER BY Age_In_Years DESC"""),
    'Assets per warranty status': (
        'Number of assets per warranty status',
        """
        SELECT Warranty_Status, COUNT(*) AS Num_Assets
        FROM   V_EQUIPMENT_OVERVIEW
        GROUP BY Warranty_Status"""),
    'Top 5 costliest jobs': (
        'Top 5 most expensive maintenance jobs',
        """
        SELECT Job_ID, Job_Date, Model_Name, Technician_Name, Labor_Cost, Parts_Cost, Total_Cost
        FROM   V_JOB_COST_SUMMARY
        ORDER BY Total_Cost DESC
        FETCH FIRST 5 ROWS ONLY"""),
    'Spending per building': (
        'Maintenance spending per building',
        """
        SELECT Building, COUNT(*) AS Jobs, SUM(Total_Cost) AS Total_Spent
        FROM   V_JOB_COST_SUMMARY
        GROUP BY Building
        ORDER BY Total_Spent DESC"""),

    # ---------- Filtering ----------
    'High labor jobs since Jun 2025': (
        'High-cost labor jobs (> 150 AED) carried out since June 2025',
        """
        SELECT Job_ID, Job_Date, Labor_Cost, Asset_ID
        FROM   MAINTENANCE_JOB
        WHERE  Labor_Cost > 150
        AND    Job_Date >= DATE '2025-06-01'
        ORDER BY Labor_Cost DESC"""),
    'Filter-type parts': (
        'All filter-type spare parts',
        """
        SELECT Part_ID, Part_Name, Unit_Price
        FROM   SPARE_PART
        WHERE  Part_Name LIKE '%Filter%'
        ORDER BY Part_Name"""),
    'Critical-care equipment': (
        'Equipment located in the two critical-care buildings (Emergency and ICU)',
        """
        SELECT Asset_ID, Model_Name, Building, Floor, Room
        FROM   EQUIPMENT
        WHERE  Building IN ('Emergency Wing', 'ICU Wing')
        ORDER BY Building, Floor, Room"""),
    'Jobs in 2025': (
        'Jobs performed during calendar year 2025',
        """
        SELECT Job_ID, Job_Date, Labor_Cost
        FROM   MAINTENANCE_JOB
        WHERE  Job_Date BETWEEN DATE '2025-01-01' AND DATE '2025-12-31'
        ORDER BY Job_Date"""),
    'Staff with no manager': (
        'Top-level staff with no manager',
        """
        SELECT User_ID, First_Name, Last_Name, Role
        FROM   USERS
        WHERE  Manager_ID IS NULL"""),
    'Contracts with coverage terms': (
        'Contracts that have documented coverage terms',
        """
        SELECT Contract_ID, Provider_Name, Coverage_Terms
        FROM   WARRANTY_CONTRACT
        WHERE  Coverage_Terms IS NOT NULL
        ORDER BY Provider_Name"""),

    # ---------- Expressions ----------
    'Part prices incl. VAT': (
        'Spare-part prices including UAE 5% VAT',
        """
        SELECT Part_ID,
               Part_Name,
               Unit_Price                    AS Price_Excl_VAT,
               ROUND(Unit_Price * 1.05, 2)   AS Price_Incl_VAT
        FROM   SPARE_PART
        ORDER BY Price_Incl_VAT DESC"""),
    'Warranty days remaining': (
        'Days remaining on each warranty (negative = already expired)',
        """
        SELECT Contract_ID,
               Asset_ID,
               Expiry_Date,
               Expiry_Date - TRUNC(SYSDATE) AS Days_Remaining
        FROM   WARRANTY_CONTRACT
        ORDER BY Days_Remaining"""),

    # ---------- Joins ----------
    'Jobs with technician': (
        'Each job with the technician who performed it',
        """
        SELECT j.Job_ID, j.Job_Date,
               u.First_Name || ' ' || u.Last_Name AS Technician,
               j.Asset_ID, j.Labor_Cost
        FROM   MAINTENANCE_JOB j
               INNER JOIN USERS u ON j.User_ID = u.User_ID
        ORDER BY j.Job_Date"""),
    'Equipment + warranty': (
        'Equipment with its warranty contract',
        """
        SELECT Asset_ID, Model_Name, Contract_ID, Provider_Name, Expiry_Date
        FROM   EQUIPMENT NATURAL JOIN WARRANTY_CONTRACT
        ORDER BY Asset_ID"""),
    'All equipment + warranty': (
        'ALL equipment, including assets with no warranty',
        """
        SELECT e.Asset_ID, e.Model_Name,
               NVL(w.Provider_Name, '-- none --') AS Warranty_Provider,
               w.Expiry_Date
        FROM   EQUIPMENT e
               LEFT OUTER JOIN WARRANTY_CONTRACT w ON e.Asset_ID = w.Asset_ID
        ORDER BY e.Asset_ID"""),
    'Technician workload': (
        'Workload of every technician, including technicians with no jobs yet',
        """
        SELECT u.User_ID, u.First_Name || ' ' || u.Last_Name AS Technician,
               COUNT(j.Job_ID) AS Jobs_Done
        FROM   USERS u
               LEFT OUTER JOIN MAINTENANCE_JOB j ON u.User_ID = j.User_ID
        WHERE  u.Role = 'Technician'
        GROUP BY u.User_ID, u.First_Name, u.Last_Name
        ORDER BY Jobs_Done DESC"""),
    'Staff and their managers': (
        'Every staff member with the name of their manager',
        """
        SELECT s.User_ID,
               s.First_Name || ' ' || s.Last_Name AS Staff_Member,
               s.Role,
               m.First_Name || ' ' || m.Last_Name AS Manager
        FROM   USERS s
               JOIN USERS m ON s.Manager_ID = m.User_ID
        ORDER BY Manager, s.Role"""),
    'Parts used per job': (
        'Itemised parts report for every job',
        """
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
        ORDER BY j.Job_ID, p.Part_Name"""),
    'Vendor / part / asset': (
        'Which vendor supplies which part for which asset',
        """
        SELECT v.Vendor_Name, p.Part_Name, e.Asset_ID, e.Model_Name, e.Building
        FROM   PART_SOURCING ps
               JOIN VENDOR v     ON v.Vendor_ID = ps.Vendor_ID
               JOIN SPARE_PART p ON p.Part_ID   = ps.Part_ID
               JOIN EQUIPMENT e  ON e.Asset_ID  = ps.Asset_ID
        ORDER BY v.Vendor_Name, e.Asset_ID"""),
    'Compatible parts in ICU': (
        'Spare parts that fit each asset, with the vendors able to supply them',
        """
        SELECT e.Asset_ID, e.Model_Name, p.Part_Name, p.Unit_Price,
               NVL(v.Vendor_Name, '-- no vendor --') AS Vendor
        FROM   EQUIPMENT e
               JOIN PART_MODEL m      ON m.Compatible_Model = e.Model_Name
               JOIN SPARE_PART p      ON p.Part_ID = m.Part_ID
               LEFT JOIN PART_SOURCING ps ON ps.Part_ID = p.Part_ID AND ps.Asset_ID = e.Asset_ID
               LEFT JOIN VENDOR v     ON v.Vendor_ID = ps.Vendor_ID
        WHERE  e.Building = 'ICU Wing'
        ORDER BY e.Asset_ID, p.Part_Name"""),

    # ---------- Aggregates ----------
    'Labor cost statistics': (
        'Overall labor cost statistics',
        """
        SELECT COUNT(*)                AS Total_Jobs,
               SUM(Labor_Cost)         AS Total_Labor,
               ROUND(AVG(Labor_Cost),2) AS Avg_Labor,
               MIN(Labor_Cost)         AS Min_Labor,
               MAX(Labor_Cost)         AS Max_Labor
        FROM   MAINTENANCE_JOB"""),
    'Labor per technician': (
        'Jobs and labor billed per technician',
        """
        SELECT u.First_Name || ' ' || u.Last_Name AS Technician,
               COUNT(*)            AS Jobs,
               SUM(j.Labor_Cost)   AS Total_Labor,
               ROUND(AVG(j.Labor_Cost), 2) AS Avg_Labor
        FROM   MAINTENANCE_JOB j
               JOIN USERS u ON u.User_ID = j.User_ID
        GROUP BY u.First_Name, u.Last_Name
        ORDER BY Total_Labor DESC"""),
    'Parts spend per building': (
        'Spare-parts spending per building',
        """
        SELECT e.Building,
               SUM(c.Quantity)                 AS Units_Used,
               SUM(c.Quantity * p.Unit_Price)  AS Parts_Spend
        FROM   JOB_PART_CONSUMPTION c
               JOIN SPARE_PART p      ON p.Part_ID  = c.Part_ID
               JOIN MAINTENANCE_JOB j ON j.Job_ID   = c.Job_ID
               JOIN EQUIPMENT e       ON e.Asset_ID = j.Asset_ID
        GROUP BY e.Building
        ORDER BY Parts_Spend DESC"""),
    'Problem assets': (
        'Problem assets - maintained more than once with total labor above 300 AED',
        """
        SELECT j.Asset_ID, e.Model_Name,
               COUNT(*)          AS Num_Jobs,
               SUM(j.Labor_Cost) AS Total_Labor
        FROM   MAINTENANCE_JOB j
               JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
        GROUP BY j.Asset_ID, e.Model_Name
        HAVING COUNT(*) > 1 AND SUM(j.Labor_Cost) > 300
        ORDER BY Total_Labor DESC"""),

    # ---------- Subqueries ----------
    'Parts above average price': (
        'Parts priced above the average part price',
        """
        SELECT Part_ID, Part_Name, Unit_Price
        FROM   SPARE_PART
        WHERE  Unit_Price > (SELECT AVG(Unit_Price) FROM SPARE_PART)
        ORDER BY Unit_Price DESC"""),
    'Most recent job': (
        'Details of the most recent maintenance job',
        """
        SELECT j.Job_ID, j.Job_Date, j.Asset_ID, u.First_Name || ' ' || u.Last_Name AS Technician
        FROM   MAINTENANCE_JOB j
               JOIN USERS u ON u.User_ID = j.User_ID
        WHERE  j.Job_Date = (SELECT MAX(Job_Date) FROM MAINTENANCE_JOB)"""),
    'Technicians who serviced ventilators': (
        'Technicians who have serviced Drager ventilators',
        """
        SELECT User_ID, First_Name, Last_Name
        FROM   USERS
        WHERE  User_ID IN (SELECT j.User_ID
                           FROM   MAINTENANCE_JOB j
                                  JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
                           WHERE  e.Model_Name LIKE 'Drager%')"""),
    'Jobs pricier than all Outpatient': (
        'Jobs costlier in labor than EVERY job done in the Outpatient Clinic',
        """
        SELECT Job_ID, Asset_ID, Labor_Cost
        FROM   MAINTENANCE_JOB
        WHERE  Labor_Cost > ALL (SELECT j.Labor_Cost
                                 FROM   MAINTENANCE_JOB j
                                        JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
                                 WHERE  e.Building = 'Outpatient Clinic')
        ORDER BY Labor_Cost DESC"""),
    'Parts cheaper than a monitor part': (
        'Parts cheaper than at least one part compatible with the Philips IntelliVue MX450 patient monitor',
        """
        SELECT Part_ID, Part_Name, Unit_Price
        FROM   SPARE_PART
        WHERE  Unit_Price < ANY (SELECT p.Unit_Price
                                 FROM   SPARE_PART p
                                        JOIN PART_MODEL m ON m.Part_ID = p.Part_ID
                                 WHERE  m.Compatible_Model = 'Philips IntelliVue MX450')
        ORDER BY Unit_Price"""),
    "Jobs above asset's avg labor": (
        'Jobs whose labor cost exceeds the average labor cost for the SAME asset',
        """
        SELECT j1.Job_ID, j1.Asset_ID, j1.Labor_Cost
        FROM   MAINTENANCE_JOB j1
        WHERE  j1.Labor_Cost > (SELECT AVG(j2.Labor_Cost)
                                FROM   MAINTENANCE_JOB j2
                                WHERE  j2.Asset_ID = j1.Asset_ID)
        ORDER BY j1.Asset_ID"""),
    'Never-maintained equipment': (
        'Equipment that has never been maintained',
        """
        SELECT e.Asset_ID, e.Model_Name, e.Purchase_Date
        FROM   EQUIPMENT e
        WHERE  NOT EXISTS (SELECT 1 FROM MAINTENANCE_JOB j WHERE j.Asset_ID = e.Asset_ID)"""),
    'Above-average technicians': (
        'Technicians who have done more jobs than the average number of jobs per technician',
        """
        SELECT u.User_ID, u.First_Name || ' ' || u.Last_Name AS Technician,
               COUNT(*) AS Jobs
        FROM   MAINTENANCE_JOB j
               JOIN USERS u ON u.User_ID = j.User_ID
        GROUP BY u.User_ID, u.First_Name, u.Last_Name
        HAVING COUNT(*) > (SELECT AVG(COUNT(*))
                           FROM   MAINTENANCE_JOB
                           GROUP BY User_ID)"""),
    'Buildings outspending Outpatient': (
        'Buildings whose total labor spending is higher than the labor spending of the Outpatient Clinic',
        """
        SELECT e.Building, SUM(j.Labor_Cost) AS Total_Labor
        FROM   MAINTENANCE_JOB j
               JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
        GROUP BY e.Building
        HAVING SUM(j.Labor_Cost) > (SELECT SUM(j2.Labor_Cost)
                                    FROM   MAINTENANCE_JOB j2
                                           JOIN EQUIPMENT e2 ON e2.Asset_ID = j2.Asset_ID
                                    WHERE  e2.Building = 'Outpatient Clinic')
        ORDER BY Total_Labor DESC"""),
    'Vendors for Surgical parts': (
        'Vendors that supply any part that was actually consumed in jobs on Surgical Wing equipment',
        """
        SELECT Vendor_ID, Vendor_Name, Support_Email
        FROM   VENDOR
        WHERE  Vendor_ID IN (                                   -- level 1
                  SELECT Vendor_ID
                  FROM   PART_SOURCING
                  WHERE  Part_ID IN (                           -- level 2
                            SELECT Part_ID
                            FROM   JOB_PART_CONSUMPTION
                            WHERE  Job_ID IN (                  -- level 3
                                      SELECT Job_ID
                                      FROM   MAINTENANCE_JOB
                                      WHERE  Asset_ID IN (      -- level 4
                                                SELECT Asset_ID
                                                FROM   EQUIPMENT
                                                WHERE  Building = 'Surgical Wing'))))
        ORDER BY Vendor_Name"""),
}