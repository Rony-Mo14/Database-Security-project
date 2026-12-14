/* =====================================================================
   SRMS - Academic Module (Member 3)
   File 4 of 4 : academic_04_tests.sql

   Run after files 1-3 (and Member 2's files), as sysadmin/dbo, on a TEST copy.
   Uses the sample data (admin, dr_mohamed, dr_ahmed, ta_ali, student1,
   student2, student4, guest1). It creates temporary sessions directly in
   SESSIONS (no password / lockout noise) and removes everything it creates.
   Last result grid: every row must say PASS. (AUDIT_LOG rows are kept.)
   ===================================================================== */
USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB' OR OBJECT_ID(N'dbo.usp_Grade_Enter', N'P') IS NULL
    THROW 50000, N'Wrong database, or academic_02_procedures.sql was not run.', 1;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'tempdb..#R') IS NOT NULL DROP TABLE #R;
IF OBJECT_ID(N'tempdb..#Tok') IS NOT NULL DROP TABLE #Tok;
IF OBJECT_ID(N'tempdb..#capCourse') IS NOT NULL DROP TABLE #capCourse;
IF OBJECT_ID(N'tempdb..#capStudent') IS NOT NULL DROP TABLE #capStudent;
IF OBJECT_ID(N'tempdb..#capStudentOne') IS NOT NULL DROP TABLE #capStudentOne;
IF OBJECT_ID(N'tempdb..#capGrades') IS NOT NULL DROP TABLE #capGrades;
IF OBJECT_ID(N'tempdb..#capMyGrades') IS NOT NULL DROP TABLE #capMyGrades;
IF OBJECT_ID(N'tempdb..#capAtt') IS NOT NULL DROP TABLE #capAtt;
IF OBJECT_ID(N'tempdb..#capSum') IS NOT NULL DROP TABLE #capSum;
IF OBJECT_ID(N'tempdb..#capInstr') IS NOT NULL DROP TABLE #capInstr;

CREATE TABLE #R (N INT IDENTITY(1,1), TestName NVARCHAR(120), Result NVARCHAR(6), Detail NVARCHAR(300));
CREATE TABLE #Tok (Username NVARCHAR(50) PRIMARY KEY, Token UNIQUEIDENTIFIER);

CREATE TABLE #capCourse     (CourseID INT, CourseName NVARCHAR(100), PublicInfo NVARCHAR(MAX));
CREATE TABLE #capStudent    (StudentID INT, FullName NVARCHAR(100), Email NVARCHAR(100), Department NVARCHAR(50), ClearanceLevel INT);
CREATE TABLE #capStudentOne (StudentID INT, FullName NVARCHAR(100), Email NVARCHAR(100), DOB DATE, Department NVARCHAR(50), ClearanceLevel INT, Phone NVARCHAR(20));
CREATE TABLE #capGrades     (GradeID INT, StudentID INT, FullName NVARCHAR(100), GradeValue NVARCHAR(10), IsPublished BIT, DateEntered DATETIME, EnteredByUsername NVARCHAR(50));
CREATE TABLE #capMyGrades   (CourseID INT, CourseName NVARCHAR(100), GradeValue NVARCHAR(10), DateEntered DATETIME);
CREATE TABLE #capAtt        (AttendanceID INT, StudentID INT, FullName NVARCHAR(100), Status BIT, DateRecorded DATETIME, RecordedByUsername NVARCHAR(50));
CREATE TABLE #capSum        (StudentID INT, FullName NVARCHAR(100), Sessions INT, PresentCount INT, PercentPresent DECIMAL(5,2));
CREATE TABLE #capInstr      (InstructorID INT, FullName NVARCHAR(100), Email NVARCHAR(100), ClearanceLevel INT);

-- clean leftovers of a previous failed run
DELETE FROM dbo.ATTENDANCE WHERE DateRecorded >= '2020-01-15' AND DateRecorded < '2020-01-16';
DELETE FROM dbo.GRADES WHERE StudentID = 4 AND CourseID = 1;
DELETE FROM dbo.ENROLLMENT WHERE StudentID = 3 AND CourseID = 6;
DELETE FROM dbo.TEACHING_ASSIGNMENT WHERE UserID = (SELECT UserID FROM dbo.USERS WHERE Username = N'ta_ali') AND CourseID = 3;
DELETE FROM dbo.STUDENT WHERE Email IN (N'zz.test@srms.test');
DELETE FROM dbo.INSTRUCTOR WHERE Email IN (N'zz.instr@srms.test');
DELETE FROM dbo.COURSE WHERE CourseName IN (N'ZZ_TEST_COURSE', N'ZZ_TEST_COURSE_RENAMED');
UPDATE dbo.INSTRUCTOR SET FullName = N'Dr Mohamed' WHERE InstructorID = 1;

