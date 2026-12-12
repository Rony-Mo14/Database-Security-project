USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB'
BEGIN
    THROW 50000, N'Wrong database. Select SRMS_DB before running this verification script.', 1;
END;
GO

SET NOCOUNT ON;

SELECT
    expected.name AS ProcedureName,
    CASE
        WHEN p.object_id IS NOT NULL THEN 'EXISTS'
        ELSE 'MISSING'
    END AS VerificationStatus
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
) AS expected(name)
LEFT JOIN sys.procedures p
    ON p.name = expected.name
   AND p.schema_id = SCHEMA_ID(N'dbo')
ORDER BY expected.name;

SELECT
    OBJECT_SCHEMA_NAME(m.object_id) AS SchemaName,
    OBJECT_NAME(m.object_id) AS ProcedureWithDynamicSQL
FROM sys.sql_modules m
JOIN sys.procedures p
    ON p.object_id = m.object_id
WHERE p.schema_id = SCHEMA_ID(N'dbo')
  AND p.name LIKE N'usp[_]%'
  AND (
       m.definition LIKE N'%sp[_]executesql%'
       OR m.definition LIKE N'%EXEC (%'
       OR m.definition LIKE N'%EXEC(%'
  )
ORDER BY p.name;
GO