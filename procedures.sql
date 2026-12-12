USE SRMS_DB;
GO

IF DB_NAME() <> N'SRMS_DB'
   OR OBJECT_ID(N'dbo.SESSIONS', N'U') IS NULL
   OR OBJECT_ID(N'dbo.USERS', N'U') IS NULL
   OR OBJECT_ID(N'dbo.ROLE_PERMISSION', N'U') IS NULL
   OR OBJECT_ID(N'dbo.ROLE_REQUESTS', N'U') IS NULL
   OR OBJECT_ID(N'dbo.AUDIT_LOG', N'U') IS NULL
   OR OBJECT_ID(N'dbo.TEACHING_ASSIGNMENT', N'U') IS NULL
   OR OBJECT_ID(N'dbo.fn_VerifyPassword', N'FN') IS NULL
   OR OBJECT_ID(N'dbo.fn_HashPassword', N'FN') IS NULL
   OR OBJECT_ID(N'dbo.fn_IsStrongPassword', N'FN') IS NULL
   OR OBJECT_ID(N'dbo.usp_SetPassword', N'P') IS NULL
BEGIN
    RAISERROR(N'Wrong database, or 01_setup.sql / required tables are missing. Script stopped.', 16, 1);
    SET NOEXEC ON;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_SessionIdleMinutes()
RETURNS INT
AS
BEGIN
    RETURN 30;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_IsAssignedToCourse
