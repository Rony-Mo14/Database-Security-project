
USE SRMS_DB;
GO

SET NOCOUNT ON;
DECLARE @id INT = 0;
WHILE 1 = 1
BEGIN
    SELECT @id = MIN(UserID) FROM dbo.USERS
    WHERE UserID > @id AND (Username IN (N'admin', N'dr_mohamed', N'dr_ahmed', N'dr_sara', N'ta_ali', N'guest1')
                            OR Username LIKE N'student%');
    IF @id IS NULL BREAK;
    EXEC dbo.usp_SetPassword @UserID = @id, @NewPassword = N'Pass123!';
END;
GO


USE SRMS_DB;
GO
SELECT dbo.fn_IsStrongPassword(N'abc')           AS Weak_expect_0,
       dbo.fn_IsStrongPassword(N'Test#x!26')     AS Strong_expect_1,
       dbo.fn_IsStrongPassword(N'alllowercase1') AS NoUpper_expect_0;

DECLARE @s VARBINARY(16) = CRYPT_GEN_RANDOM(16);
DECLARE @stored VARBINARY(256) = @s + dbo.fn_HashPassword(@s, N'Test#x!26');
SELECT DATALENGTH(@stored)                          AS Bytes_expect_80,
       dbo.fn_VerifyPassword(@stored, N'Test#x!26') AS Right_expect_1,
       dbo.fn_VerifyPassword(@stored, N'Test#x!27') AS Wrong_expect_0;
GO


SELECT COUNT(*) AS Users,
       SUM(CASE WHEN dbo.fn_VerifyPassword(PasswordHash, N'Pass123!') = 1 THEN 1 ELSE 0 END) AS Verified_expect_16
FROM dbo.USERS;
GO
GO


USE SRMS_DB;
GO
DECLARE @t UNIQUEIDENTIFIER;
EXEC dbo.usp_Login N'admin', N'Pass123!', @t OUTPUT;
EXEC dbo.usp_CheckAccess @SessionToken = @t, @PermissionCode = N'MANAGE_USERS';
EXEC dbo.usp_Logout @t;
BEGIN TRY
    EXEC dbo.usp_CheckAccess @SessionToken = @t, @PermissionCode = N'MANAGE_USERS';
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrorNumber_expect_50003, ERROR_MESSAGE() AS Msg;
END CATCH;
GO
GO

USE SRMS_DB;
GO
DELETE FROM dbo.USERS WHERE Username = N'zz_tmp_user';
DECLARE @a UNIQUEIDENTIFIER, @s UNIQUEIDENTIFIER;
EXEC dbo.usp_Login N'admin',    N'Pass123!', @a OUTPUT;
EXEC dbo.usp_Login N'student5', N'Pass123!', @s OUTPUT;

EXEC dbo.usp_Admin_ListUsers @SessionToken = @a;         

BEGIN TRY EXEC dbo.usp_Admin_ListUsers @SessionToken = @s; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS StudentListUsers_expect_50004; END CATCH;

BEGIN TRY EXEC dbo.usp_Admin_CreateUser @a, N'zz_weak', N'abc', N'Guest'; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS WeakPassword_expect_50009; END CATCH;

EXEC dbo.usp_Admin_CreateUser @a, N'zz_tmp_user', N'Tmp#Pass123', N'Guest';      -- NewUserID
SELECT Username, Role, ClearanceLevel, DATALENGTH(PasswordHash) AS Bytes,
       dbo.fn_VerifyPassword(PasswordHash, N'Tmp#Pass123') AS CanVerify_expect_1
FROM dbo.USERS WHERE Username = N'zz_tmp_user';

BEGIN TRY EXEC dbo.usp_Admin_CreateUser @a, N'zz_tmp_user', N'Tmp#Pass123', N'Guest'; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS DuplicateUser_expect_50008; END CATCH;

DECLARE @adminId INT = (SELECT UserID FROM dbo.USERS WHERE Username = N'admin');
BEGIN TRY EXEC dbo.usp_Admin_UpdateUser @SessionToken = @a, @UserID = @adminId, @IsActive = 0; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS DisableSelf_expect_50010; END CATCH;