-- temporary sessions
INSERT INTO #Tok (Username, Token)
SELECT Username, NEWID()
FROM dbo.USERS
WHERE Username IN (N'admin', N'dr_mohamed', N'dr_ahmed', N'ta_ali', N'student1', N'student2', N'student4', N'guest1');

INSERT INTO dbo.SESSIONS (SessionToken, UserID, CreatedAt, LastActivity, ExpiresAt, IsActive)
SELECT T.Token, U.UserID, GETDATE(), GETDATE(), DATEADD(MINUTE, 60, GETDATE()), 1
FROM #Tok T
INNER JOIN dbo.USERS U ON U.Username = T.Username;

SELECT COUNT(*) AS TestSessionsCreated_ShouldBe8 FROM #Tok;
GO

CREATE PROCEDURE #expect
    @name NVARCHAR(120),
    @expected INT,                -- 0 = must succeed, otherwise the exact error number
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
    @tAhm   UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'dr_ahmed'),
    @tTA    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'ta_ali'),
    @tS1    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student1'),
    @tS2    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student2'),
    @tS4    UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'student4'),
    @tGuest UNIQUEIDENTIFIER = (SELECT Token FROM #Tok WHERE Username = N'guest1'),
    @tBad   UNIQUEIDENTIFIER = NEWID(),
    @cnt INT, @cid INT, @sid INT, @iid INT, @aid INT, @gid INT, @s NVARCHAR(MAX);

/* ---------- 1. sessions ---------- */
EXEC #expect N'1.1 Unknown token rejected (50003)', 50003, @tBad,
    N'EXEC dbo.usp_Course_ListPublic @SessionToken = @t';

/* ---------- 2. COURSE ---------- */
DELETE FROM #capCourse;
EXEC #expect N'2.1 Guest can list public courses', 0, @tGuest,
    N'INSERT INTO #capCourse EXEC dbo.usp_Course_ListPublic @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.2 Public list returns the 6 sample courses (>= 6)',
       CASE WHEN COUNT(*) >= 6 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capCourse;

DELETE FROM #capCourse;
EXEC #expect N'2.3 Search with a literal % wildcard matches nothing', 0, @tGuest,
    N'INSERT INTO #capCourse EXEC dbo.usp_Course_ListPublic @SessionToken = @t, @Search = N''%''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.4 Wildcard is escaped (0 rows)', CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capCourse;

EXEC #expect N'2.5 Guest cannot read course details (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 1';
EXEC #expect N'2.6 Student1 can read details of an enrolled course', 0, @tS1,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 1';
EXEC #expect N'2.7 Student1 blocked from a course not enrolled in (50021)', 50021, @tS1,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 3';
EXEC #expect N'2.8 Instructor blocked from an unassigned course (50021)', 50021, @tMoh,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 2';
EXEC #expect N'2.9 Instructor reads an assigned course', 0, @tMoh,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 1';
EXEC #expect N'2.10 Nonexistent course (50020)', 50020, @tAdmin,
    N'EXEC dbo.usp_Course_GetDetails @SessionToken = @t, @CourseID = 9999';

DELETE FROM #capCourse;
EXEC #expect N'2.11 Student1 ListMine', 0, @tS1,
    N'INSERT INTO #capCourse EXEC dbo.usp_Course_ListMine @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.12 Student1 sees exactly his 2 courses', CASE WHEN COUNT(*) = 2 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capCourse;

EXEC #expect N'2.13 Instructor cannot create a course (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Course_Create @SessionToken = @t, @CourseName = N''ZZ_TEST_COURSE''';
EXEC #expect N'2.14 Admin: empty course name (50022)', 50022, @tAdmin,
    N'EXEC dbo.usp_Course_Create @SessionToken = @t, @CourseName = N''   ''';
EXEC #expect N'2.15 Admin creates a course', 0, @tAdmin,
    N'EXEC dbo.usp_Course_Create @SessionToken = @t, @CourseName = N''ZZ_TEST_COURSE'', @Description = N''test'', @PublicInfo = N''test''';
EXEC #expect N'2.16 Duplicate course name (50024)', 50024, @tAdmin,
    N'EXEC dbo.usp_Course_Create @SessionToken = @t, @CourseName = N''ZZ_TEST_COURSE''';
SELECT @cid = CourseID FROM dbo.COURSE WHERE CourseName = N'ZZ_TEST_COURSE';
SET @s = N'EXEC dbo.usp_Course_Update @SessionToken = @t, @CourseID = ' + CONVERT(NVARCHAR(12), @cid) + N', @CourseName = N''ZZ_TEST_COURSE_RENAMED''';
EXEC #expect N'2.17 Admin renames the course', 0, @tAdmin, @s;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'2.18 Rename persisted', CASE WHEN EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @cid AND CourseName = N'ZZ_TEST_COURSE_RENAMED') THEN N'PASS' ELSE N'FAIL' END, N'';
EXEC #expect N'2.19 Cannot delete a course that has data (50025)', 50025, @tAdmin,
    N'EXEC dbo.usp_Course_Delete @SessionToken = @t, @CourseID = 1';
SET @s = N'EXEC dbo.usp_Course_Delete @SessionToken = @t, @CourseID = ' + CONVERT(NVARCHAR(12), @cid);
EXEC #expect N'2.20 Admin deletes the empty test course', 0, @tAdmin, @s;

/* ---------- 3. STUDENT ---------- */
EXEC #expect N'3.1 Bad email rejected (50022)', 50022, @tAdmin,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''not-an-email'', @DOB = ''2004-01-01'', @Department = N''CS''';
EXEC #expect N'3.2 Future DOB rejected (50022)', 50022, @tAdmin,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''zz.test@srms.test'', @DOB = ''2999-01-01'', @Department = N''CS''';
EXEC #expect N'3.3 Bad phone rejected (50022)', 50022, @tAdmin,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''zz.test@srms.test'', @DOB = ''2004-01-01'', @Department = N''CS'', @Phone = N''12ab''';
EXEC #expect N'3.4 Instructor cannot create students (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''zz.test@srms.test'', @DOB = ''2004-01-01'', @Department = N''CS''';
EXEC #expect N'3.5 Admin creates a student with an encrypted phone', 0, @tAdmin,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''zz.test@srms.test'', @DOB = ''2004-01-01'', @Department = N''CS'', @Phone = N''+20 100 123 4567''';
EXEC #expect N'3.6 Duplicate email (50024)', 50024, @tAdmin,
    N'EXEC dbo.usp_Student_Create @SessionToken = @t, @FullName = N''Zed Test'', @Email = N''zz.test@srms.test'', @DOB = ''2004-01-01'', @Department = N''CS''';
SELECT @sid = StudentID FROM dbo.STUDENT WHERE Email = N'zz.test@srms.test';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.7 Phone_Enc is ciphertext, not plain text',
       CASE WHEN Phone_Enc IS NOT NULL AND DATALENGTH(Phone_Enc) > 40
                 AND CONVERT(VARCHAR(100), Phone_Enc) NOT LIKE N'%123%' THEN N'PASS' ELSE N'FAIL' END,
       N'bytes=' + CONVERT(NVARCHAR(10), DATALENGTH(Phone_Enc))
FROM dbo.STUDENT WHERE StudentID = @sid;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.8 StudentID_Enc filled', CASE WHEN StudentID_Enc IS NOT NULL THEN N'PASS' ELSE N'FAIL' END, N''
FROM dbo.STUDENT WHERE StudentID = @sid;

DELETE FROM #capStudentOne;
SET @s = N'INSERT INTO #capStudentOne EXEC dbo.usp_Student_Get @SessionToken = @t, @StudentID = ' + CONVERT(NVARCHAR(12), @sid);
EXEC #expect N'3.9 Admin reads the student (phone decrypts)', 0, @tAdmin, @s;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.10 Admin sees decrypted phone', CASE WHEN COUNT(*) = 1 AND MAX(Phone) = N'+20 100 123 4567' THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capStudentOne;
EXEC #expect N'3.11 Instructor cannot see a student outside his courses (50021)', 50021, @tMoh, @s;

DELETE FROM #capStudentOne;
EXEC #expect N'3.12 Instructor reads a student in his course', 0, @tMoh,
    N'INSERT INTO #capStudentOne EXEC dbo.usp_Student_Get @SessionToken = @t, @StudentID = 1';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.13 Non-admin gets NULL phone and NULL clearance', CASE WHEN COUNT(*) = 1 AND MAX(Phone) IS NULL AND MAX(ClearanceLevel) IS NULL THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capStudentOne;

EXEC #expect N'3.14 Student cannot search students (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Student_Search @SessionToken = @t';
EXEC #expect N'3.15 Guest cannot search students (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Student_Search @SessionToken = @t';

DELETE FROM #capStudent;
EXEC #expect N'3.16 Instructor search', 0, @tMoh,
    N'INSERT INTO #capStudent EXEC dbo.usp_Student_Search @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.17 dr_mohamed sees only his 6 students (courses 1 and 5)', CASE WHEN COUNT(*) = 6 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capStudent;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.18 Instructor gets NULL clearance column', CASE WHEN COUNT(ClearanceLevel) = 0 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capStudent;

DELETE FROM #capStudent;
EXEC #expect N'3.19 TA search', 0, @tTA,
    N'INSERT INTO #capStudent EXEC dbo.usp_Student_Search @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.20 ta_ali sees only his 6 students (courses 1 and 2)', CASE WHEN COUNT(*) = 6 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capStudent;

DELETE FROM #capStudent;
EXEC #expect N'3.21 Admin search by name', 0, @tAdmin,
    N'INSERT INTO #capStudent EXEC dbo.usp_Student_Search @SessionToken = @t, @Search = N''Sara''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.22 Search "Sara" finds Sara Ahmed', CASE WHEN COUNT(*) >= 1 AND MAX(CASE WHEN FullName = N'Sara Ahmed' THEN 1 ELSE 0 END) = 1 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capStudent;

DELETE FROM #capStudent;
EXEC #expect N'3.23 SQL-injection style search is treated as text', 0, @tAdmin,
    N'INSERT INTO #capStudent EXEC dbo.usp_Student_Search @SessionToken = @t, @Search = N''x'''' OR 1=1 --''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.24 Injection string returns 0 rows', CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capStudent;

EXEC #expect N'3.25 Instructor cannot delete a student (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Student_Delete @SessionToken = @t, @StudentID = 1';
EXEC #expect N'3.26 Cannot delete a student that has data (50025)', 50025, @tAdmin,
    N'EXEC dbo.usp_Student_Delete @SessionToken = @t, @StudentID = 1';
SET @s = N'EXEC dbo.usp_Student_Update @SessionToken = @t, @StudentID = ' + CONVERT(NVARCHAR(12), @sid) + N', @Department = N''IS'', @Phone = N''''';
EXEC #expect N'3.27 Admin updates department and clears phone', 0, @tAdmin, @s;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.28 Update persisted', CASE WHEN Department = N'IS' AND Phone_Enc IS NULL THEN N'PASS' ELSE N'FAIL' END, N'' FROM dbo.STUDENT WHERE StudentID = @sid;
SET @s = N'EXEC dbo.usp_Student_Delete @SessionToken = @t, @StudentID = ' + CONVERT(NVARCHAR(12), @sid);
EXEC #expect N'3.29 Admin deletes the test student', 0, @tAdmin, @s;

DELETE FROM #capStudentOne;
EXEC #expect N'3.30 Student1 reads own profile', 0, @tS1,
    N'INSERT INTO #capStudentOne (StudentID, FullName, Email, DOB, Department, Phone) EXEC dbo.usp_Student_GetMyProfile @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'3.31 Own profile is student 1', CASE WHEN COUNT(*) = 1 AND MAX(StudentID) = 1 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capStudentOne;
EXEC #expect N'3.32 Guest has no own-profile permission path (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Student_GetMyProfile @SessionToken = @t';

/* ---------- 4. INSTRUCTOR ---------- */
DELETE FROM #capInstr;
EXEC #expect N'4.1 Student can list instructors', 0, @tS1,
    N'INSERT INTO #capInstr EXEC dbo.usp_Instructor_List @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'4.2 Student gets no clearance column values', CASE WHEN COUNT(*) >= 4 AND COUNT(ClearanceLevel) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capInstr;
DELETE FROM #capInstr;
EXEC #expect N'4.3 Admin lists instructors', 0, @tAdmin,
    N'INSERT INTO #capInstr EXEC dbo.usp_Instructor_List @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'4.4 Admin sees clearance values', CASE WHEN COUNT(ClearanceLevel) >= 4 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capInstr;
EXEC #expect N'4.5 Guest cannot list instructors (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Instructor_List @SessionToken = @t';
EXEC #expect N'4.6 TA cannot create instructors (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Instructor_Create @SessionToken = @t, @FullName = N''Dr Zed'', @Email = N''zz.instr@srms.test''';
EXEC #expect N'4.7 Admin creates an instructor', 0, @tAdmin,
    N'EXEC dbo.usp_Instructor_Create @SessionToken = @t, @FullName = N''Dr Zed'', @Email = N''zz.instr@srms.test'', @ClearanceLevel = 3';
EXEC #expect N'4.8 Duplicate instructor email (50024)', 50024, @tAdmin,
    N'EXEC dbo.usp_Instructor_Create @SessionToken = @t, @FullName = N''Dr Zed'', @Email = N''zz.instr@srms.test''';
SELECT @iid = InstructorID FROM dbo.INSTRUCTOR WHERE Email = N'zz.instr@srms.test';
SET @s = N'EXEC dbo.usp_Instructor_Delete @SessionToken = @t, @InstructorID = ' + CONVERT(NVARCHAR(12), @iid);
EXEC #expect N'4.9 Admin deletes the test instructor', 0, @tAdmin, @s;
EXEC #expect N'4.10 Cannot delete an instructor linked to a user (50025)', 50025, @tAdmin,
    N'EXEC dbo.usp_Instructor_Delete @SessionToken = @t, @InstructorID = 1';
EXEC #expect N'4.11 Instructor edits own profile', 0, @tMoh,
    N'EXEC dbo.usp_Instructor_UpdateMyProfile @SessionToken = @t, @FullName = N''Dr Mohamed Test''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'4.12 Own-profile edit persisted and clearance untouched', CASE WHEN FullName = N'Dr Mohamed Test' AND ClearanceLevel = 3 THEN N'PASS' ELSE N'FAIL' END, N'' FROM dbo.INSTRUCTOR WHERE InstructorID = 1;
UPDATE dbo.INSTRUCTOR SET FullName = N'Dr Mohamed' WHERE InstructorID = 1;
EXEC #expect N'4.13 Student cannot edit an instructor profile (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Instructor_UpdateMyProfile @SessionToken = @t, @FullName = N''Hacker''';

/* ---------- 5. ENROLLMENT and TEACHING ASSIGNMENT ---------- */
EXEC #expect N'5.1 Instructor cannot enroll students (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Enrollment_Add @SessionToken = @t, @StudentID = 3, @CourseID = 6';
EXEC #expect N'5.2 Admin enrolls student 3 in course 6', 0, @tAdmin,
    N'EXEC dbo.usp_Enrollment_Add @SessionToken = @t, @StudentID = 3, @CourseID = 6';
EXEC #expect N'5.3 Double enrollment (50024)', 50024, @tAdmin,
    N'EXEC dbo.usp_Enrollment_Add @SessionToken = @t, @StudentID = 3, @CourseID = 6';
EXEC #expect N'5.4 Admin removes the enrollment', 0, @tAdmin,
    N'EXEC dbo.usp_Enrollment_Remove @SessionToken = @t, @StudentID = 3, @CourseID = 6';
EXEC #expect N'5.5 Cannot remove enrollment that has grades/attendance (50025)', 50025, @tAdmin,
    N'EXEC dbo.usp_Enrollment_Remove @SessionToken = @t, @StudentID = 1, @CourseID = 1';
EXEC #expect N'5.6 Instructor lists enrollment of own course', 0, @tMoh,
    N'EXEC dbo.usp_Enrollment_ListByCourse @SessionToken = @t, @CourseID = 1';
EXEC #expect N'5.7 Instructor blocked on another course (50021)', 50021, @tMoh,
    N'EXEC dbo.usp_Enrollment_ListByCourse @SessionToken = @t, @CourseID = 2';
EXEC #expect N'5.8 Assigning a Student user is rejected (50022)', 50022, @tAdmin,
    N'DECLARE @u INT = (SELECT UserID FROM dbo.USERS WHERE Username = N''student1''); EXEC dbo.usp_Teaching_Assign @SessionToken = @t, @UserID = @u, @CourseID = 3';
EXEC #expect N'5.9 Admin assigns the TA to course 3', 0, @tAdmin,
    N'DECLARE @u INT = (SELECT UserID FROM dbo.USERS WHERE Username = N''ta_ali''); EXEC dbo.usp_Teaching_Assign @SessionToken = @t, @UserID = @u, @CourseID = 3';
EXEC #expect N'5.10 TA now sees course 3', 0, @tTA,
    N'EXEC dbo.usp_Enrollment_ListByCourse @SessionToken = @t, @CourseID = 3';
EXEC #expect N'5.11 Duplicate assignment (50024)', 50024, @tAdmin,
    N'DECLARE @u INT = (SELECT UserID FROM dbo.USERS WHERE Username = N''ta_ali''); EXEC dbo.usp_Teaching_Assign @SessionToken = @t, @UserID = @u, @CourseID = 3';
EXEC #expect N'5.12 Admin unassigns the TA', 0, @tAdmin,
    N'DECLARE @u INT = (SELECT UserID FROM dbo.USERS WHERE Username = N''ta_ali''); EXEC dbo.usp_Teaching_Unassign @SessionToken = @t, @UserID = @u, @CourseID = 3';
EXEC #expect N'5.13 TA loses access again (50021)', 50021, @tTA,
    N'EXEC dbo.usp_Enrollment_ListByCourse @SessionToken = @t, @CourseID = 3';

/* ---------- 6. ATTENDANCE (test date 2020-01-15, course 1, student 1) ---------- */
EXEC #expect N'6.1 TA records attendance (insert)', 0, @tTA,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1, @Date = ''2020-01-15''';
EXEC #expect N'6.2 Same day again updates, no duplicate', 0, @tTA,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 0, @Date = ''2020-01-15''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'6.3 Exactly one row for that day, status = absent',
       CASE WHEN COUNT(*) = 1 AND MAX(CONVERT(INT, Status)) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*))
