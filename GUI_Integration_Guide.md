# SRMS - Authentication and RBAC
## GUI Integration Handoff Contract

- **Purpose:** This document defines the SQL integration contract for the WinForms GUI and ADO.NET layer.
- **Database:** `SRMS_DB`
- **Database Schema:** `dbo`
- **Application SQL Login:** `srms_app`

---

## 1. Database Connection

The desktop application connects to SQL Server through ADO.NET using the dedicated SQL login `srms_app`.

### Connection Requirements
- Use SQL Server Authentication.
- Do not use a `sysadmin` account for application operations.
- Do not hardcode credentials in source code.
- Store connection settings securely outside the committed source code.
- Do not allow the GUI to execute direct `SELECT`, `INSERT`, `UPDATE`, or `DELETE` statements against protected tables.
- Perform application operations through the authorized stored procedures.

The actual server name and credentials must be configured locally.

---

## 2. Authentication Procedures

### 2.1 `dbo.usp_Login`
**Purpose:** Authenticates a user and creates a session.

| Parameter | SQL Type | Direction | Required |
| :--- | :--- | :--- | :--- |
| `@Username` | `NVARCHAR(50)` | Input | Yes |
| `@Password` | `NVARCHAR(100)` | Input | Yes |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Output | Yes |

**Result Sets:**
1. **Result set 1:** User session information.
   - `SessionToken`
   - `UserID`
   - `Username`
   - `Role`
   - `ClearanceLevel`
   - `StudentID`
   - `InstructorID`
   - `ExpiresAt`
2. **Result set 2:** Permissions assigned to the authenticated role.
   - `PermissionCode`

> **Important:** The output `SessionToken` must be retained by the GUI for subsequent authenticated operations.

### 2.2 `dbo.usp_GetSession`
**Purpose:** Retrieves current session information and role permissions.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |

**Result Sets:**
1. Session and user information.
2. Role permission codes.

### 2.3 `dbo.usp_ValidateSession`
**Purpose:** Validates a session and refreshes its activity and expiration time.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |
| `@UserID` | `INT` | Output |
| `@Role` | `NVARCHAR(20)` | Output |
| `@ClearanceLevel` | `INT` | Output |

No result set is returned.

> **Note:** Session idle timeout is 30 minutes.

### 2.4 `dbo.usp_Logout`
**Purpose:** Deactivates the specified session and records the logout event.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |

No result set is returned.

---

## 3. Authorization Procedure

### `dbo.usp_CheckAccess`
**Purpose:** Validates the session and checks whether the current role has the requested permission.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |
| `@PermissionCode` | `NVARCHAR(50)` | Input |
| `@UserID` | `INT` | Output |
| `@Role` | `NVARCHAR(20)` | Output |
| `@ClearanceLevel` | `INT` | Output |

No result set is returned.

The GUI should use the returned role and permission information to control the availability of application operations. SQL Server remains responsible for enforcing authorization.

---

## 4. Administrative Procedures

All administrative procedures require a valid session and the `MANAGE_USERS` permission.

### 4.1 `dbo.usp_Admin_ListUsers`

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |

**Result Set:** User records containing:
- `UserID`
- `Username`
- `Role`
- `ClearanceLevel`
- `StudentID`
- `InstructorID`
- `IsActive`
- `FailedLogins`
- `LockoutUntil`
- `CreatedAt`

### 4.2 `dbo.usp_Admin_CreateUser`

| Parameter | SQL Type | Direction | Required |
| :--- | :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input | Yes |
| `@Username` | `NVARCHAR(50)` | Input | Yes |
| `@Password` | `NVARCHAR(100)` | Input | Yes |
| `@Role` | `NVARCHAR(20)` | Input | Yes |
| `@ClearanceLevel` | `INT` | Input | No |
| `@StudentID` | `INT` | Input | No |
| `@InstructorID` | `INT` | Input | No |

**Result Set:**
- `NewUserID`

### 4.3 `dbo.usp_Admin_UpdateUser`

| Parameter | SQL Type | Direction | Required |
| :--- | :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input | Yes |
| `@UserID` | `INT` | Input | Yes |
| `@Role` | `NVARCHAR(20)` | Input | No |
| `@ClearanceLevel` | `INT` | Input | No |
| `@IsActive` | `BIT` | Input | No |

**Result Set:**
- `UserID`
- `Username`
- `Role`
- `ClearanceLevel`
- `IsActive`

### 4.4 `dbo.usp_Admin_ResetPassword`

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |
| `@UserID` | `INT` | Input |
| `@NewPassword` | `NVARCHAR(100)` | Input |

No result set is returned.

The target user's active sessions are invalidated after a successful password reset.

---

## 5. Role Request Workflow

### 5.1 `dbo.usp_SubmitRoleRequest`
**Purpose:** Allows eligible users to submit a role upgrade request.

**Allowed transitions:**
- `Student` → `TA`
- `TA` → `Instructor`

| Parameter | SQL Type | Direction | Required |
| :--- | :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input | Yes |
| `@RequestedRole` | `NVARCHAR(20)` | Input | Yes |
| `@Reason` | `NVARCHAR(500)` | Input | Yes |
| `@Comments` | `NVARCHAR(500)` | Input | No |