DECLARE @new INT = (SELECT UserID FROM dbo.USERS WHERE Username = N'zz_tmp_user');
EXEC dbo.usp_Admin_UpdateUser @SessionToken = @a, @UserID = @new, @Role = N'TA';   -- expect Role = TA
EXEC dbo.usp_Admin_ResetPassword @SessionToken = @a, @UserID = @new, @NewPassword = N'New#Pass123';
SELECT dbo.fn_VerifyPassword(PasswordHash, N'New#Pass123') AS NewPassword_expect_1,
       dbo.fn_VerifyPassword(PasswordHash, N'Tmp#Pass123') AS OldPassword_expect_0
FROM dbo.USERS WHERE UserID = @new;


DELETE FROM dbo.USERS WHERE Username = N'zz_tmp_user';
EXEC dbo.usp_Logout @a;
EXEC dbo.usp_Logout @s;
GO
GO


USE SRMS_DB;
GO
SET NOCOUNT ON;
DECLARE @a UNIQUEIDENTIFIER, @s UNIQUEIDENTIFIER, @uid INT, @clr INT, @max INT, @req INT, @err NVARCHAR(400);
DECLARE @r TABLE (No INT IDENTITY, TestCase NVARCHAR(100), Result VARCHAR(4), ErrorMsg NVARCHAR(400));
SELECT @uid = UserID, @clr = ClearanceLevel FROM dbo.USERS WHERE Username = N'student5' AND Role = N'Student';
IF @uid IS NULL OR EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE UserID = @uid AND Status = 'Pending')
BEGIN RAISERROR('student5 must be a Student with no pending request', 16, 1); RETURN; END;
SELECT @max = ISNULL(MAX(RequestID), 0) FROM dbo.ROLE_REQUESTS;
EXEC dbo.usp_Login N'admin', N'Pass123!', @a OUTPUT;
EXEC dbo.usp_Login N'student5', N'Pass123!', @s OUTPUT;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_SubmitRoleRequest @s, N'Admin', N'Test', NULL; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Student cannot request Admin',
  CASE WHEN @err IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID > @max AND UserID = @uid)
  THEN 'PASS' ELSE 'FAIL' END, @err;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_SubmitRoleRequest @s, N'TA', N'Test reason', N'Test'; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
SELECT @req = MAX(RequestID) FROM dbo.ROLE_REQUESTS WHERE UserID = @uid AND RequestID > @max;
INSERT @r SELECT N'TA request saved as Pending',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID = @req AND Status = 'Pending')
  THEN 'PASS' ELSE 'FAIL' END, @err;
INSERT @r SELECT N'Role not changed after submit',
  CASE WHEN Role = 'Student' THEN 'PASS' ELSE 'FAIL' END, NULL FROM dbo.USERS WHERE UserID = @uid;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_SubmitRoleRequest @s, N'TA', N'Again', NULL; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Second pending request blocked', CASE WHEN @err IS NOT NULL THEN 'PASS' ELSE 'FAIL' END, @err;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_ListPendingRoleRequests @s; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Student cannot list requests', CASE WHEN @err IS NOT NULL THEN 'PASS' ELSE 'FAIL' END, @err;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_DecideRoleRequest @s, @req, N'Approved'; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Student cannot approve own request',
  CASE WHEN @err IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID = @req AND Status = 'Pending')
  THEN 'PASS' ELSE 'FAIL' END, @err;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_ListPendingRoleRequests @a; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Admin can list requests', CASE WHEN @err IS NULL THEN 'PASS' ELSE 'FAIL' END, @err;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_DecideRoleRequest @a, @req, N'Denied'; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Deny changes status to Denied',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID = @req AND Status = 'Denied')
  THEN 'PASS' ELSE 'FAIL' END, @err;
INSERT @r SELECT N'Role not changed after deny',
  CASE WHEN Role = 'Student' THEN 'PASS' ELSE 'FAIL' END, NULL FROM dbo.USERS WHERE UserID = @uid;

