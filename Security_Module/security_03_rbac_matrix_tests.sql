
USE SRMS_DB;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'tempdb..#R') IS NOT NULL DROP TABLE #R;
IF OBJECT_ID(N'tempdb..#Tok') IS NOT NULL DROP TABLE #Tok;
IF OBJECT_ID(N'tempdb..#Matrix') IS NOT NULL DROP TABLE #Matrix;
IF OBJECT_ID(N'tempdb..#Roles') IS NOT NULL DROP TABLE #Roles;
IF OBJECT_ID(N'tempdb..#Cell') IS NOT NULL DROP TABLE #Cell;
IF OBJECT_ID(N'tempdb..#expect') IS NOT NULL DROP PROCEDURE #expect;

CREATE TABLE #R (N INT IDENTITY(1,1), TestName NVARCHAR(160), Result NVARCHAR(6), Detail NVARCHAR(300));
CREATE TABLE #Tok (Username NVARCHAR(50) PRIMARY KEY, Token UNIQUEIDENTIFIER);
CREATE TABLE #Matrix (Ord INT IDENTITY(1,1), Fn NVARCHAR(60), Perm NVARCHAR(40), A BIT, I BIT, T BIT, S BIT, G BIT);
CREATE TABLE #Roles (Role NVARCHAR(20), Token UNIQUEIDENTIFIER);
CREATE TABLE #Cell (Fn NVARCHAR(60), Role NVARCHAR(20), Actual BIT);

INSERT INTO #Matrix (Fn, Perm, A, I, T, S, G) VALUES
(N'View own profile',                 N'VIEW_OWN_PROFILE',          1, 1, 1, 1, 0),
(N'Edit own profile',                 N'EDIT_OWN_PROFILE',          1, 1, 1, 0, 0),
(N'View grades',                      N'VIEW_GRADES',               1, 1, 0, 0, 0),
(N'Edit grades',                      N'EDIT_GRADES',               1, 1, 0, 0, 0),
(N'View published grades (Student own)', N'VIEW_OWN_PUBLISHED_GRADES', 0, 0, 0, 1, 0),
(N'View attendance',                  N'VIEW_ATTENDANCE',           1, 1, 1, 0, 0),
(N'View attendance (Student own)',    N'VIEW_OWN_ATTENDANCE',       0, 0, 0, 1, 0),
(N'Edit attendance',                  N'EDIT_ATTENDANCE',           1, 1, 1, 0, 0),
(N'Manage users',                     N'MANAGE_USERS',              1, 0, 0, 0, 0),
(N'View public course info',          N'VIEW_PUBLIC_COURSES',       1, 1, 1, 1, 1),
(N'Submit role upgrade request',      N'SUBMIT_ROLE_REQUEST',       0, 0, 1, 1, 0),
(N'Review role requests (Admin)',     N'REVIEW_ROLE_REQUESTS',      1, 0, 0, 0, 0);

INSERT INTO #Tok (Username, Token)
SELECT Username, NEWID()
FROM dbo.USERS
WHERE Username IN (N'admin', N'dr_mohamed', N'ta_ali', N'student1', N'guest1');

INSERT INTO dbo.SESSIONS (SessionToken, UserID, CreatedAt, LastActivity, ExpiresAt, IsActive)
SELECT T.Token, U.UserID, GETDATE(), GETDATE(), DATEADD(MINUTE, 60, GETDATE()), 1
FROM #Tok T
INNER JOIN dbo.USERS U ON U.Username = T.Username;

INSERT INTO #Roles (Role, Token)
SELECT U.Role, T.Token
FROM #Tok T
INNER JOIN dbo.USERS U ON U.Username = T.Username;

SELECT COUNT(*) AS Sessions_ShouldBe5 FROM #Roles;
GO

CREATE PROCEDURE #expect
    @name NVARCHAR(160),
    @expected INT,
    @tok UNIQUEIDENTIFIER,
    @stmt NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @err INT = 0, @msg NVARCHAR(300) = N'';

    BEGIN TRY
        EXEC sys.sp_executesql @stmt, N'@t UNIQUEIDENTIFIER', @t = @tok;
    END TRY
    BEGIN CATCH
        SET @err = ERROR_NUMBER();
        SET @msg = LEFT(ERROR_MESSAGE(), 250);
    END CATCH;

    INSERT INTO #R (TestName, Result, Detail)
    VALUES
    (
        @name,
        CASE WHEN @err = @expected THEN N'PASS' ELSE N'FAIL' END,
        N'expected=' + CONVERT(NVARCHAR(10), @expected) + N' got=' + CONVERT(NVARCHAR(10), @err)
            + CASE WHEN @err <> @expected THEN N' ' + @msg ELSE N'' END
    );
