USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB'
   OR SUSER_ID(N'srms_app') IS NULL
BEGIN
    RAISERROR(N'Wrong database, or login srms_app does not exist. Script stopped.', 16, 1);
    RETURN;
END;

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF EXISTS
(
    SELECT 1
    FROM (VALUES
        (N'usp_Login'),
        (N'usp_Logout'),
        (N'usp_GetSession'),
        (N'usp_CheckAccess'),
        (N'usp_ValidateSession'),
        (N'usp_Audit'),
        (N'usp_SetPassword'),
        (N'usp_Admin_ListUsers'),
        (N'usp_Admin_CreateUser'),
        (N'usp_Admin_UpdateUser'),
        (N'usp_Admin_ResetPassword'),
        (N'usp_SubmitRoleRequest'),
        (N'usp_ListPendingRoleRequests'),
        (N'usp_DecideRoleRequest')
    ) AS Expected(Name)
    LEFT JOIN sys.procedures P
        ON P.name = Expected.Name
       AND P.schema_id = SCHEMA_ID(N'dbo')
    WHERE P.object_id IS NULL
)
    THROW 50000, N'Required dbo stored procedures are missing. Run 01_setup.sql and 02_procedures.sql first.', 1;

DECLARE @Tables TABLE
(
    TableName SYSNAME
);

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

IF EXISTS
(
    SELECT 1
    FROM @Tables T
    WHERE OBJECT_ID(N'dbo.' + T.TableName, N'U') IS NULL
)
    THROW 50000, N'Required tables are missing. Script stopped.', 1;

IF USER_ID(N'srms_app_user') IS NOT NULL
   AND
   (
       SELECT sid
       FROM sys.database_principals
       WHERE name = N'srms_app_user'
   ) <>
   (
       SELECT sid
       FROM sys.server_principals
       WHERE name = N'srms_app'
   )
    THROW 50000, N'srms_app_user is mapped to a different login. Script stopped.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    IF USER_ID(N'srms_app_user') IS NULL
        CREATE USER srms_app_user
        FOR LOGIN srms_app
        WITH DEFAULT_SCHEMA = dbo;

    IF DATABASE_PRINCIPAL_ID(N'srms_Admin') IS NULL
        CREATE ROLE srms_Admin;

    IF DATABASE_PRINCIPAL_ID(N'srms_Instructor') IS NULL
        CREATE ROLE srms_Instructor;

    IF DATABASE_PRINCIPAL_ID(N'srms_TA') IS NULL
        CREATE ROLE srms_TA;

    IF DATABASE_PRINCIPAL_ID(N'srms_Student') IS NULL
        CREATE ROLE srms_Student;

    IF DATABASE_PRINCIPAL_ID(N'srms_Guest') IS NULL
        CREATE ROLE srms_Guest;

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

    IF ISNULL(IS_ROLEMEMBER(N'srms_Admin', N'srms_u_Admin'), 0) = 0
        ALTER ROLE srms_Admin ADD MEMBER srms_u_Admin;

    IF ISNULL(IS_ROLEMEMBER(N'srms_Instructor', N'srms_u_Instructor'), 0) = 0
        ALTER ROLE srms_Instructor ADD MEMBER srms_u_Instructor;

    IF ISNULL(IS_ROLEMEMBER(N'srms_TA', N'srms_u_TA'), 0) = 0
        ALTER ROLE srms_TA ADD MEMBER srms_u_TA;

    IF ISNULL(IS_ROLEMEMBER(N'srms_Student', N'srms_u_Student'), 0) = 0
        ALTER ROLE srms_Student ADD MEMBER srms_u_Student;

    IF ISNULL(IS_ROLEMEMBER(N'srms_Guest', N'srms_u_Guest'), 0) = 0
        ALTER ROLE srms_Guest ADD MEMBER srms_u_Guest;

    DECLARE @Principals TABLE
    (
        PrincipalName SYSNAME
    );

    INSERT INTO @Principals (PrincipalName)
    VALUES
        (N'srms_Admin'),
        (N'srms_Instructor'),
        (N'srms_TA'),
        (N'srms_Student'),
        (N'srms_Guest'),
        (N'srms_app_user');

    DECLARE
        @TableName SYSNAME,
        @PrincipalName SYSNAME,
        @SQL NVARCHAR(MAX);

    DECLARE PermissionCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT T.TableName, P.PrincipalName
        FROM @Tables T
        CROSS JOIN @Principals P;

    OPEN PermissionCursor;

    FETCH NEXT FROM PermissionCursor
    INTO @TableName, @PrincipalName;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @SQL =
              N'REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.'
            + QUOTENAME(@TableName)
            + N' FROM '
            + QUOTENAME(@PrincipalName)
            + N'; DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.'
            + QUOTENAME(@TableName)
            + N' TO '
            + QUOTENAME(@PrincipalName)
            + N';';

        EXEC sys.sp_executesql @SQL;

        FETCH NEXT FROM PermissionCursor
        INTO @TableName, @PrincipalName;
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

    DENY EXECUTE ON dbo.usp_ValidateSession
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

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF CURSOR_STATUS('local', 'PermissionCursor') >= 0
        CLOSE PermissionCursor;

    IF CURSOR_STATUS('local', 'PermissionCursor') >= -1
        DEALLOCATE PermissionCursor;

    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    THROW;
END CATCH;

SELECT
    name AS RoleName,
    type_desc
FROM sys.database_principals
WHERE name IN
(
    N'srms_Admin',
    N'srms_Instructor',
    N'srms_TA',
    N'srms_Student',
    N'srms_Guest'
)
AND type = 'R'
ORDER BY name;

SELECT
    name AS DbUser,
    type_desc
FROM sys.database_principals
WHERE name LIKE N'srms[_]%'
AND type = 'S'
ORDER BY name;

SELECT
    R.name AS RoleName,
    M.name AS MemberName
FROM sys.database_role_members DRM
JOIN sys.database_principals R
    ON DRM.role_principal_id = R.principal_id
JOIN sys.database_principals M
    ON DRM.member_principal_id = M.principal_id
WHERE R.name LIKE N'srms[_]%'
ORDER BY R.name, M.name;

SELECT
    USER_NAME(grantee_principal_id) AS Principal,
    state_desc,
    permission_name,
    OBJECT_NAME(major_id) AS ObjectName
FROM sys.database_permissions
WHERE class = 1
AND USER_NAME(grantee_principal_id) LIKE N'srms[_]%'
ORDER BY Principal, ObjectName, permission_name;