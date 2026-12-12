USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB'
BEGIN
    THROW 50000, N'Wrong database. Select SRMS_DB before running this script.', 1;
END;
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
BEGIN
    THROW 50001, N'dbo.USERS is missing. Run the main schema script first.', 1;
END;

IF COL_LENGTH(N'dbo.USERS', N'UserID') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'PasswordHash') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'FailedLogins') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'LockoutUntil') IS NULL
BEGIN
    THROW 50002, N'Required USERS columns are missing. Script stopped.', 1;
END;

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'UserID') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'PasswordHash') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'FailedLogins') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'LockoutUntil') IS NULL
BEGIN
    THROW 50001, N'Users schema validation failed. Script stopped.', 1;
END;

IF OBJECT_ID(N'dbo.ROLE_PERMISSION', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ROLE_PERMISSION
    (
        Role NVARCHAR(20) NOT NULL,
        PermissionCode NVARCHAR(50) NOT NULL,
        CONSTRAINT PK_ROLE_PERMISSION PRIMARY KEY (Role, PermissionCode),
        CONSTRAINT CK_ROLE_PERMISSION_Role
            CHECK (Role IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest'))
    );
END;

IF OBJECT_ID(N'dbo.SESSIONS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SESSIONS
    (
        SessionToken UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT PK_SESSIONS PRIMARY KEY,
        UserID INT NOT NULL
            CONSTRAINT FK_SESSIONS_USERS REFERENCES dbo.USERS(UserID),
        CreatedAt DATETIME NOT NULL
            CONSTRAINT DF_SESSIONS_CreatedAt DEFAULT GETDATE(),
        LastActivity DATETIME NOT NULL
            CONSTRAINT DF_SESSIONS_LastActivity DEFAULT GETDATE(),
        ExpiresAt DATETIME NOT NULL,
        IsActive BIT NOT NULL
            CONSTRAINT DF_SESSIONS_IsActive DEFAULT 1
    );
END;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_SESSIONS_UserID'
      AND object_id = OBJECT_ID(N'dbo.SESSIONS')
)
BEGIN
    CREATE INDEX IX_SESSIONS_UserID
        ON dbo.SESSIONS(UserID);
END;
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR OBJECT_ID(N'dbo.ROLE_PERMISSION', N'U') IS NULL
BEGIN
    THROW 50001, N'Required tables are missing. Run the schema and setup steps first.', 1;
END;

DECLARE @Permissions TABLE
(
    Role NVARCHAR(20),
    PermissionCode NVARCHAR(50)
);

INSERT INTO @Permissions (Role, PermissionCode)
VALUES
(N'Admin',N'VIEW_OWN_PROFILE'),
(N'Admin',N'EDIT_OWN_PROFILE'),
(N'Admin',N'VIEW_GRADES'),
(N'Admin',N'EDIT_GRADES'),
(N'Admin',N'VIEW_ATTENDANCE'),
(N'Admin',N'EDIT_ATTENDANCE'),
(N'Admin',N'MANAGE_USERS'),
(N'Admin',N'VIEW_PUBLIC_COURSES'),
(N'Admin',N'REVIEW_ROLE_REQUESTS'),
(N'Instructor',N'VIEW_OWN_PROFILE'),
(N'Instructor',N'EDIT_OWN_PROFILE'),
(N'Instructor',N'VIEW_GRADES'),
(N'Instructor',N'EDIT_GRADES'),
(N'Instructor',N'VIEW_ATTENDANCE'),
(N'Instructor',N'EDIT_ATTENDANCE'),
(N'Instructor',N'VIEW_PUBLIC_COURSES'),
(N'TA',N'VIEW_OWN_PROFILE'),
(N'TA',N'EDIT_OWN_PROFILE'),
(N'TA',N'VIEW_ATTENDANCE'),
(N'TA',N'EDIT_ATTENDANCE'),
(N'TA',N'VIEW_ASSIGNED_STUDENTS'),
(N'TA',N'VIEW_PUBLIC_COURSES'),
(N'TA',N'SUBMIT_ROLE_REQUEST'),
(N'Student',N'VIEW_OWN_PROFILE'),
(N'Student',N'VIEW_OWN_ATTENDANCE'),
(N'Student',N'VIEW_OWN_PUBLISHED_GRADES'),
(N'Student',N'VIEW_PUBLIC_COURSES'),
(N'Student',N'SUBMIT_ROLE_REQUEST'),
(N'Guest',N'VIEW_PUBLIC_COURSES');

INSERT INTO dbo.ROLE_PERMISSION (Role, PermissionCode)
SELECT P.Role, P.PermissionCode
FROM @Permissions P
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.ROLE_PERMISSION Existing
    WHERE Existing.Role = P.Role
      AND Existing.PermissionCode = P.PermissionCode
);
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'PasswordHash') IS NULL
BEGIN
    THROW 50001, N'Users schema validation failed. Script stopped.', 1;
END;

