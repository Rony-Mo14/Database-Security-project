
USE SRMS_DB;
GO

SET NOCOUNT ON;
SET XACT_ABORT OFF;

IF OBJECT_ID(N'tempdb..#R') IS NOT NULL DROP TABLE #R;
IF OBJECT_ID(N'tempdb..#Tok') IS NOT NULL DROP TABLE #Tok;
IF OBJECT_ID(N'tempdb..#capGrades') IS NOT NULL DROP TABLE #capGrades;
IF OBJECT_ID(N'tempdb..#capAtt') IS NOT NULL DROP TABLE #capAtt;
IF OBJECT_ID(N'tempdb..#capSum') IS NOT NULL DROP TABLE #capSum;
IF OBJECT_ID(N'tempdb..#capStudent') IS NOT NULL DROP TABLE #capStudent;
IF OBJECT_ID(N'tempdb..#capMyGrades') IS NOT NULL DROP TABLE #capMyGrades;
IF OBJECT_ID(N'tempdb..#expect') IS NOT NULL DROP PROCEDURE #expect;

CREATE TABLE #R
(
    N INT IDENTITY(1,1),
    TestName NVARCHAR(120),
    Result NVARCHAR(6),
    Detail NVARCHAR(300)
);

CREATE TABLE #Tok
(
    Username NVARCHAR(50) PRIMARY KEY,
    Token UNIQUEIDENTIFIER
);

CREATE TABLE #capGrades
(
    GradeID INT,
    StudentID INT,
    FullName NVARCHAR(100),
    GradeValue NVARCHAR(10),
    IsPublished BIT,
    DateEntered DATETIME,
    EnteredByUsername NVARCHAR(50)
);

CREATE TABLE #capAtt
(
    AttendanceID INT,
    StudentID INT,
    FullName NVARCHAR(100),
    Status BIT,
    DateRecorded DATETIME,
    RecordedByUsername NVARCHAR(50)
);

CREATE TABLE #capSum
(
    StudentID INT,
    FullName NVARCHAR(100),
    Sessions INT,
    PresentCount INT,
    PercentPresent DECIMAL(5,2)
);

CREATE TABLE #capStudent
(
    StudentID INT,
    FullName NVARCHAR(100),
    Email NVARCHAR(100),
    Department NVARCHAR(50),
    ClearanceLevel INT
);

CREATE TABLE #capMyGrades
(
    CourseID INT,
    CourseName NVARCHAR(100),
    GradeValue NVARCHAR(10),
    DateEntered DATETIME
);

IF OBJECT_ID(N'tempdb..#SavedClr') IS NOT NULL DROP TABLE #SavedClr;

SELECT Username, ClearanceLevel
INTO #SavedClr
FROM dbo.USERS
WHERE Username IN (N'dr_mohamed', N'ta_ali');

IF (SELECT COUNT(*) FROM #SavedClr) <> 2
    THROW 50040, N'Required test users were not found.', 1;

INSERT INTO #Tok (Username, Token)
SELECT Username, NEWID()
FROM dbo.USERS
WHERE Username IN
(
    N'admin',
    N'dr_mohamed',
    N'ta_ali',
    N'student1',
    N'guest1'
);

IF (SELECT COUNT(*) FROM #Tok) <> 5
    THROW 50041, N'One or more required test users were not found.', 1;
GO

CREATE PROCEDURE #expect
    @name NVARCHAR(120),
    @expected INT,
    @tok UNIQUEIDENTIFIER,
    @stmt NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @err INT = 0;
    DECLARE @msg NVARCHAR(300) = N'';

    BEGIN TRY
        EXEC sys.sp_executesql
            @stmt,
            N'@t UNIQUEIDENTIFIER',
            @t = @tok;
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
        N'expected=' + CONVERT(NVARCHAR(10), @expected)
        + N' got=' + CONVERT(NVARCHAR(10), @err)
        + CASE WHEN @err <> @expected THEN N' ' + @msg ELSE N'' END
    );
END;
GO

BEGIN TRANSACTION;

UPDATE dbo.USERS
SET ClearanceLevel = 3
WHERE Username IN (N'dr_mohamed', N'ta_ali');

INSERT INTO dbo.SESSIONS
(
    SessionToken,
    UserID,
    CreatedAt,
    LastActivity,
    ExpiresAt,
    IsActive
)
SELECT
    T.Token,
    U.UserID,
    GETDATE(),
    GETDATE(),
    DATEADD(MINUTE, 60, GETDATE()),
    1
FROM #Tok T
INNER JOIN dbo.USERS U
    ON U.Username = T.Username;

DECLARE
    @tAdmin UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'admin'),
    @tMoh UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'dr_mohamed'),
    @tTA UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'ta_ali'),
    @tS1 UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student1'),
    @tGuest UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'guest1'),
    @lastLog INT = (SELECT ISNULL(MAX(LogID), 0) FROM dbo.AUDIT_LOG);

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'1.1 fn_SecurityLevel maps U/C/S/TS to 1/2/3/4',
    CASE
        WHEN dbo.fn_SecurityLevel('U') = 1
         AND dbo.fn_SecurityLevel('C') = 2
         AND dbo.fn_SecurityLevel('S') = 3
         AND dbo.fn_SecurityLevel('TS') = 4
        THEN N'PASS'
        ELSE N'FAIL'
    END,
    N'';

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'1.2 TA clearance is 3',
    CASE WHEN ClearanceLevel = 3 THEN N'PASS' ELSE N'FAIL' END,
    N'clearance=' + CONVERT(NVARCHAR(5), ClearanceLevel)
