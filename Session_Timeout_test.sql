USE SRMS_DB;
GO
SET NOCOUNT ON;

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    SELECT
        COLUMN_NAME,
        DATA_TYPE,
        IS_NULLABLE
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = 'dbo'
      AND TABLE_NAME = 'SESSIONS'
    ORDER BY ORDINAL_POSITION;

    SELECT dbo.fn_SessionIdleMinutes() AS IdleTimeoutMinutes;

    EXEC sp_helptext N'dbo.usp_ValidateSession';

    SELECT
        SessionToken,
        UserID,
        CreatedAt,
        LastActivity,
        ExpiresAt,
        IsActive
    FROM dbo.SESSIONS
    ORDER BY CreatedAt DESC;

    DECLARE @TestUserID INT;
    DECLARE @ExpiredToken UNIQUEIDENTIFIER = NEWID();
    DECLARE @LoggedOutToken UNIQUEIDENTIFIER = NEWID();
    DECLARE @ValidToken UNIQUEIDENTIFIER = NEWID();

    DECLARE @OutUserID INT;
    DECLARE @OutRole NVARCHAR(20);
    DECLARE @OutClearance INT;

    DECLARE @Results TABLE
    (
        TestName NVARCHAR(100),
        Result NVARCHAR(10),
        Details NVARCHAR(200)
    );

    SELECT TOP (1)
        @TestUserID = UserID
    FROM dbo.USERS
    WHERE IsActive = 1
    ORDER BY UserID;

    IF @TestUserID IS NULL
        THROW 50000, N'No active user found for session tests.', 1;

    INSERT INTO dbo.SESSIONS
    (
        SessionToken,
        UserID,
        CreatedAt,
        LastActivity,
        ExpiresAt,
        IsActive
    )
    VALUES
    (
        @ExpiredToken,
        @TestUserID,
        DATEADD(MINUTE, -60, SYSDATETIME()),
        DATEADD(MINUTE, -60, SYSDATETIME()),
        DATEADD(MINUTE, -31, SYSDATETIME()),
        1
    );

    INSERT INTO dbo.SESSIONS
    (
        SessionToken,
        UserID,
        CreatedAt,
        LastActivity,
        ExpiresAt,
        IsActive
    )
    VALUES
    (
        @LoggedOutToken,
        @TestUserID,
        SYSDATETIME(),
        SYSDATETIME(),
        DATEADD(MINUTE, 30, SYSDATETIME()),
        0
    );

    INSERT INTO dbo.SESSIONS
    (
        SessionToken,
        UserID,
        CreatedAt,
        LastActivity,
        ExpiresAt,
        IsActive
    )
    VALUES
    (
        @ValidToken,
        @TestUserID,
        SYSDATETIME(),
        SYSDATETIME(),
        DATEADD(MINUTE, 30, SYSDATETIME()),
        1
    );

    SET @OutUserID = NULL;
    SET @OutRole = NULL;
    SET @OutClearance = NULL;

    BEGIN TRY
        EXEC dbo.usp_ValidateSession
            @ExpiredToken,
            @OutUserID OUTPUT,
            @OutRole OUTPUT,
            @OutClearance OUTPUT;

        INSERT INTO @Results
        VALUES
        (
            N'Expired session rejected',
            N'FAIL',
            N'Expired session was accepted.'
        );
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50003
            INSERT INTO @Results
            VALUES
            (
                N'Expired session rejected',
                N'PASS',
                N'Expired session was rejected.'
            );
        ELSE
            THROW;
    END CATCH;

    SET @OutUserID = NULL;
    SET @OutRole = NULL;
    SET @OutClearance = NULL;

    BEGIN TRY
        EXEC dbo.usp_ValidateSession
            @LoggedOutToken,
            @OutUserID OUTPUT,
            @OutRole OUTPUT,
            @OutClearance OUTPUT;

        INSERT INTO @Results
        VALUES
        (
            N'Logged-out session rejected',
            N'FAIL',
            N'Logged-out session was accepted.'
        );
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50003
            INSERT INTO @Results
            VALUES
            (
                N'Logged-out session rejected',
                N'PASS',
                N'Logged-out session was rejected.'
            );
        ELSE
            THROW;
    END CATCH;

    SET @OutUserID = NULL;
    SET @OutRole = NULL;
    SET @OutClearance = NULL;

    BEGIN TRY
        EXEC dbo.usp_ValidateSession
            @ValidToken,
            @OutUserID OUTPUT,
            @OutRole OUTPUT,
            @OutClearance OUTPUT;

        IF @OutUserID = @TestUserID
           AND @OutRole IS NOT NULL
           AND @OutClearance IS NOT NULL
            INSERT INTO @Results
            VALUES
            (
                N'Valid session accepted',
                N'PASS',
                N'Valid session returned user, role and clearance.'
            );
        ELSE
            INSERT INTO @Results
            VALUES
            (
                N'Valid session accepted',
                N'FAIL',
                N'Valid session returned incomplete user data.'
            );
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50003
            INSERT INTO @Results
            VALUES
            (
                N'Valid session accepted',
                N'FAIL',
                N'Valid session was rejected.'
            );
        ELSE
            THROW;
    END CATCH;

    IF EXISTS
    (
        SELECT 1
        FROM dbo.SESSIONS
        WHERE SessionToken = @ValidToken
          AND ExpiresAt > DATEADD(MINUTE, 25, SYSDATETIME())
          AND LastActivity > DATEADD(MINUTE, -1, SYSDATETIME())
    )
        INSERT INTO @Results
        VALUES
        (
            N'Sliding timeout extended',
            N'PASS',
            N'LastActivity and ExpiresAt were extended.'
        );
    ELSE
        INSERT INTO @Results
        VALUES
        (
            N'Sliding timeout extended',
            N'FAIL',
            N'Session activity or expiry was not extended.'
        );

    DELETE FROM dbo.SESSIONS
    WHERE SessionToken IN
    (
        @ExpiredToken,
        @LoggedOutToken,
        @ValidToken
    );

    COMMIT TRANSACTION;

    SELECT
        TestName,
        Result,
        Details
    FROM @Results;

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;

    THROW;
END CATCH;
GO