(
    @UserID INT,
    @CourseID INT
)
RETURNS BIT
AS
BEGIN
    IF EXISTS
    (
        SELECT 1
        FROM dbo.TEACHING_ASSIGNMENT
        WHERE UserID = @UserID
          AND CourseID = @CourseID
    )
        RETURN 1;

    RETURN 0;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Audit
    @UserID INT,
    @Action NVARCHAR(50),
    @ObjectName NVARCHAR(128),
    @Decision NVARCHAR(20),
    @Reason NVARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.AUDIT_LOG
        (UserID, Action, ObjectName, Decision, Reason)
    VALUES
        (@UserID, @Action, @ObjectName, @Decision, @Reason);
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ValidateSession
    @SessionToken UNIQUEIDENTIFIER,
    @UserID INT OUTPUT,
    @Role NVARCHAR(20) OUTPUT,
    @ClearanceLevel INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now DATETIME = GETDATE();

    SELECT
        @UserID = NULL,
        @Role = NULL,
        @ClearanceLevel = NULL;

    SELECT
        @UserID = u.UserID,
        @Role = u.Role,
        @ClearanceLevel = u.ClearanceLevel
    FROM dbo.SESSIONS s
    INNER JOIN dbo.USERS u
        ON u.UserID = s.UserID
    WHERE s.SessionToken = @SessionToken
      AND s.IsActive = 1
      AND s.ExpiresAt > @Now
      AND u.IsActive = 1;

    IF @UserID IS NULL
        THROW 50003, N'Session is invalid or expired. Please log in again.', 1;

    UPDATE dbo.SESSIONS
    SET
        LastActivity = @Now,
        ExpiresAt = DATEADD(MINUTE, dbo.fn_SessionIdleMinutes(), @Now)
    WHERE SessionToken = @SessionToken;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_GetSession
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @U INT,
        @R NVARCHAR(20),
        @C INT;

    EXEC dbo.usp_ValidateSession
        @SessionToken,
        @U OUTPUT,
        @R OUTPUT,
        @C OUTPUT;

    SELECT
        s.SessionToken,
        u.UserID,
        u.Username,
        u.Role,
        u.ClearanceLevel,
        u.StudentID,
        u.InstructorID,
        s.ExpiresAt
    FROM dbo.SESSIONS s
    INNER JOIN dbo.USERS u
        ON u.UserID = s.UserID
    WHERE s.SessionToken = @SessionToken;

    SELECT PermissionCode
    FROM dbo.ROLE_PERMISSION
    WHERE Role = @R
    ORDER BY PermissionCode;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CheckAccess
    @SessionToken UNIQUEIDENTIFIER,
    @PermissionCode NVARCHAR(50),
    @UserID INT = NULL OUTPUT,
    @Role NVARCHAR(20) = NULL OUTPUT,
    @ClearanceLevel INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @U INT,
        @R NVARCHAR(20),
        @C INT;

    EXEC dbo.usp_ValidateSession
        @SessionToken,
        @U OUTPUT,
        @R OUTPUT,
        @C OUTPUT;

    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.ROLE_PERMISSION
        WHERE Role = @R
          AND PermissionCode = @PermissionCode
    )
    BEGIN
        DECLARE @why NVARCHAR(200) =
            N'Role ' + @R + N' lacks permission';

        EXEC dbo.usp_Audit
            @U,
            N'CHECK_ACCESS',
            @PermissionCode,
            N'Denied',
            @why;

        THROW 50004, N'Permission denied for your role.', 1;
    END;

    SELECT
        @UserID = @U,
        @Role = @R,
        @ClearanceLevel = @C;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Logout
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @U INT =
    (
        SELECT UserID
        FROM dbo.SESSIONS
        WHERE SessionToken = @SessionToken
          AND IsActive = 1
    );

    UPDATE dbo.SESSIONS
    SET IsActive = 0
    WHERE SessionToken = @SessionToken;

    IF @U IS NOT NULL
    BEGIN
        EXEC dbo.usp_Audit
            @U,
            N'LOGOUT',
            N'SESSIONS',
            N'Allowed',
            NULL;
    END;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Login
    @Username NVARCHAR(50),
    @Password NVARCHAR(100),
    @SessionToken UNIQUEIDENTIFIER = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @MaxFailed INT = 5,
        @LockMinutes INT = 15,
        @Now DATETIME = GETDATE(),
        @UserID INT,
        @Hash VARBINARY(256),
        @IsActive BIT,
        @Failed INT,
        @LockUntil DATETIME,
        @why NVARCHAR(200);

    SELECT
        @UserID = UserID,
        @Hash = PasswordHash,
        @IsActive = IsActive,
        @Failed = FailedLogins,
        @LockUntil = LockoutUntil
    FROM dbo.USERS
    WHERE Username = @Username;

    IF @UserID IS NULL
    BEGIN
        EXEC dbo.usp_Audit
            NULL,
            N'LOGIN',
            N'USERS',
            N'Denied',
            N'Unknown username';

        THROW 50001, N'Invalid username or password.', 1;
    END;

    IF @IsActive = 0
    BEGIN
        EXEC dbo.usp_Audit
            @UserID,
            N'LOGIN',
            N'USERS',
            N'Denied',
            N'Account disabled';

        THROW 50001, N'Invalid username or password.', 1;
    END;

    IF @LockUntil IS NOT NULL AND @LockUntil > @Now
    BEGIN
        EXEC dbo.usp_Audit
            @UserID,
            N'LOGIN',
            N'USERS',
            N'Denied',
            N'Account locked';

        THROW 50002, N'Account is temporarily locked. Try again later.', 1;
    END;

    IF dbo.fn_VerifyPassword(@Hash, @Password) = 0
    BEGIN
        SET @Failed = ISNULL(@Failed, 0) + 1;

        IF @Failed >= @MaxFailed
        BEGIN
            UPDATE dbo.USERS
            SET
                FailedLogins = 0,
                LockoutUntil = DATEADD(MINUTE, @LockMinutes, @Now)
            WHERE UserID = @UserID;

            SET @why =
                N'Wrong password; account locked after '
                + CAST(@MaxFailed AS NVARCHAR(10))
                + N' failures';
        END
        ELSE
        BEGIN
            UPDATE dbo.USERS
            SET FailedLogins = @Failed
            WHERE UserID = @UserID;

            SET @why =
                N'Wrong password (attempt '
                + CAST(@Failed AS NVARCHAR(10))
                + N')';
        END;

        EXEC dbo.usp_Audit
            @UserID,
            N'LOGIN',
            N'USERS',
            N'Denied',
            @why;

        THROW 50001, N'Invalid username or password.', 1;
    END;

    UPDATE dbo.USERS
    SET
        FailedLogins = 0,
        LockoutUntil = NULL
    WHERE UserID = @UserID;

    SET @SessionToken =
        CAST(CAST(CRYPT_GEN_RANDOM(16) AS BINARY(16)) AS UNIQUEIDENTIFIER);

    INSERT INTO dbo.SESSIONS
        (SessionToken, UserID, CreatedAt, LastActivity, ExpiresAt)
    VALUES
        (
            @SessionToken,
            @UserID,
            @Now,
            @Now,
            DATEADD(MINUTE, dbo.fn_SessionIdleMinutes(), @Now)
        );

    EXEC dbo.usp_Audit
        @UserID,
        N'LOGIN',
        N'USERS',
        N'Allowed',
        N'Login ok';

    EXEC dbo.usp_GetSession
        @SessionToken = @SessionToken;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Admin_ListUsers
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_USERS';

    SELECT
        UserID,
        Username,
        Role,
        ClearanceLevel,
        StudentID,
        InstructorID,
        IsActive,
        FailedLogins,
        LockoutUntil,
        CreatedAt
    FROM dbo.USERS
    ORDER BY UserID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Admin_CreateUser
    @SessionToken UNIQUEIDENTIFIER,
    @Username NVARCHAR(50),
    @Password NVARCHAR(100),
    @Role NVARCHAR(20),
    @ClearanceLevel INT = NULL,
    @StudentID INT = NULL,
    @InstructorID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @Me INT,
        @MyRole NVARCHAR(20),
        @MyClr INT;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_USERS',
        @UserID = @Me OUTPUT,
        @Role = @MyRole OUTPUT,
        @ClearanceLevel = @MyClr OUTPUT;

    SET @Username = LTRIM(RTRIM(COALESCE(@Username, N'')));

    IF LEN(@Username) = 0
        THROW 50005, N'Username is required.', 1;

    IF @Role IS NULL
       OR @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
        THROW 50005, N'Invalid role.', 1;

    IF @ClearanceLevel IS NOT NULL
       AND @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50005, N'ClearanceLevel must be between 1 and 4.', 1;

    IF EXISTS
    (
        SELECT 1
        FROM dbo.USERS
        WHERE Username = @Username
    )
        THROW 50008, N'Username already exists.', 1;

    IF dbo.fn_IsStrongPassword(@Password) = 0
        THROW 50009, N'Password is too weak (min 8 chars, with upper, lower and a digit).', 1;

    DECLARE @Clr INT =
        COALESCE
        (
            @ClearanceLevel,
            CASE @Role
                WHEN N'Admin' THEN 4
                WHEN N'Instructor' THEN 3
                WHEN N'TA' THEN 2
                WHEN N'Student' THEN 2
                ELSE 1
            END
        );

    DECLARE @Salt VARBINARY(16) = CRYPT_GEN_RANDOM(16);

    INSERT INTO dbo.USERS
        (Username, PasswordHash, Role, ClearanceLevel, StudentID, InstructorID)
    VALUES
        (
            @Username,
            @Salt + dbo.fn_HashPassword(@Salt, @Password),
            @Role,
            @Clr,
            @StudentID,
            @InstructorID
        );

    DECLARE @New INT = SCOPE_IDENTITY();

    DECLARE @why NVARCHAR(200) =
        N'Created ' + @Username + N' as ' + @Role;

    EXEC dbo.usp_Audit
        @Me,
        N'CREATE_USER',
        N'USERS',
        N'Allowed',
        @why;

    SELECT @New AS NewUserID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Admin_UpdateUser
    @SessionToken UNIQUEIDENTIFIER,
    @UserID INT,
    @Role NVARCHAR(20) = NULL,
    @ClearanceLevel INT = NULL,
    @IsActive BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @Me INT,
        @MyRole NVARCHAR(20),
        @MyClr INT;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_USERS',
        @UserID = @Me OUTPUT,
        @Role = @MyRole OUTPUT,
        @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @CurRole NVARCHAR(20) =
    (
        SELECT Role
        FROM dbo.USERS
        WHERE UserID = @UserID
    );

    IF @CurRole IS NULL
        THROW 50005, N'User not found.', 1;

    IF @Role IS NOT NULL
       AND @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
        THROW 50005, N'Invalid role.', 1;

    IF @ClearanceLevel IS NOT NULL
       AND @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50005, N'ClearanceLevel must be between 1 and 4.', 1;

    IF @UserID = @Me
       AND
       (
           (@Role IS NOT NULL AND @Role <> @CurRole)
           OR @IsActive = 0
       )
        THROW 50010, N'You cannot change your own role or disable your own account.', 1;

    UPDATE dbo.USERS
    SET
        Role = COALESCE(@Role, Role),
        ClearanceLevel = COALESCE(@ClearanceLevel, ClearanceLevel),
        IsActive = COALESCE(@IsActive, IsActive),
        FailedLogins =
            CASE WHEN @IsActive = 1 THEN 0 ELSE FailedLogins END,
        LockoutUntil =
            CASE WHEN @IsActive = 1 THEN NULL ELSE LockoutUntil END
    WHERE UserID = @UserID;

    IF @IsActive = 0
    BEGIN
        UPDATE dbo.SESSIONS
        SET IsActive = 0
        WHERE UserID = @UserID;
    END;

    DECLARE @why NVARCHAR(200) =
        N'Updated UserID ' + CAST(@UserID AS NVARCHAR(10));

    EXEC dbo.usp_Audit
        @Me,
        N'UPDATE_USER',
        N'USERS',
        N'Allowed',
        @why;

    SELECT
        UserID,
        Username,
        Role,
        ClearanceLevel,
        IsActive
    FROM dbo.USERS
    WHERE UserID = @UserID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Admin_ResetPassword
    @SessionToken UNIQUEIDENTIFIER,
    @UserID INT,
    @NewPassword NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @Me INT,
        @MyRole NVARCHAR(20),
        @MyClr INT;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_USERS',
        @UserID = @Me OUTPUT,
        @Role = @MyRole OUTPUT,
        @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_SetPassword
        @UserID = @UserID,
        @NewPassword = @NewPassword;

    UPDATE dbo.SESSIONS
    SET IsActive = 0
    WHERE UserID = @UserID;

    DECLARE @why NVARCHAR(200) =
        N'Password reset for UserID '
        + CAST(@UserID AS NVARCHAR(10));

    EXEC dbo.usp_Audit
        @Me,
        N'RESET_PASSWORD',
        N'USERS',
        N'Allowed',
        @why;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_RoleRank