FROM dbo.ATTENDANCE WHERE StudentID = 1 AND CourseID = 1 AND DateRecorded >= '2020-01-15' AND DateRecorded < '2020-01-16';
EXEC #expect N'6.4 TA blocked on an unassigned course (50021)', 50021, @tTA,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 5, @StudentID = 4, @Status = 1, @Date = ''2020-01-15''';
EXEC #expect N'6.5 Student not enrolled (50023)', 50023, @tTA,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 3, @Status = 1, @Date = ''2020-01-15''';
EXEC #expect N'6.6 Future date rejected (50022)', 50022, @tTA,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1, @Date = ''2999-01-01''';
EXEC #expect N'6.7 Student cannot record attendance (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1';
EXEC #expect N'6.8 Guest cannot record attendance (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Attendance_Record @SessionToken = @t, @CourseID = 1, @StudentID = 1, @Status = 1';
SELECT @aid = AttendanceID FROM dbo.ATTENDANCE WHERE StudentID = 1 AND CourseID = 1 AND DateRecorded >= '2020-01-15' AND DateRecorded < '2020-01-16';

DELETE FROM #capAtt;
EXEC #expect N'6.9 Instructor lists attendance of own course', 0, @tMoh,
    N'INSERT INTO #capAtt EXEC dbo.usp_Attendance_ListByCourse @SessionToken = @t, @CourseID = 1';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'6.10 Listing contains the test row', CASE WHEN SUM(CASE WHEN CAST(DateRecorded AS DATE) = '2020-01-15' THEN 1 ELSE 0 END) = 1 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capAtt;
