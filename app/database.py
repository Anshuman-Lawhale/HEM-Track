import oracledb

# Path to the Oracle Instant Client folder on your machine
CLIENT_DIR = r"C:\Users\hp\Downloads\instantclient-basiclite-windows.x64-23.26.4.0.0\instantclient_23_26"


class Database:
    def connect(self, user, password, dsn):
        try:
            oracledb.init_oracle_client(lib_dir=CLIENT_DIR)
        except oracledb.ProgrammingError:
            pass  # already initialised
        self.conn = oracledb.connect(user=user, password=password, dsn=dsn)

    def query(self, sql, params=None):
        with self.conn.cursor() as cur:
            cur.execute(sql, params)
            return [d[0] for d in cur.description], cur.fetchall()

    def execute(self, sql, params=None):
        with self.conn.cursor() as cur:
            cur.execute(sql, params)
        self.conn.commit()