SET @err = NULL; SET @req = NULL;
BEGIN TRY
  EXEC dbo.usp_SubmitRoleRequest @s, N'TA', N'Second try', NULL;
  SELECT @req = MAX(RequestID) FROM dbo.ROLE_REQUESTS WHERE UserID = @uid AND Status = 'Pending';
  EXEC dbo.usp_DecideRoleRequest @a, @req, N'Approved';
END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Approve marks Approved with reviewer and time',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID = @req AND Status = 'Approved'
                    AND ReviewedBy IS NOT NULL AND ReviewedAt IS NOT NULL)
  THEN 'PASS' ELSE 'FAIL' END, @err;
INSERT @r SELECT N'Approve updates USERS.Role to TA',
  CASE WHEN Role = 'TA' THEN 'PASS' ELSE 'FAIL' END, NULL FROM dbo.USERS WHERE UserID = @uid;
INSERT @r SELECT N'Approve never lowers clearance (>= old, >= TA minimum)',
  CASE WHEN ClearanceLevel >= @clr AND ClearanceLevel >= dbo.fn_RoleMinClearance(N'TA') THEN 'PASS' ELSE 'FAIL' END, NULL FROM dbo.USERS WHERE UserID = @uid;

SET @err = NULL;
BEGIN TRY EXEC dbo.usp_DecideRoleRequest @a, @req, N'Denied'; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Decided request cannot be decided again',
  CASE WHEN @err IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.ROLE_REQUESTS WHERE RequestID = @req AND Status = 'Approved')
  THEN 'PASS' ELSE 'FAIL' END, @err;

UPDATE dbo.USERS SET Role = N'Student', ClearanceLevel = @clr WHERE UserID = @uid;
DELETE FROM dbo.ROLE_REQUESTS WHERE UserID = @uid AND RequestID > @max;
EXEC dbo.usp_Logout @a;
EXEC dbo.usp_Logout @s;
SELECT * FROM @r ORDER BY No;
SELECT Role AS Student5Role, (SELECT COUNT(*) FROM dbo.ROLE_REQUESTS WHERE Status = 'Pending') AS PendingRequests
FROM dbo.USERS WHERE UserID = @uid;
GO


USE SRMS_DB;
GO
SET NOCOUNT ON;
DECLARE @t UNIQUEIDENTIFIER, @i INT = 1, @err NVARCHAR(400);
DECLARE @r TABLE (No INT IDENTITY, Step NVARCHAR(60), FailedLogins INT, LockoutUntil DATETIME, LoggedIn VARCHAR(3), ErrorMsg NVARCHAR(400));
UPDATE dbo.USERS SET FailedLogins = 0, LockoutUntil = NULL WHERE Username = N'student5';
WHILE @i <= 10 AND EXISTS (SELECT 1 FROM dbo.USERS WHERE Username = N'student5' AND LockoutUntil IS NULL)
BEGIN
    SET @t = NULL; SET @err = NULL;
    BEGIN TRY EXEC dbo.usp_Login N'student5', N'Wrong@999', @t OUTPUT; END TRY
    BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
    INSERT @r SELECT CONCAT(N'Wrong password #', @i), FailedLogins, LockoutUntil,
        IIF(@t IS NULL, 'No', 'Yes'), @err FROM dbo.USERS WHERE Username = N'student5';
    SET @i += 1;
END;
SET @t = NULL; SET @err = NULL;
BEGIN TRY EXEC dbo.usp_Login N'student5', N'Pass123!', @t OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Correct password while locked', FailedLogins, LockoutUntil,
    IIF(@t IS NULL, 'No', 'Yes'), @err FROM dbo.USERS WHERE Username = N'student5';
UPDATE dbo.USERS SET LockoutUntil = '2000-01-01' WHERE Username = N'student5';
SET @t = NULL; SET @err = NULL;
BEGIN TRY EXEC dbo.usp_Login N'student5', N'Pass123!', @t OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK; END CATCH;
INSERT @r SELECT N'Correct password after expiry', FailedLogins, LockoutUntil,
    IIF(@t IS NULL, 'No', 'Yes'), @err FROM dbo.USERS WHERE Username = N'student5';