EXEC #expect N'6.11 Instructor blocked on another course (50021)', 50021, @tMoh,
    N'EXEC dbo.usp_Attendance_ListByCourse @SessionToken = @t, @CourseID = 2';
DELETE FROM #capSum;
EXEC #expect N'6.12 Attendance summary', 0, @tMoh,
    N'INSERT INTO #capSum EXEC dbo.usp_Attendance_Summary @SessionToken = @t, @CourseID = 1';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'6.13 Summary has one row per enrolled student (4)', CASE WHEN COUNT(*) = 4 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capSum;
SET @s = N'EXEC dbo.usp_Attendance_Update @SessionToken = @t, @AttendanceID = ' + CONVERT(NVARCHAR(12), @aid) + N', @Status = 1';
EXEC #expect N'6.14 TA corrects a record', 0, @tTA, @s;
SET @s = N'EXEC dbo.usp_Attendance_Delete @SessionToken = @t, @AttendanceID = ' + CONVERT(NVARCHAR(12), @aid);
EXEC #expect N'6.15 TA cannot delete attendance (50004)', 50004, @tTA, @s;
EXEC #expect N'6.16 Other instructor cannot delete it (50021)', 50021, @tAhm, @s;
EXEC #expect N'6.17 Course instructor deletes it', 0, @tMoh, @s;
EXEC #expect N'6.19 Student1 ListMine procedure works', 0, @tS1,
    N'CREATE TABLE #m (AttendanceID INT, CourseID INT, CourseName NVARCHAR(100), Status BIT, DateRecorded DATETIME); INSERT INTO #m EXEC dbo.usp_Attendance_ListMine @SessionToken = @t; DROP TABLE #m;';
