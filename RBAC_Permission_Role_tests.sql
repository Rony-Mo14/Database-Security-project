USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Select SRMS_DB before running this test.', 1;
GO

IF DATABASE_PRINCIPAL_ID(N'srms_u_Student') IS NULL
    THROW 50001, N'srms_u_Student is missing. Run the RBAC setup first.', 1;
GO

SELECT
    DB_NAME() AS CurrentDatabase,
    IS_SRVROLEMEMBER(N'sysadmin') AS IsSysadmin,
    SERVERPROPERTY('IsIntegratedSecurityOnly') AS WindowsAuthOnly;
GO

SELECT
    name,
    type_desc
FROM sys.database_principals
WHERE name IN (
    N'srms_Admin',
    N'srms_Instructor',
    N'srms_TA',
    N'srms_Student',
    N'srms_Guest',
    N'srms_app_user'
);
GO

SELECT
    name,
    type_desc,
    is_disabled
FROM sys.server_principals
WHERE name = N'srms_app';
GO

SELECT
    RoleName = r.name,
    MemberName = m.name
FROM sys.database_role_members drm
JOIN sys.database_principals r
    ON drm.role_principal_id = r.principal_id
JOIN sys.database_principals m
    ON drm.member_principal_id = m.principal_id
WHERE r.name LIKE N'srms[_]%'
ORDER BY r.name, m.name;
GO

SELECT
    Principal = USER_NAME(grantee_principal_id),
    State = state_desc,
    Permission = permission_name,
    ObjectName = OBJECT_NAME(major_id)
FROM sys.database_permissions
WHERE USER_NAME(grantee_principal_id) LIKE N'srms[_]%'
ORDER BY Principal, ObjectName, Permission;
GO

BEGIN TRANSACTION;

CREATE TABLE dbo.RBAC_Permission_Test
(
    ID INT
);

GRANT SELECT ON OBJECT::dbo.RBAC_Permission_Test TO srms_Student;

EXECUTE AS USER = N'srms_u_Student';

SELECT
    N'GRANT SELECT' AS TestName,
    HAS_PERMS_BY_NAME(N'dbo.RBAC_Permission_Test', N'OBJECT', N'SELECT') AS HasPermission;

REVERT;

DENY SELECT ON OBJECT::dbo.RBAC_Permission_Test TO srms_u_Student;

EXECUTE AS USER = N'srms_u_Student';

SELECT
    N'DENY overrides GRANT' AS TestName,
    HAS_PERMS_BY_NAME(N'dbo.RBAC_Permission_Test', N'OBJECT', N'SELECT') AS HasPermission;

REVERT;

REVOKE SELECT ON OBJECT::dbo.RBAC_Permission_Test FROM srms_u_Student;

EXECUTE AS USER = N'srms_u_Student';

SELECT
    N'REVOKE DENY' AS TestName,
    HAS_PERMS_BY_NAME(N'dbo.RBAC_Permission_Test', N'OBJECT', N'SELECT') AS HasPermission;

REVERT;

REVOKE SELECT ON OBJECT::dbo.RBAC_Permission_Test FROM srms_Student;

EXECUTE AS USER = N'srms_u_Student';

SELECT
    N'REVOKE GRANT' AS TestName,
    HAS_PERMS_BY_NAME(N'dbo.RBAC_Permission_Test', N'OBJECT', N'SELECT') AS HasPermission;

REVERT;

ROLLBACK TRANSACTION;
GO

EXECUTE AS USER = N'srms_u_Admin';

SELECT
    N'Admin' AS RoleName,
    HAS_PERMS_BY_NAME(N'dbo.usp_Login', N'OBJECT', N'EXECUTE') AS CanLogin,
    HAS_PERMS_BY_NAME(N'dbo.usp_GetSession', N'OBJECT', N'EXECUTE') AS CanGetSession,
    HAS_PERMS_BY_NAME(N'dbo.usp_CheckAccess', N'OBJECT', N'EXECUTE') AS CanCheckAccess,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_ListUsers', N'OBJECT', N'EXECUTE') AS CanListUsers,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_CreateUser', N'OBJECT', N'EXECUTE') AS CanCreateUser,
    HAS_PERMS_BY_NAME(N'dbo.usp_DecideRoleRequest', N'OBJECT', N'EXECUTE') AS CanReviewRequests,
    HAS_PERMS_BY_NAME(N'dbo.usp_SubmitRoleRequest', N'OBJECT', N'EXECUTE') AS CanSubmitRequest;