(
    @Role NVARCHAR(20)
)
RETURNS INT
AS
BEGIN
    RETURN
        CASE @Role
            WHEN N'Guest' THEN 1
            WHEN N'Student' THEN 2
            WHEN N'TA' THEN 3
            WHEN N'Instructor' THEN 4
            WHEN N'Admin' THEN 5
            ELSE 0
        END;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_SubmitRoleRequest
    @SessionToken UNIQUEIDENTIFIER,
    @RequestedRole NVARCHAR(20),
    @Reason NVARCHAR(500),
    @Comments NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @Me INT,
        @MyRole NVARCHAR(20),
        @MyClr INT;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'SUBMIT_ROLE_REQUEST',
        @UserID = @Me OUTPUT,
        @Role = @MyRole OUTPUT,
        @ClearanceLevel = @MyClr OUTPUT;

    IF @RequestedRole IS NULL
       OR @RequestedRole NOT IN (N'Student', N'TA', N'Instructor')
        THROW 50006, N'Requested role must be Student, TA or Instructor (never Admin).', 1;

    IF dbo.fn_RoleRank(@RequestedRole) <= dbo.fn_RoleRank(@MyRole)
        THROW 50006, N'Requested role must be higher than your current role.', 1;

    SET @Reason = LTRIM(RTRIM(COALESCE(@Reason, N'')));

    IF LEN(@Reason) = 0
        THROW 50005, N'Reason is required.', 1;

    IF EXISTS
    (
        SELECT 1
        FROM dbo.ROLE_REQUESTS
        WHERE UserID = @Me
          AND Status = N'Pending'
    )
        THROW 50006, N'You already have a pending request.', 1;

    INSERT INTO dbo.ROLE_REQUESTS
        (UserID, CurrentRole, RequestedRole, Reason, Comments)
    VALUES
        (
            @Me,
            @MyRole,
            @RequestedRole,
            @Reason,
            NULLIF(LTRIM(RTRIM(COALESCE(@Comments, N''))), N'')
        );

    DECLARE @RID INT = SCOPE_IDENTITY();

    DECLARE @why NVARCHAR(200) =
        @MyRole + N' -> ' + @RequestedRole;

    EXEC dbo.usp_Audit
        @Me,
        N'ROLE_REQUEST_SUBMIT',
        N'ROLE_REQUESTS',
        N'Allowed',
        @why;

    SELECT
        @RID AS RequestID,
        N'Pending' AS Status;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ListPendingRoleRequests
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'REVIEW_ROLE_REQUESTS';

    SELECT
        r.RequestID,
        u.Username,
        r.CurrentRole,
        r.RequestedRole,
        r.Reason,
        r.Comments,
        r.DateSubmitted,
        r.Status
    FROM dbo.ROLE_REQUESTS r
    INNER JOIN dbo.USERS u
        ON u.UserID = r.UserID
    WHERE r.Status = N'Pending'
    ORDER BY r.DateSubmitted, r.RequestID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_DecideRoleRequest
    @SessionToken UNIQUEIDENTIFIER,
    @RequestID INT,
    @Decision NVARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @Me INT,
        @MyRole NVARCHAR(20),
        @MyClr INT;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'REVIEW_ROLE_REQUESTS',
        @UserID = @Me OUTPUT,
        @Role = @MyRole OUTPUT,
        @ClearanceLevel = @MyClr OUTPUT;

    IF @Decision IS NULL
       OR @Decision NOT IN (N'Approved', N'Denied')
        THROW 50005, N'Decision must be Approved or Denied.', 1;

    DECLARE
        @ReqUser INT,
        @Req NVARCHAR(20),
        @Cur NVARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @ReqUser = UserID,
            @Req = RequestedRole
        FROM dbo.ROLE_REQUESTS WITH (UPDLOCK, HOLDLOCK)
        WHERE RequestID = @RequestID
          AND Status = N'Pending';

        IF @ReqUser IS NULL
            THROW 50007, N'Request not found or already reviewed.', 1;

        IF @ReqUser = @Me
            THROW 50010, N'You cannot review your own request.', 1;

        IF @Decision = N'Approved'
        BEGIN
            SET @Cur =
            (
                SELECT Role
                FROM dbo.USERS
                WHERE UserID = @ReqUser
            );

            IF @Req = N'Admin'
               OR dbo.fn_RoleRank(@Req) <= dbo.fn_RoleRank(@Cur)
                THROW 50006, N'Request is no longer valid for the user''s current role. Deny it.', 1;

            UPDATE dbo.USERS
            SET Role = @Req
            WHERE UserID = @ReqUser;
        END;

        UPDATE dbo.ROLE_REQUESTS
        SET
            Status = @Decision,
            ReviewedBy = @Me,
            ReviewedAt = GETDATE()
        WHERE RequestID = @RequestID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) =
        @Decision + N' request '
        + CAST(@RequestID AS NVARCHAR(10));

    EXEC dbo.usp_Audit
        @Me,
        N'ROLE_REQUEST_REVIEW',
        N'ROLE_REQUESTS',
        N'Allowed',
        @why;

    SELECT
        @RequestID AS RequestID,
        @Decision AS Status,
        @ReqUser AS UserID,
        @Req AS RequestedRole;
END;
GO

SELECT name AS ProcedureName
FROM sys.procedures
WHERE schema_id = SCHEMA_ID(N'dbo')
  AND name LIKE N'usp[_]%'
ORDER BY name;
GO

SET NOEXEC OFF;
GO