EXEC #expect N'6.20 Instructor cannot use the student-only procedure (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Attendance_ListMine @SessionToken = @t';

/* ---------- 7. GRADES (test row: student 4, course 1) ---------- */
EXEC #expect N'7.1 TA cannot enter grades (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';
EXEC #expect N'7.2 Student cannot enter grades (50004)', 50004, @tS1,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''100''';
EXEC #expect N'7.3 Instructor blocked on an unassigned course (50021)', 50021, @tAhm,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';
EXEC #expect N'7.4 Text grade rejected (50022)', 50022, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''XYZ''';
EXEC #expect N'7.5 Out-of-range grade rejected (50022)', 50022, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''101''';
EXEC #expect N'7.6 Negative / symbol grade rejected (50022)', 50022, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''-5''';
EXEC #expect N'7.7 Student not enrolled (50023)', 50023, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 3, @GradeValue = N''88''';
EXEC #expect N'7.8 Instructor enters a grade (insert)', 0, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''88''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.9 Stored value is ciphertext and unpublished by default',
       CASE WHEN COUNT(*) = 1 AND MAX(DATALENGTH(GradeValue_Enc)) > 20
                 AND MAX(CONVERT(VARCHAR(200), GradeValue_Enc)) NOT LIKE N'%88%'
                 AND MAX(CONVERT(INT, IsPublished)) = 0 THEN N'PASS' ELSE N'FAIL' END, N''