FROM dbo.USERS
WHERE Username = N'ta_ali';

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'2.1 PublicView_Student hides sensitive student information',
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN FullName IS NOT NULL THEN 1 END) = 0
         AND COUNT(CASE WHEN Email IS NOT NULL THEN 1 END) = 0
         AND COUNT(CASE WHEN DOB IS NOT NULL THEN 1 END) = 0
         AND COUNT(CASE WHEN StudentClearanceLevel IS NOT NULL THEN 1 END) = 0
        THEN N'PASS'
        ELSE N'FAIL'
    END,
    N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.PublicView_Student;

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'2.2 Public and Confidential views hide Secret grades and attendance',
    CASE
        WHEN (SELECT COUNT(*) FROM dbo.PublicView_Grades) = 0
         AND (SELECT COUNT(*) FROM dbo.ConfidentialView_Grades) = 0
         AND (SELECT COUNT(*) FROM dbo.PublicView_Attendance) = 0
         AND (SELECT COUNT(*) FROM dbo.ConfidentialView_Attendance) = 0
        THEN N'PASS'
        ELSE N'FAIL'
    END,
    N'';

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'2.3 SecretView_Grades shows Secret rows',
    CASE WHEN COUNT(*) > 0 THEN N'PASS' ELSE N'FAIL' END,
    N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.SecretView_Grades;

EXEC #expect
    N'3.1 Instructor (clearance 3) reads Secret grades',
    0,
    @tMoh,
    N'INSERT INTO #capGrades EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect
    N'3.2 TA (clearance 3) reads Confidential students',
    0,
    @tTA,
    N'INSERT INTO #capStudent EXEC dbo.usp_Student_Search @SessionToken = @t';

UPDATE dbo.USERS
SET ClearanceLevel = 2
WHERE Username = N'dr_mohamed';

EXEC #expect
    N'3.3 No Read Up: clearance 2 cannot read Secret grades (50030)',
    50030,
    @tMoh,
    N'EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect
    N'3.4 No Read Up: clearance 2 cannot read Secret attendance (50030)',
    50030,
    @tMoh,
    N'EXEC dbo.usp_Attendance_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect
    N'3.5 No Read Up: clearance 2 cannot read attendance summary (50030)',
    50030,
    @tMoh,
    N'EXEC dbo.usp_Attendance_Summary @SessionToken = @t, @CourseID = 1';

UPDATE dbo.USERS
SET ClearanceLevel = 1
WHERE Username = N'ta_ali';

EXEC #expect
    N'3.6 No Read Up: clearance 1 cannot read Confidential students (50030)',
    50030,
    @tTA,
    N'EXEC dbo.usp_Student_Search @SessionToken = @t';

UPDATE dbo.USERS
SET ClearanceLevel = 3
WHERE Username IN (N'dr_mohamed', N'ta_ali');

EXEC #expect
    N'3.7 Guest blocked from grades by RBAC (50004)',
    50004,
    @tGuest,
    N'INSERT INTO #capGrades EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect
    N'3.8 Student blocked from course grades by RBAC (50004)',
    50004,
    @tS1,
    N'INSERT INTO #capGrades EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect
    N'3.9 Student reads own grades (own-data exception)',
    0,
    @tS1,
    N'INSERT INTO #capMyGrades EXEC dbo.usp_Grade_ListMine @SessionToken = @t';

UPDATE dbo.USERS
SET ClearanceLevel = 4
WHERE Username = N'dr_mohamed';

EXEC #expect
    N'4.1 No Write Down: clearance 4 cannot write grades (50031)',
    50031,
    @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';

EXEC #expect
    N'4.2 No Write Down: clearance 4 cannot write attendance (50031)',
    50031,
    @tMoh,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1';

UPDATE dbo.USERS
SET ClearanceLevel = 3
WHERE Username = N'dr_mohamed';

EXEC #expect
    N'4.3 Instructor (clearance 3) writes Secret grades',
    0,
    @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';

EXEC #expect
    N'4.4 Admin (trusted subject) writes grades',
    0,
    @tAdmin,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''90''';

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'5.1 Denied reads are written to AUDIT_LOG',
    CASE WHEN COUNT(*) >= 4 THEN N'PASS' ELSE N'FAIL' END,
    N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.AUDIT_LOG
WHERE LogID > @lastLog
  AND Action = N'MLS_NO_READ_UP'
  AND Decision = N'Denied';

INSERT INTO #R (TestName, Result, Detail)
SELECT
    N'5.2 Denied writes are written to AUDIT_LOG',
    CASE WHEN COUNT(*) >= 2 THEN N'PASS' ELSE N'FAIL' END,
    N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.AUDIT_LOG
WHERE LogID > @lastLog
  AND Action = N'MLS_NO_WRITE_DOWN'
  AND Decision = N'Denied';

DECLARE @Results TABLE
(
    N INT,
    TestName NVARCHAR(120),
    Result NVARCHAR(6),
    Detail NVARCHAR(300)
);

INSERT INTO @Results (N, TestName, Result, Detail)
SELECT N, TestName, Result, Detail
FROM #R;

IF XACT_STATE() <> 0
    ROLLBACK TRANSACTION;

SELECT
    COUNT(*) AS Total,
    SUM(CASE WHEN Result = N'PASS' THEN 1 ELSE 0 END) AS Passed,
    SUM(CASE WHEN Result = N'FAIL' THEN 1 ELSE 0 END) AS Failed
FROM @Results;

SELECT N, TestName, Result, Detail
FROM @Results
ORDER BY
    CASE WHEN Result = N'FAIL' THEN 0 ELSE 1 END,
    N;
GO