END;
GO

DECLARE @fn NVARCHAR(60), @perm NVARCHAR(40), @role NVARCHAR(20), @tok UNIQUEIDENTIFIER,
        @exp BIT, @expNum INT, @name NVARCHAR(160), @stmt NVARCHAR(MAX);

DECLARE c CURSOR LOCAL FAST_FORWARD FOR
SELECT M.Fn, M.Perm, R.Role, R.Token,
       CASE R.Role WHEN N'Admin' THEN M.A WHEN N'Instructor' THEN M.I
                   WHEN N'TA' THEN M.T WHEN N'Student' THEN M.S ELSE M.G END
FROM #Matrix M
CROSS JOIN #Roles R
ORDER BY M.Ord, R.Role;

OPEN c;
FETCH NEXT FROM c INTO @fn, @perm, @role, @tok, @exp;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @expNum = CASE WHEN @exp = 1 THEN 0 ELSE 50004 END;
    SET @name = N'M: ' + @fn + N' / ' + @role + CASE WHEN @exp = 1 THEN N' (allowed)' ELSE N' (denied)' END;
    SET @stmt = N'DECLARE @u INT, @r NVARCHAR(20), @c INT; '
              + N'EXEC dbo.usp_CheckAccess @SessionToken = @t, @PermissionCode = N''' + @perm + N''', '
              + N'@UserID = @u OUTPUT, @Role = @r OUTPUT, @ClearanceLevel = @c OUTPUT;';

    EXEC #expect @name, @expNum, @tok, @stmt;

    INSERT INTO #Cell (Fn, Role, Actual)
    SELECT @fn, @role, CASE WHEN Result = N'PASS' THEN @exp ELSE 1 - @exp END
    FROM #R
    WHERE N = (SELECT MAX(N) FROM #R);

    FETCH NEXT FROM c INTO @fn, @perm, @role, @tok, @exp;
END;
CLOSE c;
DEALLOCATE c;

DECLARE
    @tTA    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'ta_ali'),
    @tS1    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student1'),
    @tGuest UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'guest1');

EXEC #expect N'P: TA cannot list grades (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';
EXEC #expect N'P: TA cannot enter grades (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';
EXEC #expect N'P: Student cannot record attendance (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1';
EXEC #expect N'P: Guest cannot list attendance (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Attendance_ListByCourse @SessionToken = @t, @CourseID = 1';
EXEC #expect N'P: Guest can list public courses', 0, @tGuest,
    N'EXEC dbo.usp_Course_ListPublic @SessionToken = @t';
EXEC #expect N'P: Student can list public courses', 0, @tS1,
    N'EXEC dbo.usp_Course_ListPublic @SessionToken = @t';

DELETE FROM dbo.SESSIONS WHERE SessionToken IN (SELECT Token FROM #Tok);

SELECT COUNT(*) AS Total,
       SUM(CASE WHEN Result = N'PASS' THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Result = N'FAIL' THEN 1 ELSE 0 END) AS Failed
FROM #R;

SELECT M.Fn AS [Function / Data],
       MAX(CASE WHEN C.Role = N'Admin'      THEN CASE WHEN C.Actual = 1 THEN N'Allowed' ELSE N'Denied' END END) AS Admin,
       MAX(CASE WHEN C.Role = N'Instructor' THEN CASE WHEN C.Actual = 1 THEN N'Allowed' ELSE N'Denied' END END) AS Instructor,
       MAX(CASE WHEN C.Role = N'TA'         THEN CASE WHEN C.Actual = 1 THEN N'Allowed' ELSE N'Denied' END END) AS TA,
       MAX(CASE WHEN C.Role = N'Student'    THEN CASE WHEN C.Actual = 1 THEN N'Allowed' ELSE N'Denied' END END) AS Student,
       MAX(CASE WHEN C.Role = N'Guest'      THEN CASE WHEN C.Actual = 1 THEN N'Allowed' ELSE N'Denied' END END) AS Guest
FROM #Matrix M
INNER JOIN #Cell C ON C.Fn = M.Fn
GROUP BY M.Ord, M.Fn
ORDER BY M.Ord;

SELECT N, TestName, Result, Detail
FROM #R
ORDER BY CASE WHEN Result = N'FAIL' THEN 0 ELSE 1 END, N;
GO