FROM dbo.GRADES WHERE StudentID = 4 AND CourseID = 1;
SELECT @gid = GradeID FROM dbo.GRADES WHERE StudentID = 4 AND CourseID = 1;

DELETE FROM #capGrades;
EXEC #expect N'7.10 Instructor lists grades of own course', 0, @tMoh,
    N'INSERT INTO #capGrades EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.11 Decrypted grade shows 88 for student 4', CASE WHEN MAX(CASE WHEN StudentID = 4 AND GradeValue = N'88' THEN 1 ELSE 0 END) = 1 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capGrades;
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.12 Legacy placeholder grades were migrated (no NULL values)', CASE WHEN COUNT(*) > 0 AND SUM(CASE WHEN GradeValue IS NULL THEN 1 ELSE 0 END) = 0 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capGrades;
EXEC #expect N'7.13 Other instructor cannot list these grades (50021)', 50021, @tAhm,
    N'EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';
EXEC #expect N'7.14 TA cannot list grades (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';
EXEC #expect N'7.15 Guest cannot list grades (50004)', 50004, @tGuest,
    N'EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1';

EXEC #expect N'7.16 Re-entering updates the same row (lower-case letter accepted)', 0, @tMoh,
    N'EXEC dbo.usp_Grade_Enter @SessionToken = @t, @CourseID = 1, @StudentID = 4, @GradeValue = N''a''';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.17 Still exactly one grade row for (4,1)', CASE WHEN COUNT(*) = 1 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM dbo.GRADES WHERE StudentID = 4 AND CourseID = 1;
