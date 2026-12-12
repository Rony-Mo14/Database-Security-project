# Member 2 - Authentication & RBAC (SRMS)

SQL Server module covering user authentication with salted password hashing, session management, role-based access control (GRANT / REVOKE / DENY), administrative user management, and the Part B role-request workflow for the Student Records Management System (SRMS).

Everything is written in T-SQL. The GUI (Member 5) interacts with the database through stored procedures and the `srms_app` SQL login.

## Requirements
- Microsoft SQL Server (Express is supported) and SQL Server Management Studio (SSMS) with **Mixed Mode** authentication enabled (required for the `srms_app` SQL login).
- Administrative privileges (`sysadmin` / appropriate security permissions) to configure logins, database roles, and permissions.
- Base SRMS schema and sample data already created on the target database (such as `SRMS_DB`), including `FailedLogins` and `LockoutUntil` columns on `USERS` and the `ROLE_REQUESTS` table.

## Run Order (Open each file in SSMS and execute)
| # | File | What it does | Expected result |
|---|------|--------------|-----------------|
| 1 | Base schema & seed scripts | Creates SRMS tables and initial sample data | No errors |
| 2 | `setup.sql` | Creates authentication and RBAC supporting objects, permissions, password functions, and hashes sample passwords | Supporting objects created and password verification succeeds |
| 3 | `procedures.sql` | Creates authentication, session, administrative, and role-request stored procedures | Stored procedures created with no errors |
| 4 | `roles_permissions.sql` | Configures database roles, users, and `GRANT` / `DENY` / `REVOKE` permissions | Role and object permissions configured |
| 5 | `Procedures_Verification.sql` | Verifies required stored procedures exist and checks for dynamic SQL usage | All expected procedures found; 0 dynamic SQL matches |

> Always select the intended database before executing each script, and avoid committing real passwords or connection secrets to Git.

## Application Login (`srms_app`)
- Configure the application SQL login (`srms_app`) with a strong password locally before running application permission tests.
- Never commit real credentials or secrets to the repository; keep local connection strings out of Git.
- Execute application-level permission tests using the `srms_app` SQL login rather than a `sysadmin` account.

## Tests
Run the test scripts after setup, procedures, and permissions are in place (preferably against a dedicated test database):

| File | What it tests |
|------|----------------|
| `Session_Timeout_test.sql` | Tests session expiration, session validation, logout invalidation, and sliding timeout behavior |
| `App_Login_Permissions_test.sql` | Tests application-level restrictions on direct table access under the `srms_app` login (expects permission denial / error 229) |
| `RBAC_Permission_Role_tests.sql` | Tests role membership, permission behavior (`GRANT` / `DENY` / `REVOKE`), and stored procedure execution rights across roles |

Supported roles in the module: **Admin**, **Instructor**, **Teaching Assistant (TA)**, **Student**, and **Guest**.

## How Security Works
- **Passwords**: Salted `SHA2_512` password hashing with a random salt per user; plain-text passwords are never stored.
- **Login & Lockout**: Authenticates credentials, enforces account lockout after repeated failed attempts, logs security events to `AUDIT_LOG`, and issues session tokens.
- **Sessions**: Tracks active sessions with expiration and sliding idle timeout, and invalidates sessions on logout.
- **RBAC & Ownership Chaining**: Permissions are stored in `ROLE_PERMISSION` and enforced via `usp_CheckAccess` at the start of procedures, while SQL roles restrict direct table access (`DENY` on tables, `GRANT EXECUTE` on allowed procedures).
- **SQL Injection Prevention**: Stored procedures avoid dynamic SQL (verified by `Procedures_Verification.sql`), and the GUI should always use parameterized commands.

## Rules for Team Procedures (Members 3, 4, 5)
1. Create procedures in `dbo` with the `usp_` prefix and avoid dynamic SQL.
2. Call `usp_CheckAccess` to validate the session and check the required permission code, using the returned user/role/clearance context rather than trusting client-supplied identity or role values.
3. Grant `EXECUTE` on new procedures only to the intended SQL roles and `srms_app` / application role as required.
4. Include any new tables in the permission/denial configuration and register new permission codes in `ROLE_PERMISSION`.

## For the GUI (Member 5)
- Connect using the `srms_app` login and parameterized queries/commands.
- Authenticate via `usp_Login`, pass the returned session token on subsequent procedure calls, and call `usp_Logout` on sign-out.
- Use returned role permissions to tailor UI visibility while relying on SQL Server procedures and `usp_CheckAccess` as the real security boundary.

## Part B - Role Requests
Users in eligible roles (`Student` / `TA`) can submit role upgrade requests with a reason, while `Admin` users review pending requests to approve or reject them (without reviewing their own request), with actions recorded in the audit log.

## Known Limitations & Open Decisions
- Password hashing uses salted `SHA2_512` in T-SQL rather than a dedicated slow KDF (such as bcrypt/PBKDF2).
- Confirm with the team whether approving a role request also updates `ClearanceLevel` or leaves it unchanged.
- Confirm public/guest access requirements and supporting procedures with the relevant team members.
```[cite: 10, 14]