IF @t IS NOT NULL EXEC dbo.usp_Logout @t;
SELECT * FROM @r ORDER BY No;
SELECT TOP 10 LogID, Action, ObjectName, Decision, Reason, LoggedAt FROM dbo.AUDIT_LOG
WHERE UserID = (SELECT UserID FROM dbo.USERS WHERE Username = N'student5') ORDER BY LogID DESC;
GO


USE SRMS_DB;
GO
SET NOCOUNT ON;

DECLARE @u TABLE (UserNo INT IDENTITY(1,1), RoleName NVARCHAR(20), Username NVARCHAR(50),
                  Pass NVARCHAR(100), Token UNIQUEIDENTIFIER);
INSERT INTO @u (RoleName, Username, Pass) VALUES
(N'Admin',      N'admin',      N'Pass123!'),
(N'Instructor', N'dr_mohamed', N'Pass123!'),
(N'TA',         N'ta_ali',     N'Pass123!'),
(N'Student',    N'student5',   N'Pass123!'),
(N'Guest',      N'guest1',     N'Pass123!');

UPDATE dbo.USERS SET FailedLogins = 0, LockoutUntil = NULL
WHERE Username IN (SELECT Username FROM @u);


DECLARE @i INT, @name NVARCHAR(50), @pass NVARCHAR(100), @token UNIQUEIDENTIFIER;
SET @i = 1;
WHILE (@i <= 5)
BEGIN
    SELECT @name = Username, @pass = Pass FROM @u WHERE UserNo = @i;
    SET @token = NULL;
    EXEC dbo.usp_Login @name, @pass, @token OUTPUT;
    UPDATE @u SET Token = @token WHERE UserNo = @i;
    SET @i = @i + 1;
END;


DECLARE @e TABLE (Perm NVARCHAR(50), Adm INT, Ins INT, Tas INT, Stu INT, Gst INT);
INSERT INTO @e VALUES
(N'VIEW_OWN_PROFILE',          1,1,1,1,0),
(N'EDIT_OWN_PROFILE',          1,1,1,0,0),
(N'VIEW_GRADES',               1,1,0,0,0),
(N'EDIT_GRADES',               1,1,0,0,0),
(N'VIEW_ATTENDANCE',           1,1,1,0,0),
(N'VIEW_OWN_ATTENDANCE',       0,0,0,1,0),
(N'EDIT_ATTENDANCE',           1,1,1,0,0),
(N'MANAGE_USERS',              1,0,0,0,0),
(N'VIEW_PUBLIC_COURSES',       1,1,1,1,1),
(N'VIEW_OWN_PUBLISHED_GRADES', 0,0,0,1,0),
(N'VIEW_ASSIGNED_STUDENTS',    0,0,1,0,0),
(N'SUBMIT_ROLE_REQUEST',       0,0,1,1,0),
(N'REVIEW_ROLE_REQUESTS',      1,0,0,0,0);

DECLARE @res TABLE (CaseNo INT IDENTITY(1,1), RoleName NVARCHAR(20), Perm NVARCHAR(50),
                    Token UNIQUEIDENTIFIER, Expected INT, Actual INT);
INSERT INTO @res (RoleName, Perm, Token, Expected)
SELECT u.RoleName, e.Perm, u.Token,
       CASE u.RoleName WHEN N'Admin' THEN e.Adm WHEN N'Instructor' THEN e.Ins
                       WHEN N'TA' THEN e.Tas WHEN N'Student' THEN e.Stu ELSE e.Gst END
FROM @e AS e CROSS JOIN @u AS u;


DECLARE @perm NVARCHAR(50), @act INT, @uid INT, @role NVARCHAR(20), @clr INT;
SET @i = 1;
WHILE (@i <= 65)
BEGIN
    SELECT @perm = Perm, @token = Token FROM @res WHERE CaseNo = @i;
    SET @act = 1;
    BEGIN TRY
        EXEC dbo.usp_CheckAccess @token, @perm, @uid OUTPUT, @role OUTPUT, @clr OUTPUT;
    END TRY
    BEGIN CATCH
        SET @act = CASE WHEN ERROR_NUMBER() = 50004 THEN 0 ELSE -1 END;
        IF (@@TRANCOUNT > 0) ROLLBACK;
    END CATCH;
    UPDATE @res SET Actual = @act WHERE CaseNo = @i;
    SET @i = @i + 1;
