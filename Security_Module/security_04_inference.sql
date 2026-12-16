USE SRMS_DB;
GO

IF OBJECT_ID(N'dbo.Attendance_Course_KSafe', N'V') IS NOT NULL DROP VIEW dbo.Attendance_Course_KSafe;
IF OBJECT_ID(N'dbo.vTA_Student', N'V') IS NOT NULL DROP VIEW dbo.vTA_Student;
IF OBJECT_ID(N'dbo.vStudent_Course', N'V') IS NOT NULL DROP VIEW dbo.vStudent_Course;
GO

CREATE VIEW dbo.Attendance_Course_KSafe AS
SELECT CourseID,
       COUNT(DISTINCT StudentID) AS n,
       CONVERT(DECIMAL(5, 2), 100.0 * SUM(CASE WHEN Status = 1 THEN 1 ELSE 0 END) / COUNT(*)) AS PercentPresent
FROM dbo.ATTENDANCE
GROUP BY CourseID
HAVING COUNT(DISTINCT StudentID) >= 3;
GO

CREATE VIEW dbo.vTA_Student AS
SELECT StudentID, FullName, Department
FROM dbo.STUDENT;
GO

CREATE VIEW dbo.vStudent_Course AS
SELECT CourseID, CourseName, PublicInfo
FROM dbo.COURSE;
GO

GRANT SELECT ON dbo.vTA_Student TO srms_TA;
GRANT SELECT ON dbo.vStudent_Course TO srms_Student;
DENY VIEW DEFINITION ON dbo.STUDENT TO srms_TA, srms_Student, srms_Guest;

DENY CREATE VIEW TO srms_Instructor;
DENY CREATE VIEW TO srms_TA;
DENY CREATE VIEW TO srms_Student;
DENY CREATE VIEW TO srms_Guest;
DENY CREATE VIEW TO srms_app_user;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Stats_CourseAttendance
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'ATTENDANCE';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    IF NOT EXISTS (SELECT 1 FROM dbo.Attendance_Course_KSafe WHERE CourseID = @CourseID)
    BEGIN
        EXEC dbo.usp_Audit @Me, N'INFERENCE_BLOCKED', N'ATTENDANCE', N'Denied', N'Group smaller than 3';
        THROW 50032, N'Inference control: the group is too small to show statistics.', 1;
    END;

    SELECT CourseID, n, PercentPresent
    FROM dbo.Attendance_Course_KSafe
    WHERE CourseID = @CourseID;
END;
GO

GRANT EXECUTE ON dbo.usp_Stats_CourseAttendance
TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

DENY EXECUTE ON dbo.usp_Stats_CourseAttendance
TO srms_Student, srms_Guest;
GO