# Authentication & RBAC (SRMS)

SQL Server module: login with salted hashing, sessions, role permissions (GRANT/REVOKE/DENY), admin user management, and the Part B role-request workflow.
Everything is T-SQL. The GUI (Member 5) only calls the stored procedures.

## Requirements
- SQL Server (Express is fine) + SSMS, **Mixed Mode** authentication (needed for the `srms_app` login).
- You must be `sysadmin` to run `roles_permissions.sql`.
- Base schema (`tables.sql`) and sample data (`INSERT.sql`) already run on a database named `SRMS_DB`.
  `USERS` must have `FailedLogins` and `LockoutUntil`, and `ROLE_REQUESTS` must exist (`setup.sql` stops with a clear message if not).

## Run order (open each file in SSMS, press F5 on the whole file)
| # | File | What it does | Expected result |
|---|------|--------------|-----------------|
| 1 | `tables.sql` | Base SRMS schema | no errors |
| 2 | `INSERT.sql` | Sample data | no errors |
| 3 | `00_create_srms_app_login.sql` | creates the GUI login `srms_app` (password typed locally, see below) | `Login srms_app created.` |
| 3b | `setup.sql` | `ROLE_PERMISSION` (29 rows), `SESSIONS`, hash functions, `usp_SetPassword`, converts sample passwords to salted hashes | last result: `Users = Hashed80 = VerifiedWithTestPassword` (all equal) |
| 4 | `procedures.sql` | Stored procedures + helper functions | procedures created, no red error |
| 5 | `roles_permissions.sql` | SQL roles, DB users, GRANT/DENY | role and object permissions configured |
| 6 | `Procedures_Verification.sql` | checks required procedures exist and none uses dynamic SQL | procedures verified; 0 dynamic SQL matches |

If a file stops with *"Wrong database ... Script stopped"*, a guard prevented it from running: select `SRMS_DB`, or run the previous file first. All files can be re-run safely.

## Application login (`srms_app`)
`00_create_srms_app_login.sql` creates the SQL login `srms_app` that the GUI uses (run it before `roles_permissions.sql`). **The password is not in the repo.**
1. On your own machine, type a strong password in the line `DECLARE @pwd NVARCHAR(128) = N'';` (upper, lower, digit, symbol, 8+ chars).
2. Run the file, then **put the line back to empty** before any commit/push. Never commit the real password.
3. Put the same password in your local GUI connection string only (not in Git).

## Tests
Run them after steps 1-6, on a test copy of the database where possible.
| File | Proves | Expected |
|------|--------|----------|
| `Session_Timeout_test.sql` | expired session rejected, logged-out session rejected, valid accepted, 30-min sliding timeout extended | 4 x `PASS` (changes are rolled back/cleaned) |
| `RBAC_Permission_Role_tests.sql` | GRANT, DENY overrides GRANT, REVOKE of DENY and GRANT, execute rights per role | HasPermission 1 / 1->0 / 0 / 0; role table below |
| `App_Login_Permissions_test.sql` | **Connect to SSMS as `srms_app`** (not Windows auth) and run: direct table access is denied | `PASS` with error 229 |

Expected `EXECUTE` rights per role (`RBAC_Permission_Role_tests.sql`, 1 = allowed):

| Role | Login | GetSession | CheckAccess | ListUsers | CreateUser | DecideRequest | SubmitRequest |
|------|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| Admin | 1 | 1 | 1 | 1 | 1 | 1 | 0 |
| Instructor | 1 | 1 | 1 | 0 | 0 | 0 | 0 |
| TA | 1 | 1 | 1 | 0 | 0 | 0 | 1 |
| Student | 1 | 1 | 1 | 0 | 0 | 0 | 1 |
| Guest | 1 | 1 | 1 | 0 | 0 | 0 | 0 |

Sample accounts (all use password `Pass123!` after `setup.sql`): `admin`, `dr_mohamed`, `ta_ali`, `student1`..`student10`, `guest1`.

## How security works (short version for the demo)
- **Passwords**: `PasswordHash = Salt (16 bytes) + SHA2_512(Salt + Password)` = 80 bytes. Random salt per user, never stored in plain text.
- **Login**: `usp_Login` returns a session token. 5 wrong passwords lock the account for 15 minutes. Wrong username and wrong password give the same message. Every attempt is written to `AUDIT_LOG`.
- **Sessions**: `SESSIONS` table, token is a random GUID, expires after 30 idle minutes (sliding), logout invalidates it.
- **RBAC**: permissions are data (`ROLE_PERMISSION`). Every procedure starts with `usp_CheckAccess(@SessionToken, @PermissionCode)`, which validates the session and checks the role.
- **SQL roles** `srms_Admin / Instructor / TA / Student / Guest`: DENY on every table, GRANT EXECUTE only on procedures. The GUI uses one login (`srms_app`) with no table access; procedures reach the tables through ownership chaining (same `dbo` owner). So real access control = `usp_CheckAccess`, and a direct `SELECT` on a table fails with error 229.
- **SQL injection**: no dynamic SQL in any `usp_` procedure (checked by `Procedures_Verification.sql`); the GUI must use parameterized commands.

## Rules for every team procedure (Members 3, 4, 5)
1. Create it in `dbo` with the prefix `usp_`, no dynamic SQL.
2. First statement after `SET NOCOUNT ON`:
```sql
DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
EXEC dbo.usp_CheckAccess @SessionToken = @SessionToken, @PermissionCode = N'VIEW_GRADES',
     @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;
