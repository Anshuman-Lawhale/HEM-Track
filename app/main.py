import tkinter as tk
from tkinter import ttk, messagebox
import datetime as dt
import re
from database import Database
from queries import QUERIES, QUERY_GROUPS

# Editable tables: name shown in the sidebar -> (table, primary key columns, other columns)
# Any column with "DATE" in its name is typed as YYYY-MM-DD.
TABLES = {
    "Equipment":       ("EQUIPMENT", ["ASSET_ID"], ["MODEL_NAME", "SERIAL_NUMBER", "BUILDING", "FLOOR", "ROOM", "PURCHASE_DATE"]),
    "Warranties":      ("WARRANTY_CONTRACT", ["CONTRACT_ID"], ["PROVIDER_NAME", "COVERAGE_TERMS", "EXPIRY_DATE", "ASSET_ID"]),
    "Users":           ("USERS", ["USER_ID"], ["FIRST_NAME", "LAST_NAME", "EMAIL", "ROLE", "MANAGER_ID"]),
    "User Phones":     ("USER_CONTACT", ["USER_ID", "CONTACT_NUMBER"], []),
    "Operators":       ("USER_EQUIPMENT_OPERATION", ["USER_ID", "ASSET_ID"], []),
    "Maintenance Jobs": ("MAINTENANCE_JOB", ["JOB_ID"], ["JOB_DATE", "LABOR_COST", "USER_ID", "ASSET_ID"]),
    "Job Parts":       ("JOB_PART_CONSUMPTION", ["JOB_ID", "PART_ID"], ["QUANTITY"]),
    "Spare Parts":     ("SPARE_PART", ["PART_ID"], ["PART_NAME", "UNIT_PRICE"]),
    "Part Models":     ("PART_MODEL", ["PART_ID", "COMPATIBLE_MODEL"], []),
    "Vendors":         ("VENDOR", ["VENDOR_ID"], ["VENDOR_NAME", "SUPPORT_EMAIL"]),
    "Part Sourcing":   ("PART_SOURCING", ["VENDOR_ID", "PART_ID", "ASSET_ID"], []),
}

# Read-only screens
VIEWS = {
    "Equipment Overview": "SELECT * FROM V_EQUIPMENT_OVERVIEW ORDER BY ASSET_ID",
    "Job Cost Summary":   "SELECT * FROM V_JOB_COST_SUMMARY ORDER BY JOB_ID DESC",
    "Audit Log":          "SELECT * FROM AUDIT_LOG ORDER BY LOG_TIMESTAMP DESC",
    # Multi-table report: jobs, labour and parts spend per hospital building
    "Cost by Building": """
        SELECT e.Building, COUNT(*) AS Jobs, SUM(j.Labor_Cost) AS Labor_Cost,
               SUM(NVL(p.Parts_Cost, 0)) AS Parts_Cost, SUM(j.Labor_Cost + NVL(p.Parts_Cost, 0)) AS Total_Cost
        FROM MAINTENANCE_JOB j
        JOIN EQUIPMENT e ON e.Asset_ID = j.Asset_ID
        LEFT JOIN (SELECT c.Job_ID, SUM(c.Quantity * s.Unit_Price) AS Parts_Cost
                   FROM JOB_PART_CONSUMPTION c JOIN SPARE_PART s ON s.Part_ID = c.Part_ID
                   GROUP BY c.Job_ID) p ON p.Job_ID = j.Job_ID
        GROUP BY e.Building
        ORDER BY Total_Cost DESC""",
}

# Add every query from the SQL file (queries.py) as a read-only screen
VIEWS.update({name: sql for name, (purpose, sql) in QUERIES.items()})

# Sidebar layout: group -> screens in that group
GROUPS = {
    "Equipment":       ["Equipment", "Warranties", "Operators"],
    "Staff":           ["Users", "User Phones"],
    "Maintenance":     ["Maintenance Jobs", "Job Parts"],
    "Parts & Vendors": ["Spare Parts", "Part Models", "Vendors", "Part Sourcing"],
    "Reports":         ["Cost by Building", "Equipment Overview", "Job Cost Summary", "Audit Log"],
}

# ---- Input validation ----
OPTIONAL = {"COVERAGE_TERMS", "MANAGER_ID"}          # every other column is required
EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
PHONE = re.compile(r"^\+?[0-9 -]{7,20}$")


def is_num(v):
    try:
        float(v)
        return True
    except ValueError:
        return False


