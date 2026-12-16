
USE SRMS_DB;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'tempdb..#R') IS NOT NULL DROP TABLE #R;
IF OBJECT_ID(N'tempdb..#Tok') IS NOT NULL DROP TABLE #Tok;
IF OBJECT_ID(N'tempdb..#capStats') IS NOT NULL DROP TABLE #capStats;
IF OBJECT_ID(N'tempdb..#expect') IS NOT NULL DROP PROCEDURE #expect;
IF OBJECT_ID(N'tempdb..#expectAs') IS NOT NULL DROP PROCEDURE #expectAs;

CREATE TABLE #R (N INT IDENTITY(1,1), TestName NVARCHAR(120), Result NVARCHAR(6), Detail NVARCHAR(300));
CREATE TABLE #Tok (Username NVARCHAR(50) PRIMARY KEY, Token UNIQUEIDENTIFIER);
CREATE TABLE #capStats (CourseID INT, n INT, PercentPresent DECIMAL(5,2));

IF OBJECT_ID(N'dbo.zz_tracker', N'V') IS NOT NULL DROP VIEW dbo.zz_tracker;
IF USER_ID(N'tmp_ta_user')  IS NOT NULL DROP USER tmp_ta_user;
IF USER_ID(N'tmp_stu_user') IS NOT NULL DROP USER tmp_stu_user;
DELETE FROM dbo.ATTENDANCE WHERE CourseID = 9901;
DELETE FROM dbo.COURSE WHERE CourseID = 9901;

INSERT INTO dbo.COURSE (CourseID, CourseName, Description, PublicInfo)
VALUES (9901, N'ZZ_TEST_K_ANONYMITY', N'temporary test course', N'temporary');

CREATE USER tmp_ta_user  WITHOUT LOGIN;
CREATE USER tmp_stu_user WITHOUT LOGIN;
ALTER ROLE srms_TA      ADD MEMBER tmp_ta_user;
ALTER ROLE srms_Student ADD MEMBER tmp_stu_user;

INSERT INTO #Tok (Username, Token)
SELECT Username, NEWID()
FROM dbo.USERS
WHERE Username IN (N'admin', N'dr_mohamed', N'student1', N'guest1');

INSERT INTO dbo.SESSIONS (SessionToken, UserID, CreatedAt, LastActivity, ExpiresAt, IsActive)
SELECT T.Token, U.UserID, GETDATE(), GETDATE(), DATEADD(MINUTE, 60, GETDATE()), 1
FROM #Tok T
INNER JOIN dbo.USERS U ON U.Username = T.Username;

SELECT COUNT(*) AS TestSessionsCreated_ShouldBe4 FROM #Tok;
GO

CREATE PROCEDURE #expect
    @name NVARCHAR(120),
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

CREATE PROCEDURE #expectAs
    @name NVARCHAR(120),
    @expected INT,
    @user SYSNAME,
    @stmt NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @err INT = 0, @msg NVARCHAR(300) = N'';

    BEGIN TRY
        EXECUTE AS USER = @user;
        EXEC sys.sp_executesql @stmt;
        REVERT;
    END TRY
    BEGIN CATCH
        SET @err = ERROR_NUMBER();
        SET @msg = LEFT(ERROR_MESSAGE(), 250);
        REVERT;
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

DECLARE
    @tAdmin UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'admin'),
    @tMoh   UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'dr_mohamed'),
    @tS1    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student1'),
    @tGuest UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'guest1'),
    @adminId INT = (SELECT UserID FROM dbo.USERS WHERE Username = N'admin');

/* ===== 1. Query set size control (Lecture 4: K-Anonymity for aggregates) ===== */
INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status, RecordedBy, ClassificationLevel)
VALUES (1, 9901, 1, @adminId, 3), (2, 9901, 0, @adminId, 3);

EXEC #expect N'1.1 Group of 2 students is blocked (50032)', 50032, @tAdmin,
    N'EXEC dbo.usp_Stats_CourseAttendance @SessionToken = @t, @CourseID = 9901';

INSERT INTO #R (TestName, Result, Detail)
SELECT N'1.2 Blocked statistics are written to AUDIT_LOG',
       CASE WHEN COUNT(*) >= 1 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.AUDIT_LOG WHERE Action = N'INFERENCE_BLOCKED' AND Decision = N'Denied';

INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status, RecordedBy, ClassificationLevel)
VALUES (3, 9901, 1, @adminId, 3);

EXEC #expect N'1.3 Group of 3 students is allowed', 0, @tAdmin,
    N'INSERT INTO #capStats EXEC dbo.usp_Stats_CourseAttendance @SessionToken = @t, @CourseID = 9901';

INSERT INTO #R (TestName, Result, Detail)
SELECT N'1.4 Returned n = 3 and PercentPresent = 66.67',
       CASE WHEN n = 3 AND PercentPresent = 66.67 THEN N'PASS' ELSE N'FAIL' END,
       N'n=' + CONVERT(NVARCHAR(10), n) + N' pct=' + CONVERT(NVARCHAR(10), PercentPresent)
FROM #capStats WHERE CourseID = 9901;

INSERT INTO #R (TestName, Result, Detail)
SELECT N'1.5 Attendance_Course_KSafe never exposes a group smaller than 3',
       CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.Attendance_Course_KSafe WHERE n < 3;

/* Lecture 4 attack: average with / without one person needs a free filter.
   The procedure accepts only the course, so nobody can exclude one student. */