SET @s = N'EXEC dbo.usp_Grade_Update @SessionToken = @t, @GradeID = ' + CONVERT(NVARCHAR(12), @gid) + N', @GradeValue = N''91.5''';
EXEC #expect N'7.18 Grade_Update accepts a decimal', 0, @tMoh, @s;
EXEC #expect N'7.19 Grade_Update blocked for another instructor (50021)', 50021, @tAhm, @s;

DELETE FROM #capMyGrades;
EXEC #expect N'7.20 Student4 lists own published grades', 0, @tS4,
    N'INSERT INTO #capMyGrades EXEC dbo.usp_Grade_ListMine @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.21 Unpublished grade is hidden from the student', CASE WHEN SUM(CASE WHEN CourseID = 1 THEN 1 ELSE 0 END) = 0 OR COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capMyGrades;
EXEC #expect N'7.22 TA cannot publish (50004)', 50004, @tTA,
    N'EXEC dbo.usp_Grade_Publish @SessionToken = @t, @CourseID = 1, @StudentID = 4';
EXEC #expect N'7.23 Other instructor cannot publish (50021)', 50021, @tAhm,
    N'EXEC dbo.usp_Grade_Publish @SessionToken = @t, @CourseID = 1, @StudentID = 4';
EXEC #expect N'7.24 Instructor publishes student 4', 0, @tMoh,
    N'EXEC dbo.usp_Grade_Publish @SessionToken = @t, @CourseID = 1, @StudentID = 4';
DELETE FROM #capMyGrades;
EXEC #expect N'7.25 Student4 lists own grades again', 0, @tS4,
    N'INSERT INTO #capMyGrades EXEC dbo.usp_Grade_ListMine @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.26 Published grade now visible, decrypted (91.50 or 91.5)', CASE WHEN SUM(CASE WHEN CourseID = 1 AND GradeValue IN (N'91.5', N'91.50') THEN 1 ELSE 0 END) = 1 THEN N'PASS' ELSE N'FAIL' END, N'' FROM #capMyGrades;
DELETE FROM #capMyGrades;
EXEC #expect N'7.27 Student2 lists own grades', 0, @tS2,
    N'INSERT INTO #capMyGrades EXEC dbo.usp_Grade_ListMine @SessionToken = @t';
INSERT INTO #R (TestName, Result, Detail)
SELECT N'7.28 Student2 does NOT see student 4''s grade (only own rows)', CASE WHEN COUNT(CASE WHEN GradeValue IN (N'91.5', N'91.50') THEN 1 END) = 0 THEN N'PASS' ELSE N'FAIL' END, N'rows=' + CONVERT(NVARCHAR(10), COUNT(*)) FROM #capMyGrades;
EXEC #expect N'7.29 Instructor cannot use the student-only grade view (50004)', 50004, @tMoh,
    N'EXEC dbo.usp_Grade_ListMine @SessionToken = @t';
EXEC #expect N'7.30 Instructor un-publishes', 0, @tMoh,
    N'EXEC dbo.usp_Grade_Publish @SessionToken = @t, @CourseID = 1, @Publish = 0, @StudentID = 4';