RULES = {  # column -> (check, message)
    "FLOOR":          (lambda v: v.lstrip("-").isdigit() and -2 <= int(v) <= 20, "must be a whole number from -2 to 20"),
    "LABOR_COST":     (lambda v: is_num(v) and float(v) >= 0, "must be a number of at least 0"),
    "UNIT_PRICE":     (lambda v: is_num(v) and float(v) > 0, "must be a number greater than 0"),
    "QUANTITY":       (lambda v: v.isdigit() and int(v) >= 1, "must be a whole number of at least 1"),
    "USER_ID":        (str.isdigit, "must be a whole number"),
    "MANAGER_ID":     (str.isdigit, "must be a whole number"),
    "JOB_ID":         (str.isdigit, "must be a whole number"),
    "EMAIL":          (EMAIL.match, "is not a valid e-mail address"),
    "SUPPORT_EMAIL":  (EMAIL.match, "is not a valid e-mail address"),
    "CONTACT_NUMBER": (PHONE.match, "is not a valid phone number, e.g. +971-50-1234567"),
    "ROLE":           (lambda v: v in ("Administrator", "Manager", "Technician", "Operator"),
                       "must be Administrator, Manager, Technician or Operator"),
}


def validate(col, v):
    """Return an error message for this value, or None if it is fine."""
    if not v:
        return None if col in OPTIONAL else "is required"
    if "DATE" in col:
        try:
            dt.datetime.strptime(v, "%Y-%m-%d")
        except ValueError:
            return "must be a date in the form YYYY-MM-DD"
    check, msg = RULES.get(col, (None, None))
    return msg if check and not check(v) else None


def show(v):
    """Turn a database value into text for the screen."""
    if v is None:
        return ""
    if isinstance(v, dt.datetime):
        return v.strftime("%Y-%m-%d" if v.time() == dt.time(0) else "%Y-%m-%d %H:%M:%S")
    return str(v)


def bind(i, col):
    """Placeholder for the i-th value; dates are converted from text."""
    return f"TO_DATE(:{i}, 'YYYY-MM-DD')" if "DATE" in col else f":{i}"


