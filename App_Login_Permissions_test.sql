SET NOCOUNT ON;

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Select SRMS_DB before running this test.', 1;

IF SUSER_SNAME() <> N'srms_app'
    THROW 50001, N'This test must run using the srms_app login.', 1;

IF IS_SRVROLEMEMBER(N'sysadmin') = 1
    THROW 50002, N'This test must not run as sysadmin.', 1;

DECLARE @Results TABLE
(
    TestName NVARCHAR(100),
    Expected NVARCHAR(20),
    Actual NVARCHAR(20),
    Result NVARCHAR(10)
);

DECLARE @ErrorNumber INT = 0;

SELECT
    SUSER_SNAME() AS CurrentLogin,
    USER_NAME() AS CurrentUser,
    IS_SRVROLEMEMBER(N'sysadmin') AS IsSysadmin,
    HAS_PERMS_BY_NAME(
        N'dbo.usp_Audit',
        N'OBJECT',
        N'EXECUTE'
    ) AS CanExecuteAudit;

BEGIN TRY
    EXEC dbo.usp_Audit
        @UserID = 2,
        @Action = N'TEST',
        @ObjectName = N'TEST',
        @Decision = N'TEST',
        @Reason = N'Permission test';

    INSERT INTO @Results
    VALUES
    (
        N'Direct usp_Audit execution denied',
        N'229',
        N'0',
        N'FAIL'
    );
END TRY
BEGIN CATCH
    SET @ErrorNumber = ERROR_NUMBER();

    INSERT INTO @Results
    VALUES
    (
        N'Direct usp_Audit execution denied',
        N'229',
        CAST(@ErrorNumber AS NVARCHAR(20)),
        CASE WHEN @ErrorNumber = 229 THEN N'PASS' ELSE N'FAIL' END
    );
END CATCH;

SET @ErrorNumber = 0;

BEGIN TRY
    EXEC (N'SELECT TOP 1 * FROM dbo.USERS');

    INSERT INTO @Results
    VALUES
    (
        N'Direct SELECT on USERS denied',
        N'229',
        N'0',
        N'FAIL'
    );
END TRY
BEGIN CATCH
    SET @ErrorNumber = ERROR_NUMBER();

    INSERT INTO @Results
    VALUES
    (
        N'Direct SELECT on USERS denied',
        N'229',
        CAST(@ErrorNumber AS NVARCHAR(20)),
        CASE WHEN @ErrorNumber = 229 THEN N'PASS' ELSE N'FAIL' END
    );
END CATCH;

SET @ErrorNumber = 0;

BEGIN TRY
    EXEC (N'SELECT TOP 1 * FROM dbo.GRADES');

    INSERT INTO @Results
    VALUES
    (
        N'Direct SELECT on GRADES denied',
        N'229',
        N'0',
        N'FAIL'
    );
END TRY
BEGIN CATCH
    SET @ErrorNumber = ERROR_NUMBER();

    INSERT INTO @Results
    VALUES
    (
        N'Direct SELECT on GRADES denied',
        N'229',
        CAST(@ErrorNumber AS NVARCHAR(20)),
        CASE WHEN @ErrorNumber = 229 THEN N'PASS' ELSE N'FAIL' END
    );
END CATCH;

SET @ErrorNumber = 0;

DECLARE @Token UNIQUEIDENTIFIER;

BEGIN TRY
    EXEC dbo.usp_Login
        @Username = N'guest1',
        @Password = N'Pass123!',
        @SessionToken = @Token OUTPUT;

    IF @Token IS NOT NULL
    BEGIN
        EXEC dbo.usp_Logout @SessionToken = @Token;

        INSERT INTO @Results
        VALUES (N'Login through procedure works', N'OK', N'OK', N'PASS');
    END
    ELSE
        INSERT INTO @Results
        VALUES (N'Login through procedure works', N'OK', N'No token', N'FAIL');
END TRY
BEGIN CATCH
    INSERT INTO @Results
    VALUES
    (
        N'Login through procedure works',
        N'OK',
        CAST(ERROR_NUMBER() AS NVARCHAR(20)),
        N'FAIL'
    );
END CATCH;

SELECT
    TestName,
    Expected,
    Actual,
    Result
FROM @Results
ORDER BY TestName;
GO