**Result Set:**
- `RequestID`
- `Status`

Initial status: `Pending`.

### 5.2 `dbo.usp_ListPendingRoleRequests`
**Purpose:** Retrieves pending requests for authorized administrators.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |

Requires `REVIEW_ROLE_REQUESTS`.

**Result Set:**
- `RequestID`
- `Username`
- `CurrentRole`
- `RequestedRole`
- `Reason`
- `Comments`
- `DateSubmitted`
- `Status`

### 5.3 `dbo.usp_DecideRoleRequest`
**Purpose:** Approves or rejects a pending role request.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@SessionToken` | `UNIQUEIDENTIFIER` | Input |
| `@RequestID` | `INT` | Input |
| `@Decision` | `NVARCHAR(10)` | Input |

**Allowed decisions:**
- `Approved`
- `Denied`

**Result Set:**
- `RequestID`
- `Status`
- `UserID`
- `RequestedRole`

**Important Business Rules:**
- Only authorized administrators can review requests.
- An administrator cannot review their own request.
- Approval updates the user's `Role`.
- Approval does not change `ClearanceLevel`.
- Rejection changes the request status without changing the user's role.
- A request must still be `Pending` when reviewed.

---

## 6. Supporting Procedures and Functions

### `dbo.usp_Audit`
Records security-related actions.

| Parameter | SQL Type | Direction |
| :--- | :--- | :--- |
| `@UserID` | `INT` | Input |
| `@Action` | `NVARCHAR(50)` | Input |
| `@ObjectName` | `NVARCHAR(128)` | Input |
| `@Decision` | `NVARCHAR(20)` | Input |
| `@Reason` | `NVARCHAR(200)` | Input, optional |

This procedure is used internally. The GUI must not call it directly.

### Supporting Functions
- `dbo.fn_SessionIdleMinutes`
- `dbo.fn_IsAssignedToCourse`
- `dbo.fn_RoleRank`
- `dbo.fn_VerifyPassword`
- `dbo.fn_HashPassword`
- `dbo.fn_IsStrongPassword`

These functions support authentication, password validation, session management, and role-related operations.

---

## 7. SQL Error Handling

The GUI should handle SQL errors by their error number.

| Error Number | Meaning | Recommended GUI Behavior |
| :--- | :--- | :--- |
| `50001` | Invalid username/password or disabled account | Show a generic invalid credentials message. |
| `50002` | Account temporarily locked | Inform the user that login is temporarily blocked. |
| `50003` | Invalid or expired session | Return the user to the Login screen. |
| `50004` | Permission denied | Show an access denied message. |
| `50005` | Invalid input or missing required data | Show a validation message. |
| `50006` | Invalid role request or duplicate pending request | Explain that the requested operation is not allowed. |
| `50007` | Request not found or already reviewed | Refresh the pending requests list. |
| `50008` | Username already exists | Ask the administrator to use another username. |
| `50009` | Password does not meet the strength policy | Display the password requirements. |
| `50010` | User cannot perform the requested self-management action | Display an appropriate restriction message. |

Other SQL errors should be logged securely and displayed as a generic application error. Do not expose database credentials or sensitive SQL details to users.

---

## 8. Role-Based GUI Behavior

The application supports these roles:

| Role | Main GUI Access |
| :--- | :--- |
| **Admin** | User management and role request review, in addition to permitted operations. |
| **Instructor** | Instructor-related academic operations. |
| **TA** | Teaching assistant operations and eligible role requests. |
| **Student** | Student operations and eligible role requests. |
| **Guest** | Public course information. |

The GUI may hide or disable unavailable features based on returned permissions, but the stored procedures must remain the final authorization enforcement layer.

---

## 9. ADO.NET Integration Requirements

- Use parameterized `SqlCommand` objects.
- Set `CommandType.StoredProcedure`.
- Use `SqlParameter` with the correct SQL types and sizes.
- Set output parameters using `ParameterDirection.Output`.
- For procedures returning multiple result sets, use `SqlDataReader.NextResult()`.
- Read output parameters after closing the reader.
- Use `using` blocks for SQL connections, commands, and readers.
- Do not store user passwords in plain text.
- Do not execute direct SQL statements against protected tables.
- Do not treat GUI-side role checks as a replacement for database authorization.

### Important Multiple Result Set Notes
`usp_Login` and `usp_GetSession` return two result sets:
1. The first contains user/session information.
2. The second contains permission codes.

The GUI must read both result sets.

---

## 10. Scope and Integration Ownership

This contract describes the existing Member 2 authentication, RBAC, and role request SQL interface.
Other team members should integrate their modules through the agreed stored procedure interface and should not modify authentication or RBAC procedures without coordination.

- **Source of truth:** The actual SQL procedure definitions in `02_procedures.sql` (`procedures.sql`) and the permissions configured in `03_roles_permissions.sql` (`roles_permissions.sql`).
- **Integration note:** Before Member 5 begins implementation, verify the exact execution permissions in `roles_permissions.sql`, as procedure execution rights are governed by the permissions script rather than procedure definitions alone.
