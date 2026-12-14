/* =====================================================================
   SRMS - Academic Module (Member 3)
   File 3 of 4 : academic_03_permissions.sql
   SQL-level GRANT / DENY EXECUTE for the academic procedures.
   Pattern is identical to Member 2's roles_permissions.sql:
     GRANT to the roles that hold the permission code (+ srms_app_user),
     DENY to every other role. Tables stay DENY-ed; access is via procedures.
   The real check is still usp_CheckAccess inside each procedure.
   Run after academic_02_procedures.sql and Member 2's roles_permissions.sql.
   Generated from academic_02_procedures.sql + ROLE_PERMISSION - re-generate
   if a procedure or a permission code changes.
   ===================================================================== */
USE SRMS_DB;
GO
IF DB_NAME() <> N'SRMS_DB'
   OR DATABASE_PRINCIPAL_ID(N'srms_app_user') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'srms_Admin') IS NULL
   OR OBJECT_ID(N'dbo.usp_Course_ListPublic', N'P') IS NULL
BEGIN
    RAISERROR(N'Wrong database, or roles_permissions.sql / academic_02_procedures.sql were not run. Script stopped.', 16, 1);
    RETURN;
END;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    -- helper: internal only
    DENY EXECUTE ON dbo.usp_Acad_AssertCourseScope
    TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

    -- VIEW_PUBLIC_COURSES
    GRANT EXECUTE ON dbo.usp_Course_ListPublic
    TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_Guest, srms_app_user;

    -- VIEW_COURSE_DETAILS
    GRANT EXECUTE ON dbo.usp_Course_ListMine
    TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Course_ListMine
    TO srms_Guest;

    -- VIEW_COURSE_DETAILS
    GRANT EXECUTE ON dbo.usp_Course_GetDetails
    TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Course_GetDetails
    TO srms_Guest;

    -- MANAGE_COURSES
    GRANT EXECUTE ON dbo.usp_Course_Create
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Course_Create
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_COURSES
    GRANT EXECUTE ON dbo.usp_Course_Update
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Course_Update
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_COURSES
    GRANT EXECUTE ON dbo.usp_Course_Delete
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Course_Delete
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_STUDENTS
    GRANT EXECUTE ON dbo.usp_Student_Create
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_Create
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_STUDENTS
    GRANT EXECUTE ON dbo.usp_Student_Update
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_Update
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_STUDENTS
    GRANT EXECUTE ON dbo.usp_Student_Delete
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_Delete
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- VIEW_OWN_PROFILE
    GRANT EXECUTE ON dbo.usp_Student_GetMyProfile
    TO srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_GetMyProfile
    TO srms_Admin, srms_Instructor, srms_TA, srms_Guest;

    -- VIEW_ASSIGNED_STUDENTS
    GRANT EXECUTE ON dbo.usp_Student_Get
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_Get
    TO srms_Student, srms_Guest;

    -- VIEW_ASSIGNED_STUDENTS
    GRANT EXECUTE ON dbo.usp_Student_Search
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Student_Search
    TO srms_Student, srms_Guest;

    -- MANAGE_INSTRUCTORS
    GRANT EXECUTE ON dbo.usp_Instructor_Create
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_Create
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_INSTRUCTORS
    GRANT EXECUTE ON dbo.usp_Instructor_Update
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_Update
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_INSTRUCTORS
    GRANT EXECUTE ON dbo.usp_Instructor_Delete
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_Delete
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- VIEW_INSTRUCTORS
    GRANT EXECUTE ON dbo.usp_Instructor_List
    TO srms_Admin, srms_Instructor, srms_TA, srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_List
    TO srms_Guest;

    -- VIEW_OWN_PROFILE
    GRANT EXECUTE ON dbo.usp_Instructor_GetMyProfile
    TO srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_GetMyProfile
    TO srms_Admin, srms_TA, srms_Student, srms_Guest;

    -- EDIT_OWN_PROFILE
    GRANT EXECUTE ON dbo.usp_Instructor_UpdateMyProfile
    TO srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Instructor_UpdateMyProfile
    TO srms_Admin, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_ENROLLMENT
    GRANT EXECUTE ON dbo.usp_Enrollment_Add
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Enrollment_Add
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_ENROLLMENT
    GRANT EXECUTE ON dbo.usp_Enrollment_Remove
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Enrollment_Remove
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- VIEW_ASSIGNED_STUDENTS
    GRANT EXECUTE ON dbo.usp_Enrollment_ListByCourse
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Enrollment_ListByCourse
    TO srms_Student, srms_Guest;

    -- MANAGE_ASSIGNMENTS
    GRANT EXECUTE ON dbo.usp_Teaching_Assign
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Teaching_Assign
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- MANAGE_ASSIGNMENTS
    GRANT EXECUTE ON dbo.usp_Teaching_Unassign
    TO srms_Admin, srms_app_user;

    DENY EXECUTE ON dbo.usp_Teaching_Unassign
    TO srms_Instructor, srms_TA, srms_Student, srms_Guest;

    -- EDIT_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_Record
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_Record
    TO srms_Student, srms_Guest;

    -- EDIT_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_Update
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_Update
    TO srms_Student, srms_Guest;

    -- EDIT_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_Delete
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_Delete
    TO srms_TA, srms_Student, srms_Guest;

    -- VIEW_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_ListByCourse
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_ListByCourse
    TO srms_Student, srms_Guest;

    -- VIEW_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_Summary
    TO srms_Admin, srms_Instructor, srms_TA, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_Summary
    TO srms_Student, srms_Guest;

    -- VIEW_OWN_ATTENDANCE
    GRANT EXECUTE ON dbo.usp_Attendance_ListMine
    TO srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Attendance_ListMine
    TO srms_Admin, srms_Instructor, srms_TA, srms_Guest;

    -- EDIT_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_Enter
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_Enter
    TO srms_TA, srms_Student, srms_Guest;

    -- EDIT_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_Update
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_Update
    TO srms_TA, srms_Student, srms_Guest;

    -- EDIT_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_Delete
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_Delete
    TO srms_TA, srms_Student, srms_Guest;

    -- PUBLISH_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_Publish
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_Publish
    TO srms_TA, srms_Student, srms_Guest;

    -- VIEW_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_ListByCourse
    TO srms_Admin, srms_Instructor, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_ListByCourse
    TO srms_TA, srms_Student, srms_Guest;

    -- VIEW_OWN_PUBLISHED_GRADES
    GRANT EXECUTE ON dbo.usp_Grade_ListMine
    TO srms_Student, srms_app_user;

    DENY EXECUTE ON dbo.usp_Grade_ListMine
    TO srms_Admin, srms_Instructor, srms_TA, srms_Guest;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

SELECT
    OBJECT_NAME(major_id) AS ProcedureName,
    USER_NAME(grantee_principal_id) AS Principal,
    state_desc
FROM sys.database_permissions
WHERE class = 1
  AND permission_name = N'EXECUTE'
  AND OBJECT_NAME(major_id) LIKE N'usp[_]%'
  AND (OBJECT_NAME(major_id) LIKE N'usp[_]Course%' OR OBJECT_NAME(major_id) LIKE N'usp[_]Student%'
    OR OBJECT_NAME(major_id) LIKE N'usp[_]Instructor%' OR OBJECT_NAME(major_id) LIKE N'usp[_]Enrollment%'
    OR OBJECT_NAME(major_id) LIKE N'usp[_]Teaching%' OR OBJECT_NAME(major_id) LIKE N'usp[_]Attendance%'
    OR OBJECT_NAME(major_id) LIKE N'usp[_]Grade%' OR OBJECT_NAME(major_id) LIKE N'usp[_]Acad%')
ORDER BY ProcedureName, Principal;
GO