class App(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title("HEM-Track - Hospital Equipment Maintenance")
        self.geometry("1100x650")
        self.db = Database()

        # ---- Login screen ----
        self.login = ttk.Frame(self, padding=30)
        self.login.pack(expand=True)
        self.creds = {}
        for i, (label, default, hide) in enumerate([("Username", "", ""), ("Password", "", "*"),
                                                    ("Host:port/service", "localhost:1521/XEPDB1", "")]):
            ttk.Label(self.login, text=label).grid(row=i, column=0, sticky="e", padx=6, pady=4)
            var = tk.StringVar(value=default)
            ttk.Entry(self.login, textvariable=var, show=hide, width=32).grid(row=i, column=1, pady=4)
            self.creds[label] = var
        ttk.Button(self.login, text="Connect", command=self.connect).grid(row=3, column=1, sticky="ew", pady=10)
        self.bind("<Return>", lambda e: self.connect())

    def connect(self):
        user, pw, dsn = (v.get() for v in self.creds.values())
        try:
            self.db.connect(user, pw, dsn)
        except Exception as e:
            return messagebox.showerror("Connection failed", str(e))
        self.unbind("<Return>")
        self.login.destroy()
        self.title(f"HEM-Track - Hospital Equipment Maintenance - {user}@{dsn}")
        self.build_main()

    # ---- Main screen: sidebar of tables + grid ----
    def build_main(self):
        side = ttk.Treeview(self, show="tree", selectmode="browse")
        side.column("#0", width=290)
        for group, names in GROUPS.items():
            g = side.insert("", "end", text=group, open=True)
            for name in names:
                side.insert(g, "end", iid=name, text=name)
            if group == "Reports":  # query folders from queries.py, collapsed
                for folder, names in QUERY_GROUPS.items():
                    f = side.insert(g, "end", text=folder)
                    for name in names:
                        side.insert(f, "end", iid=name, text=name)
        side.pack(side="left", fill="y")

        def pick(event):
            sel = side.selection()
            if not sel:
                return
            if sel[0] in TABLES or sel[0] in VIEWS:
                self.load(sel[0])
            else:  # a group heading was clicked: open its first screen
                side.item(sel[0], open=True)
                side.selection_set(side.get_children(sel[0])[0])
        side.bind("<<TreeviewSelect>>", pick)

        right = ttk.Frame(self, padding=8)
        right.pack(fill="both", expand=True)
        bar = ttk.Frame(right)
        bar.pack(fill="x")
        self.btn_add = ttk.Button(bar, text="Add", command=self.add)
        self.btn_edit = ttk.Button(bar, text="Edit", command=self.edit)
        self.btn_del = ttk.Button(bar, text="Delete", command=self.delete)
        for b in (self.btn_add, self.btn_edit, self.btn_del):
            b.pack(side="left", padx=(0, 6))
        self.search = tk.StringVar()
        self.search.trace_add("write", lambda *a: self.render())
        ttk.Entry(bar, textvariable=self.search, width=28).pack(side="right")
        ttk.Label(bar, text="Search:").pack(side="right", padx=6)

        self.info = ttk.Label(right, wraplength=750, justify="left")  # purpose of the selected query
        self.info.pack(fill="x", pady=(8, 0))
        self.tree = ttk.Treeview(right, show="headings", selectmode="browse")
        self.tree.pack(fill="both", expand=True, pady=8)
        self.tree.bind("<Double-1>", lambda e: self.edit())

        side.selection_set("Equipment")

    def load(self, name=None):
        self.current = name = name or self.current
        if name in TABLES:
            table, keys, others = TABLES[name]
            sql = f"SELECT {', '.join(keys + others)} FROM {table} ORDER BY {', '.join(keys)}"
        else:
            sql = VIEWS[name]
        try:
            self.cols, self.rows = self.db.query(sql)
        except Exception as e:
            self.cols, self.rows = [], []
            messagebox.showerror("Database error", str(e))

        self.tree["columns"] = self.cols
        for c in self.cols:
            self.tree.heading(c, text=c.replace("_", " ").title())
            self.tree.column(c, width=130)
        self.render()
        self.info.config(text=QUERIES[name][0] if name in QUERIES else "")

        editable = name in TABLES
        self.btn_add.config(state="normal" if editable else "disabled")
        self.btn_del.config(state="normal" if editable else "disabled")
        self.btn_edit.config(state="normal" if editable and TABLES[name][2] else "disabled")

    def render(self):
        """Show the rows that contain the search text."""
        text = self.search.get().lower().strip()
        self.tree.delete(*self.tree.get_children())
        for i, row in enumerate(self.rows):
            values = [show(v) for v in row]
            if text in " ".join(values).lower():
                self.tree.insert("", "end", iid=str(i), values=values)

    def selected(self):
        sel = self.tree.selection()
        if not sel:
            messagebox.showinfo("Select a row", "Please select a row first.")
            return None
        return dict(zip(self.cols, self.rows[int(sel[0])]))

    def run(self, sql, params):
        try:
            self.db.execute(sql, params)
        except Exception as e:
            return messagebox.showerror("Database error", f"{e}\n\nSQL: {sql}\nValues: {params}")
        self.load()

    # ---- Add / Edit / Delete ----
    def form(self, title, cols, values, locked=()):
        win = tk.Toplevel(self)
        win.title(title)
        win.transient(self)
        entries = {}
        for i, c in enumerate(cols):
            label = c.replace("_", " ").title() + (" (YYYY-MM-DD)" if "DATE" in c else "")
            ttk.Label(win, text=label).grid(row=i, column=0, sticky="e", padx=8, pady=3)
            var = tk.StringVar(value=show(values.get(c)))
            ttk.Entry(win, textvariable=var, width=40, state="readonly" if c in locked else "normal").grid(row=i, column=1, padx=8, pady=3)
            entries[c] = var
        result = {}

        def save():
            values = {c: v.get().strip() for c, v in entries.items()}
            for c, v in values.items():
                error = validate(c, v)
                if error:
                    return messagebox.showerror("Invalid input", f"{c.replace('_', ' ').title()} {error}.", parent=win)
            result.update(values)
            win.destroy()

        ttk.Button(win, text="Save", command=save).grid(row=len(cols), column=1, sticky="e", padx=8, pady=8)
        win.grab_set()
        win.wait_window()
        return result or None

    def add(self):
        table, keys, others = TABLES[self.current]
        cols = keys + others
        v = self.form(f"Add to {self.current}", cols, {})
        if v:
            self.run(f"INSERT INTO {table} ({', '.join(cols)}) "
                     f"VALUES ({', '.join(bind(i, c) for i, c in enumerate(cols, 1))})",
                     [v[c] for c in cols])

    def edit(self):
        if self.current not in TABLES or not TABLES[self.current][2]:
            return
        row = self.selected()
        if not row:
            return
        table, keys, others = TABLES[self.current]
        v = self.form(f"Edit {self.current}", keys + others, row, locked=keys)
        if v:
            sets = ", ".join(f"{c} = {bind(i, c)}" for i, c in enumerate(others, 1))
            where = " AND ".join(f"{k} = :{i}" for i, k in enumerate(keys, len(others) + 1))
            self.run(f"UPDATE {table} SET {sets} WHERE {where}", [v[c] for c in others] + [row[k] for k in keys])

    def delete(self):
        row = self.selected()
        if not row or not messagebox.askyesno("Confirm delete", "Delete the selected row?"):
            return
        table, keys, _ = TABLES[self.current]
        where = " AND ".join(f"{k} = :{i}" for i, k in enumerate(keys, 1))
        self.run(f"DELETE FROM {table} WHERE {where}", [row[k] for k in keys])


if __name__ == "__main__":
    App().mainloop()