REVERT;
GO

EXECUTE AS USER = N'srms_u_Instructor';

SELECT
    N'Instructor' AS RoleName,
    HAS_PERMS_BY_NAME(N'dbo.usp_Login', N'OBJECT', N'EXECUTE') AS CanLogin,
    HAS_PERMS_BY_NAME(N'dbo.usp_GetSession', N'OBJECT', N'EXECUTE') AS CanGetSession,
    HAS_PERMS_BY_NAME(N'dbo.usp_CheckAccess', N'OBJECT', N'EXECUTE') AS CanCheckAccess,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_ListUsers', N'OBJECT', N'EXECUTE') AS CanListUsers,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_CreateUser', N'OBJECT', N'EXECUTE') AS CanCreateUser,
    HAS_PERMS_BY_NAME(N'dbo.usp_DecideRoleRequest', N'OBJECT', N'EXECUTE') AS CanReviewRequests,
    HAS_PERMS_BY_NAME(N'dbo.usp_SubmitRoleRequest', N'OBJECT', N'EXECUTE') AS CanSubmitRequest;

REVERT;
GO

EXECUTE AS USER = N'srms_u_TA';

SELECT
    N'TA' AS RoleName,
    HAS_PERMS_BY_NAME(N'dbo.usp_Login', N'OBJECT', N'EXECUTE') AS CanLogin,
    HAS_PERMS_BY_NAME(N'dbo.usp_GetSession', N'OBJECT', N'EXECUTE') AS CanGetSession,
    HAS_PERMS_BY_NAME(N'dbo.usp_CheckAccess', N'OBJECT', N'EXECUTE') AS CanCheckAccess,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_ListUsers', N'OBJECT', N'EXECUTE') AS CanListUsers,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_CreateUser', N'OBJECT', N'EXECUTE') AS CanCreateUser,
    HAS_PERMS_BY_NAME(N'dbo.usp_DecideRoleRequest', N'OBJECT', N'EXECUTE') AS CanReviewRequests,
    HAS_PERMS_BY_NAME(N'dbo.usp_SubmitRoleRequest', N'OBJECT', N'EXECUTE') AS CanSubmitRequest;

REVERT;
GO

EXECUTE AS USER = N'srms_u_Student';

SELECT
    N'Student' AS RoleName,
    HAS_PERMS_BY_NAME(N'dbo.usp_Login', N'OBJECT', N'EXECUTE') AS CanLogin,
    HAS_PERMS_BY_NAME(N'dbo.usp_GetSession', N'OBJECT', N'EXECUTE') AS CanGetSession,
    HAS_PERMS_BY_NAME(N'dbo.usp_CheckAccess', N'OBJECT', N'EXECUTE') AS CanCheckAccess,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_ListUsers', N'OBJECT', N'EXECUTE') AS CanListUsers,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_CreateUser', N'OBJECT', N'EXECUTE') AS CanCreateUser,
    HAS_PERMS_BY_NAME(N'dbo.usp_DecideRoleRequest', N'OBJECT', N'EXECUTE') AS CanReviewRequests,
    HAS_PERMS_BY_NAME(N'dbo.usp_SubmitRoleRequest', N'OBJECT', N'EXECUTE') AS CanSubmitRequest;

REVERT;
GO

EXECUTE AS USER = N'srms_u_Guest';

SELECT
    N'Guest' AS RoleName,
    HAS_PERMS_BY_NAME(N'dbo.usp_Login', N'OBJECT', N'EXECUTE') AS CanLogin,
    HAS_PERMS_BY_NAME(N'dbo.usp_GetSession', N'OBJECT', N'EXECUTE') AS CanGetSession,
    HAS_PERMS_BY_NAME(N'dbo.usp_CheckAccess', N'OBJECT', N'EXECUTE') AS CanCheckAccess,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_ListUsers', N'OBJECT', N'EXECUTE') AS CanListUsers,
    HAS_PERMS_BY_NAME(N'dbo.usp_Admin_CreateUser', N'OBJECT', N'EXECUTE') AS CanCreateUser,
    HAS_PERMS_BY_NAME(N'dbo.usp_DecideRoleRequest', N'OBJECT', N'EXECUTE') AS CanReviewRequests,
    HAS_PERMS_BY_NAME(N'dbo.usp_SubmitRoleRequest', N'OBJECT', N'EXECUTE') AS CanSubmitRequest;

REVERT;
GO