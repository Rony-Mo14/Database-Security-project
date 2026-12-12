
USE SRMS_DB_TEST;
GO

IF DB_NAME() <> N'SRMS_DB_TEST'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF SUSER_ID(N'srms_app') IS NULL
    THROW 50000, N'SQL Login srms_app does not exist. Script stopped.', 1;

IF USER_ID(N'srms_app_user') IS NULL
    CREATE USER srms_app_user FOR LOGIN srms_app WITH DEFAULT_SCHEMA = dbo;

IF EXISTS (
    SELECT Expected.Name
    FROM (VALUES
        (N'usp_Login'),
        (N'usp_Logout'),
        (N'usp_GetSession'),
        (N'usp_CheckAccess'),
        (N'usp_Audit'),
        (N'usp_SetPassword'),
        (N'usp_Admin_ListUsers'),
        (N'usp_Admin_CreateUser'),
        (N'usp_Admin_UpdateUser'),
        (N'usp_Admin_ResetPassword'),
        (N'usp_ListPendingRoleRequests'),
        (N'usp_DecideRoleRequest'),
        (N'usp_SubmitRoleRequest')
    ) AS Expected(Name)
    LEFT JOIN sys.procedures P ON P.name = Expected.Name
    WHERE P.object_id IS NULL
)
    THROW 50000, N'Required stored procedures are missing. Script stopped.', 1;

IF DATABASE_PRINCIPAL_ID(N'srms_Admin') IS NULL CREATE ROLE srms_Admin;
IF DATABASE_PRINCIPAL_ID(N'srms_Instructor') IS NULL CREATE ROLE srms_Instructor;
IF DATABASE_PRINCIPAL_ID(N'srms_TA') IS NULL CREATE ROLE srms_TA;
IF DATABASE_PRINCIPAL_ID(N'srms_Student') IS NULL CREATE ROLE srms_Student;
IF DATABASE_PRINCIPAL_ID(N'srms_Guest') IS NULL CREATE ROLE srms_Guest;

-- Test users for EXECUTE AS tests
IF DATABASE_PRINCIPAL_ID(N'srms_u_Admin') IS NULL
    CREATE USER srms_u_Admin WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'srms_u_Instructor') IS NULL
    CREATE USER srms_u_Instructor WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'srms_u_TA') IS NULL
    CREATE USER srms_u_TA WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'srms_u_Student') IS NULL
    CREATE USER srms_u_Student WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'srms_u_Guest') IS NULL
    CREATE USER srms_u_Guest WITHOUT LOGIN;

IF IS_ROLEMEMBER(N'srms_Admin', N'srms_u_Admin') = 0
    ALTER ROLE srms_Admin ADD MEMBER srms_u_Admin;
IF IS_ROLEMEMBER(N'srms_Instructor', N'srms_u_Instructor') = 0
    ALTER ROLE srms_Instructor ADD MEMBER srms_u_Instructor;
IF IS_ROLEMEMBER(N'srms_TA', N'srms_u_TA') = 0
    ALTER ROLE srms_TA ADD MEMBER srms_u_TA;
IF IS_ROLEMEMBER(N'srms_Student', N'srms_u_Student') = 0
    ALTER ROLE srms_Student ADD MEMBER srms_u_Student;
IF IS_ROLEMEMBER(N'srms_Guest', N'srms_u_Guest') = 0
    ALTER ROLE srms_Guest ADD MEMBER srms_u_Guest;

DECLARE @Tables TABLE (TableName SYSNAME);

INSERT INTO @Tables (TableName)
VALUES
(N'ATTENDANCE'),
(N'AUDIT_LOG'),
(N'COURSE'),
(N'DATA_CLASSIFICATION'),
(N'ENROLLMENT'),
(N'GRADES'),
(N'INSTRUCTOR'),
(N'ROLE_PERMISSION'),
(N'ROLE_REQUESTS'),
(N'SESSIONS'),
(N'STUDENT'),
(N'TEACHING_ASSIGNMENT'),
(N'USERS');

IF EXISTS (
    SELECT 1
    FROM @Tables T
    WHERE OBJECT_ID(N'dbo.' + T.TableName, N'U') IS NULL
)
    THROW 50000, N'Required tables are missing. Script stopped.', 1;

DECLARE @Principals TABLE (PrincipalName SYSNAME);

INSERT INTO @Principals (PrincipalName)
VALUES
(N'srms_Admin'),
(N'srms_Instructor'),
(N'srms_TA'),
(N'srms_Student'),
(N'srms_Guest'),
(N'srms_app_user');

DECLARE @TableName SYSNAME;
DECLARE @PrincipalName SYSNAME;
DECLARE @SQL NVARCHAR(MAX);

DECLARE PermissionCursor CURSOR LOCAL FAST_FORWARD FOR
SELECT T.TableName, P.PrincipalName
FROM @Tables T
CROSS JOIN @Principals P;

OPEN PermissionCursor;

FETCH NEXT FROM PermissionCursor INTO @TableName, @PrincipalName;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @SQL =
        N'REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.'
        + QUOTENAME(@TableName)
        + N' FROM ' + QUOTENAME(@PrincipalName) + N';'
        + N' DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.'
        + QUOTENAME(@TableName)
        + N' TO ' + QUOTENAME(@PrincipalName) + N';';

    EXEC sys.sp_executesql @SQL;

    FETCH NEXT FROM PermissionCursor INTO @TableName, @PrincipalName;
END;

CLOSE PermissionCursor;
DEALLOCATE PermissionCursor;

GRANT EXECUTE ON dbo.usp_Login
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

GRANT EXECUTE ON dbo.usp_Logout
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

GRANT EXECUTE ON dbo.usp_GetSession
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

GRANT EXECUTE ON dbo.usp_CheckAccess
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

DENY EXECUTE ON dbo.usp_Audit
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

DENY EXECUTE ON dbo.usp_SetPassword
TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

GRANT EXECUTE ON dbo.usp_Admin_ListUsers
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_Admin_ListUsers
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_Admin_CreateUser
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_Admin_CreateUser
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_Admin_UpdateUser
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_Admin_UpdateUser
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_Admin_ResetPassword
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_Admin_ResetPassword
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_ListPendingRoleRequests
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_ListPendingRoleRequests
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_DecideRoleRequest
TO srms_Admin, srms_app_user;
DENY EXECUTE ON dbo.usp_DecideRoleRequest
TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

GRANT EXECUTE ON dbo.usp_SubmitRoleRequest
TO srms_TA, srms_Student, srms_app_user;

DENY EXECUTE ON dbo.usp_SubmitRoleRequest
TO srms_Admin, srms_Instructor, srms_Guest;

--verify roles
SELECT
    name AS RoleName
FROM sys.database_principals
WHERE name IN (
    N'srms_Admin',
    N'srms_Instructor',
    N'srms_TA',
    N'srms_Student',
    N'srms_Guest'
)
AND type = 'R'
ORDER BY name;

--verify permissions
SELECT
    USER_NAME(grantee_principal_id) AS Principal,
    state_desc,
    permission_name,
    OBJECT_NAME(major_id) AS ObjectName
FROM sys.database_permissions
WHERE class = 1
AND USER_NAME(grantee_principal_id) LIKE N'srms[_]%'
ORDER BY Principal, ObjectName, permission_name;