END;

SET @i = 1;
WHILE (@i <= 5)
BEGIN
    SELECT @token = Token FROM @u WHERE UserNo = @i;
    EXEC dbo.usp_Logout @token;
    SET @i = @i + 1;
END;


SELECT COUNT(*) AS Total,
       SUM(CASE WHEN Actual = Expected THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Actual = Expected THEN 0 ELSE 1 END) AS Failed,
       SUM(CASE WHEN Actual = 1 THEN 1 ELSE 0 END) AS Allowed
FROM @res;


WITH c AS
(
    SELECT Perm, RoleName,
           CONCAT(CASE Actual WHEN 1 THEN N'Allow' WHEN 0 THEN N'Deny' ELSE N'ERROR' END,
                  CASE WHEN Actual = Expected THEN N' PASS' ELSE N' FAIL' END) AS Cell
    FROM @res
)
SELECT Perm, [Admin], [Instructor], [TA], [Student], [Guest]
FROM c
PIVOT (MAX(Cell) FOR RoleName IN ([Admin], [Instructor], [TA], [Student], [Guest])) AS p
ORDER BY Perm;
GO


USE SRMS_DB;
GO
SET NOCOUNT ON;
DECLARE @t TABLE (Id INT IDENTITY, UserName SYSNAME, Obj SYSNAME, Perm NVARCHAR(20), Expected INT, Actual INT);
INSERT @t (UserName, Obj, Perm, Expected) VALUES
(N'srms_u_Admin',      N'dbo.usp_Admin_ListUsers',   N'EXECUTE', 1),
(N'srms_u_Admin',      N'dbo.usp_DecideRoleRequest', N'EXECUTE', 1),
(N'srms_u_Admin',      N'dbo.usp_SubmitRoleRequest', N'EXECUTE', 0),
(N'srms_u_Admin',      N'dbo.USERS',                 N'SELECT',  0),
(N'srms_u_Instructor', N'dbo.usp_Login',             N'EXECUTE', 1),
(N'srms_u_Instructor', N'dbo.usp_Admin_CreateUser',  N'EXECUTE', 0),
(N'srms_u_Instructor', N'dbo.GRADES',                N'SELECT',  0),
(N'srms_u_TA',         N'dbo.usp_SubmitRoleRequest', N'EXECUTE', 1),
(N'srms_u_TA',         N'dbo.usp_DecideRoleRequest', N'EXECUTE', 0),
(N'srms_u_Student',    N'dbo.usp_SubmitRoleRequest', N'EXECUTE', 1),
(N'srms_u_Student',    N'dbo.usp_Admin_ListUsers',   N'EXECUTE', 0),
(N'srms_u_Student',    N'dbo.USERS',                 N'SELECT',  0),
(N'srms_u_Guest',      N'dbo.usp_Login',             N'EXECUTE', 1),
(N'srms_u_Guest',      N'dbo.usp_SubmitRoleRequest', N'EXECUTE', 0),
(N'srms_app_user',     N'dbo.usp_Login',             N'EXECUTE', 1),
(N'srms_app_user',     N'dbo.USERS',                 N'SELECT',  0);
DECLARE @i INT = 1, @u SYSNAME, @o SYSNAME, @p NVARCHAR(20), @act INT;
WHILE @i <= 16
BEGIN
    SELECT @u = UserName, @o = Obj, @p = Perm FROM @t WHERE Id = @i;
    EXECUTE AS USER = @u;
    SET @act = HAS_PERMS_BY_NAME(@o, N'OBJECT', @p);
    REVERT;
    UPDATE @t SET Actual = @act WHERE Id = @i;
    SET @i += 1;
END;
SELECT UserName, Obj, Perm, Expected, Actual, IIF(Expected = Actual, 'PASS', 'FAIL') AS Result FROM @t ORDER BY Id;
BEGIN TRY
    EXECUTE AS USER = N'srms_u_Student';
    SELECT TOP 1 * FROM dbo.USERS;
    REVERT;
END TRY
BEGIN CATCH
    REVERT;
    SELECT ERROR_NUMBER() AS ErrorNumber_expect_229, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
GO