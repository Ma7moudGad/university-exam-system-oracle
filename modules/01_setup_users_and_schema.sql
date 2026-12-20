-- =====================================================================
-- PART A: Run as SYS (SYSDBA on XEPDB1)
-- =====================================================================

-- 1. Create the authorized role for Feature 10B (Grade Updates)
CREATE ROLE GRADE_AUTH_ROLE;

-- 2. Create Manager User (owns the single shared schema)
CREATE USER exam_manager IDENTIFIED BY manager123
DEFAULT TABLESPACE users
QUOTA UNLIMITED ON users;

-- 3. Grant Manager privileges
GRANT CREATE SESSION TO exam_manager WITH ADMIN OPTION;
GRANT CREATE USER TO exam_manager;
GRANT CREATE TABLE, CREATE ANY TABLE, CREATE ANY INDEX TO exam_manager WITH ADMIN OPTION;
GRANT CREATE TRIGGER, CREATE PROCEDURE, CREATE SEQUENCE TO exam_manager;
GRANT ADMINISTER DATABASE TRIGGER TO exam_manager;
GRANT UNLIMITED TABLESPACE TO exam_manager WITH ADMIN OPTION;
GRANT GRADE_AUTH_ROLE TO exam_manager WITH ADMIN OPTION;

-- Needed for Bonus 12 monitoring views and F10B role verification
GRANT SELECT ON sys.v_$session TO exam_manager;
GRANT SELECT ON sys.v_$lock TO exam_manager;
GRANT SELECT ON sys.dba_role_privs TO exam_manager;


-- =====================================================================
-- PART B: Run as exam_manager
-- =====================================================================

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

-- 1. Create DBUserCreationLog BEFORE the DDL trigger
CREATE TABLE DBUserCreationLog (
    username      VARCHAR2(100),
    created_by    VARCHAR2(100),
    creation_date TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- 2. Create AFTER CREATE ON DATABASE trigger
CREATE OR REPLACE TRIGGER trg_log_user_creation
AFTER CREATE ON DATABASE
BEGIN
    IF ora_dict_obj_type = 'USER' THEN
        INSERT INTO exam_manager.DBUserCreationLog (username, created_by, creation_date)
        VALUES (ora_dict_obj_name, ora_login_user, SYSTIMESTAMP);
    END IF;
END;
/

-- 3. Create User 1 and User 2 (fires trg_log_user_creation automatically)
CREATE USER user1 IDENTIFIED BY user123 DEFAULT TABLESPACE users;
CREATE USER user2 IDENTIFIED BY user234 DEFAULT TABLESPACE users;

GRANT UNLIMITED TABLESPACE TO user1;
GRANT UNLIMITED TABLESPACE TO user2;

-- 4. Create Professors first so Courses can reference it
CREATE TABLE Professors (
    id         NUMBER PRIMARY KEY,
    name       VARCHAR2(100) NOT NULL,
    department VARCHAR2(100) NOT NULL
);

-- 5. Grant User 1 & User 2 required privileges
GRANT CREATE SESSION TO user1;
GRANT CREATE ANY TABLE TO user1;
GRANT CREATE ANY INDEX TO user1;
GRANT REFERENCES ON exam_manager.Professors TO user1;

GRANT CREATE SESSION TO user2;


-- =====================================================================
-- PART C: Run as user1
-- =====================================================================

CONNECT user1/user123@localhost:1521/XEPDB1;

CREATE TABLE exam_manager.Students (
    id              NUMBER PRIMARY KEY,
    name            VARCHAR2(100) NOT NULL,
    academic_status VARCHAR2(20)  DEFAULT 'Active' NOT NULL,
    total_credits   NUMBER        DEFAULT 0 NOT NULL,
    CONSTRAINT chk_student_status CHECK (academic_status IN ('Active', 'Suspended', 'Graduated'))
);

CREATE TABLE exam_manager.Courses (
    id                     NUMBER PRIMARY KEY,
    name                   VARCHAR2(100) NOT NULL,
    professor_id           NUMBER        NOT NULL,
    credit_hours           NUMBER(2)     NOT NULL,
    prerequisite_course_id NUMBER,
    CONSTRAINT fk_courses_prof   FOREIGN KEY (professor_id)           REFERENCES exam_manager.Professors(id),
    CONSTRAINT fk_courses_prereq FOREIGN KEY (prerequisite_course_id) REFERENCES exam_manager.Courses(id),
    CONSTRAINT chk_credit_hours  CHECK (credit_hours > 0)
);


-- =====================================================================
-- PART D: Run as exam_manager
-- =====================================================================

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

-- Revoke temporary privileges from user1
REVOKE CREATE ANY TABLE, CREATE ANY INDEX FROM user1;


CREATE TABLE Register (
    id         NUMBER PRIMARY KEY,
    student_id NUMBER NOT NULL,
    course_id  NUMBER NOT NULL,
    CONSTRAINT fk_reg_student FOREIGN KEY (student_id) REFERENCES Students(id),
    CONSTRAINT fk_reg_course  FOREIGN KEY (course_id)  REFERENCES Courses(id)
);

CREATE TABLE Exams (
    id        NUMBER PRIMARY KEY,
    course_id NUMBER       NOT NULL,
    exam_date DATE         NOT NULL,
    exam_type VARCHAR2(30) NOT NULL,
    CONSTRAINT fk_exams_course FOREIGN KEY (course_id) REFERENCES Courses(id)
);

CREATE TABLE ExamResults (
    id              NUMBER PRIMARY KEY,
    registration_id NUMBER       NOT NULL,
    exam_score      NUMBER(5, 2) NOT NULL,
    grade           VARCHAR2(2),
    status          VARCHAR2(10),
    CONSTRAINT fk_res_reg    FOREIGN KEY (registration_id) REFERENCES Register(id),
    CONSTRAINT chk_res_score CHECK (exam_score BETWEEN 0 AND 100),
    CONSTRAINT chk_res_grade CHECK (grade IN ('A', 'B', 'C', 'D', 'F')),
    CONSTRAINT chk_res_stat  CHECK (status IN ('Pass', 'Fail'))
);

CREATE TABLE AuditTrail (
    id         NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    table_name VARCHAR2(50)  NOT NULL,
    operation  VARCHAR2(20)  NOT NULL,
    old_data   VARCHAR2(500),
    new_data   VARCHAR2(500),
    timestamp  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE Warnings (
    id             NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    student_id     NUMBER        NOT NULL,
    warning_reason VARCHAR2(255) NOT NULL,
    warning_date   DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT fk_warn_student FOREIGN KEY (student_id) REFERENCES Students(id)
);

-- Privileges for User 2 (Feature 1 inserts + Bonus 11 Session 2)
GRANT SELECT, INSERT ON Students TO user2;
GRANT SELECT, INSERT ON Register TO user2;
GRANT SELECT ON Courses TO user2;

-- Privileges for User 1 (Bonus 11 Session 1: LOCK & UPDATE Students)
GRANT SELECT, UPDATE ON Students TO user1;
GRANT SELECT ON Courses TO user1;

-- Quick verification for Feature 1
SELECT * FROM DBUserCreationLog;
SELECT table_name FROM user_tables ORDER BY table_name;