EXEC sys.sp_executesql N'
CREATE OR ALTER FUNCTION dbo.fn_HashPassword
(
    @Salt VARBINARY(16),
    @Password NVARCHAR(100)
)
RETURNS VARBINARY(64)
AS
BEGIN
    RETURN HASHBYTES
    (
        N''SHA2_512'',
        @Salt + CONVERT(VARBINARY(200), @Password)
    );
END;
';
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

EXEC sys.sp_executesql N'
CREATE OR ALTER FUNCTION dbo.fn_VerifyPassword
(
    @Stored VARBINARY(256),
    @Password NVARCHAR(100)
)
RETURNS BIT
AS
BEGIN
    IF @Stored IS NULL OR DATALENGTH(@Stored) <> 80
        RETURN 0;

    IF SUBSTRING(@Stored, 17, 64) =
       dbo.fn_HashPassword(SUBSTRING(@Stored, 1, 16), @Password)
        RETURN 1;

    RETURN 0;
END;
';
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

EXEC sys.sp_executesql N'
CREATE OR ALTER FUNCTION dbo.fn_IsStrongPassword
(
    @Password NVARCHAR(100)
)
RETURNS BIT
AS
BEGIN
    IF @Password IS NULL OR LEN(@Password) < 8
        RETURN 0;

    IF @Password COLLATE Latin1_General_BIN NOT LIKE N''%[A-Z]%''
        RETURN 0;

    IF @Password COLLATE Latin1_General_BIN NOT LIKE N''%[a-z]%''
        RETURN 0;

    IF @Password COLLATE Latin1_General_BIN NOT LIKE N''%[0-9]%''
        RETURN 0;

    RETURN 1;
END;
';
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'UserID') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'PasswordHash') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'FailedLogins') IS NULL
   OR COL_LENGTH(N'dbo.USERS', N'LockoutUntil') IS NULL
BEGIN
    THROW 50001, N'Users schema validation failed. Script stopped.', 1;
END;

EXEC sys.sp_executesql N'
CREATE OR ALTER PROCEDURE dbo.usp_SetPassword
    @UserID INT,
    @NewPassword NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF dbo.fn_IsStrongPassword(@NewPassword) = 0
        THROW 50009, N''Password is too weak (min 8 chars, with upper, lower and a digit).'',
        1;

    DECLARE @Salt VARBINARY(16) = CRYPT_GEN_RANDOM(16);

    UPDATE dbo.USERS
    SET PasswordHash = @Salt + dbo.fn_HashPassword(@Salt, @NewPassword),
        FailedLogins = 0,
        LockoutUntil = NULL
    WHERE UserID = @UserID;

    IF @@ROWCOUNT = 0
        THROW 50005, N''User not found.'', 1;
END;
';
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

-- Replace the dummy hashes (0x1111 ...) of the sample accounts with salted hashes.
-- Test password: Pass123!  (only accounts that are not hashed yet are changed)
DECLARE @id INT, @pw NVARCHAR(100) = N'Pass123!';
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT UserID FROM dbo.USERS WHERE DATALENGTH(PasswordHash) <> 80 OR PasswordHash IS NULL;
OPEN c;
FETCH NEXT FROM c INTO @id;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.usp_SetPassword @UserID = @id, @NewPassword = @pw;
    FETCH NEXT FROM c INTO @id;
END;
CLOSE c;
DEALLOCATE c;
GO

IF DB_NAME() <> N'SRMS_DB'
    THROW 50000, N'Wrong database. Script stopped.', 1;

IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR OBJECT_ID(N'dbo.ROLE_PERMISSION', N'U') IS NULL
   OR OBJECT_ID(N'dbo.SESSIONS', N'U') IS NULL
BEGIN
    THROW 50001, N'Required tables are missing. Setup is incomplete.', 1;
END;

SELECT name AS TableName
FROM sys.tables
WHERE name IN (N'ROLE_PERMISSION', N'SESSIONS')
ORDER BY name;

SELECT Role, COUNT(*) AS Permissions
FROM dbo.ROLE_PERMISSION
GROUP BY Role
ORDER BY Role;

SELECT name AS FunctionName
FROM sys.objects
WHERE type = 'FN'
  AND name IN
  (
      N'fn_HashPassword',
      N'fn_VerifyPassword',
      N'fn_IsStrongPassword'
  )
ORDER BY name;

SELECT name AS ProcedureName
FROM sys.procedures
WHERE schema_id = SCHEMA_ID(N'dbo')
  AND name = N'usp_SetPassword';

SELECT
    COUNT(*) AS Users,
    SUM(CASE WHEN DATALENGTH(PasswordHash) = 80 THEN 1 ELSE 0 END) AS Hashed80,
    SUM(CASE WHEN dbo.fn_VerifyPassword(PasswordHash, N'Pass123!') = 1 THEN 1 ELSE 0 END) AS VerifiedWithTestPassword
FROM dbo.USERS;
GO