INSERT INTO #R (TestName, Result, Detail)
SELECT N'1.6 No free filter: only @SessionToken and @CourseID',
       CASE WHEN COUNT(*) = 2
             AND SUM(CASE WHEN name IN (N'@SessionToken', N'@CourseID') THEN 1 ELSE 0 END) = 2
            THEN N'PASS' ELSE N'FAIL' END, N'params=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM sys.parameters WHERE object_id = OBJECT_ID(N'dbo.usp_Stats_CourseAttendance');

EXEC #expect N'1.7 Instructor not assigned to the course is blocked (50021)', 50021, @tMoh,
    N'EXEC dbo.usp_Stats_CourseAttendance @SessionToken = @t, @CourseID = 9901';
EXEC #expect N'1.8 Student denied statistics (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Stats_CourseAttendance @SessionToken = @t, @CourseID = 9901';
EXEC #expect N'1.9 Guest denied statistics (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Stats_CourseAttendance @SessionToken = @t, @CourseID = 9901';

/* ===== 2. Restricted views: only the approved columns (column whitelist) ===== */
INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.1 vTA_Student exposes only StudentID, FullName, Department',
       CASE WHEN COUNT(*) = 3
             AND SUM(CASE WHEN name IN (N'StudentID', N'FullName', N'Department') THEN 1 ELSE 0 END) = 3
            THEN N'PASS' ELSE N'FAIL' END, N'columns=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.vTA_Student');

INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.2 vTA_Student hides Email, Phone, DOB, ClearanceLevel',
       CASE WHEN COL_LENGTH(N'dbo.vTA_Student', N'Email') IS NULL
             AND COL_LENGTH(N'dbo.vTA_Student', N'Phone_Enc') IS NULL
             AND COL_LENGTH(N'dbo.vTA_Student', N'DOB') IS NULL
             AND COL_LENGTH(N'dbo.vTA_Student', N'ClearanceLevel') IS NULL
            THEN N'PASS' ELSE N'FAIL' END, N'';

INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.3 vStudent_Course hides Description',
       CASE WHEN COL_LENGTH(N'dbo.vStudent_Course', N'Description') IS NULL
             AND COL_LENGTH(N'dbo.vStudent_Course', N'PublicInfo') IS NOT NULL
            THEN N'PASS' ELSE N'FAIL' END, N'';

/* ===== 3. Real users try the attacks (Lecture 4 solution + Lecture 5) ===== */
EXEC #expectAs N'3.1 Student cannot create a tracker view (262)', 262, N'tmp_stu_user',
    N'CREATE VIEW dbo.zz_tracker AS SELECT 1 AS x';
EXEC #expectAs N'3.2 TA cannot create a tracker view (262)', 262, N'tmp_ta_user',
    N'CREATE VIEW dbo.zz_tracker AS SELECT 1 AS x';
EXEC #expectAs N'3.3 Student cannot read the STUDENT table (229)', 229, N'tmp_stu_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = StudentID FROM dbo.STUDENT;';
EXEC #expectAs N'3.4 Student cannot read the GRADES table (229)', 229, N'tmp_stu_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = StudentID FROM dbo.GRADES;';
EXEC #expectAs N'3.5 TA cannot read the GRADES table (229)', 229, N'tmp_ta_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = StudentID FROM dbo.GRADES;';
EXEC #expectAs N'3.6 TA cannot read the ATTENDANCE table (229)', 229, N'tmp_ta_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = StudentID FROM dbo.ATTENDANCE;';
EXEC #expectAs N'3.7 TA cannot read the aggregate view directly (229)', 229, N'tmp_ta_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = n FROM dbo.Attendance_Course_KSafe;';
EXEC #expectAs N'3.8 TA can read vTA_Student', 0, N'tmp_ta_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = StudentID FROM dbo.vTA_Student;';
EXEC #expectAs N'3.9 TA cannot read Email through vTA_Student (207)', 207, N'tmp_ta_user',
    N'DECLARE @x NVARCHAR(100); SELECT TOP 1 @x = Email FROM dbo.vTA_Student;';
EXEC #expectAs N'3.10 Student can read vStudent_Course', 0, N'tmp_stu_user',
    N'DECLARE @x INT; SELECT TOP 1 @x = CourseID FROM dbo.vStudent_Course;';
EXEC #expectAs N'3.11 Student cannot read Description through the view (207)', 207, N'tmp_stu_user',
    N'DECLARE @x NVARCHAR(100); SELECT TOP 1 @x = Description FROM dbo.vStudent_Course;';

/* ---- cleanup ---- */
IF OBJECT_ID(N'dbo.zz_tracker', N'V') IS NOT NULL DROP VIEW dbo.zz_tracker;
DROP USER tmp_ta_user;
DROP USER tmp_stu_user;
DELETE FROM dbo.ATTENDANCE WHERE CourseID = 9901;
DELETE FROM dbo.COURSE WHERE CourseID = 9901;
DELETE FROM dbo.SESSIONS WHERE SessionToken IN (SELECT Token FROM #Tok);

SELECT COUNT(*) AS Total,
       SUM(CASE WHEN Result = N'PASS' THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Result = N'FAIL' THEN 1 ELSE 0 END) AS Failed
FROM #R;

SELECT N, TestName, Result, Detail
FROM #R
ORDER BY CASE WHEN Result = N'FAIL' THEN 0 ELSE 1 END, N;
GO