SET @s = N'EXEC dbo.usp_Grade_Delete @SessionToken = @t, @GradeID = ' + CONVERT(NVARCHAR(12), @gid);
EXEC #expect N'7.31 TA cannot delete grades (50004)', 50004, @tTA, @s;
EXEC #expect N'7.32 Instructor deletes the test grade', 0, @tMoh, @s;

/* ---------- 8. SQL-level EXECUTE rights (role users from Member 2) ---------- */
IF DATABASE_PRINCIPAL_ID(N'srms_u_Guest') IS NOT NULL
BEGIN
    EXEC #expect N'8.1 SQL role Guest: EXECUTE denied on Grade_ListByCourse (229)', 229, @tGuest,
        N'EXECUTE AS USER = N''srms_u_Guest''; EXEC dbo.usp_Grade_ListByCourse @SessionToken = @t, @CourseID = 1; REVERT;';
    EXEC #expect N'8.2 SQL role Student: EXECUTE denied on Course_Create (229)', 229, @tS1,
        N'EXECUTE AS USER = N''srms_u_Student''; EXEC dbo.usp_Course_Create @SessionToken = @t, @CourseName = N''X''; REVERT;';
    EXEC #expect N'8.3 SQL role Instructor: helper procedure is not callable (229)', 229, @tMoh,
        N'EXECUTE AS USER = N''srms_u_Instructor''; EXEC dbo.usp_Acad_AssertCourseScope @UserID = 1, @Role = N''Admin'', @CourseID = 1; REVERT;';
    EXEC #expect N'8.4 SQL role Student: direct SELECT on GRADES denied (229)', 229, @tS1,
        N'EXECUTE AS USER = N''srms_u_Student''; SELECT TOP (1) * FROM dbo.GRADES; REVERT;';
    EXEC #expect N'8.5 SQL role Admin: EXECUTE allowed on Course_ListPublic', 0, @tAdmin,
        N'EXECUTE AS USER = N''srms_u_Admin''; EXEC dbo.usp_Course_ListPublic @SessionToken = @t; REVERT;';
END
ELSE
    INSERT INTO #R (TestName, Result, Detail)
    VALUES (N'8.x SQL role tests', N'FAIL', N'srms_u_* users missing: run Member 2 roles_permissions.sql first');

/* ---------- 9. audit trail ---------- */
INSERT INTO #R (TestName, Result, Detail)
SELECT N'9.1 Mutations and denials are written to AUDIT_LOG',
       CASE WHEN SUM(CASE WHEN Action = N'CREATE_COURSE'  AND Decision = N'Allowed' THEN 1 ELSE 0 END) >= 1
             AND SUM(CASE WHEN Action = N'ENTER_GRADE'    AND Decision = N'Allowed' THEN 1 ELSE 0 END) >= 1
             AND SUM(CASE WHEN Action = N'COURSE_SCOPE'   AND Decision = N'Denied'  THEN 1 ELSE 0 END) >= 1
             AND SUM(CASE WHEN Action = N'CHECK_ACCESS'   AND Decision = N'Denied'  THEN 1 ELSE 0 END) >= 1
            THEN N'PASS' ELSE N'FAIL' END, N''
FROM dbo.AUDIT_LOG;
GO

/* ---------- cleanup of everything the tests created ---------- */
DELETE FROM dbo.ATTENDANCE WHERE DateRecorded >= '2020-01-15' AND DateRecorded < '2020-01-16';
DELETE FROM dbo.GRADES WHERE StudentID = 4 AND CourseID = 1;
DELETE FROM dbo.ENROLLMENT WHERE StudentID = 3 AND CourseID = 6 AND NOT EXISTS (SELECT 1 FROM dbo.GRADES G WHERE G.StudentID = 3 AND G.CourseID = 6);
DELETE FROM dbo.TEACHING_ASSIGNMENT WHERE UserID = (SELECT UserID FROM dbo.USERS WHERE Username = N'ta_ali') AND CourseID = 3;
DELETE FROM dbo.STUDENT WHERE Email = N'zz.test@srms.test';
DELETE FROM dbo.INSTRUCTOR WHERE Email = N'zz.instr@srms.test';
DELETE FROM dbo.COURSE WHERE CourseName IN (N'ZZ_TEST_COURSE', N'ZZ_TEST_COURSE_RENAMED');
UPDATE dbo.INSTRUCTOR SET FullName = N'Dr Mohamed' WHERE InstructorID = 1;
DELETE FROM dbo.SESSIONS WHERE SessionToken IN (SELECT Token FROM #Tok);
GO

SELECT COUNT(*) AS Total,
       SUM(CASE WHEN Result = N'PASS' THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Result = N'FAIL' THEN 1 ELSE 0 END) AS Failed
FROM #R;

SELECT N, TestName, Result, Detail
FROM #R
ORDER BY CASE WHEN Result = N'FAIL' THEN 0 ELSE 1 END, N;
GO
