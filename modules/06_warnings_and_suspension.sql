-- =====================================================================
-- Module 06: Warnings and Suspension (Feature 4 + Feature 9)
-- Owner: Marwan Alaa
-- Run as exam_manager, after modules 01 and 02
-- =====================================================================

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;


-- =====================================================================
-- FEATURE 4: Automated Warning Issuance
-- A student gets a warning when he failed in 2 or more DIFFERENT courses.
-- =====================================================================
CREATE OR REPLACE PROCEDURE issue_warnings AS
    v_reason  Warnings.warning_reason%TYPE;
    v_exists  NUMBER;
    v_issued  NUMBER := 0;
BEGIN
    -- The inner query takes DISTINCT (student, course) pairs first.
    -- So if a student failed course 101 twice (re-registered), the pair
    -- appears only once and he counts as ONE failed course, not two.
    -- Then we group by student and keep only the ones with 2+ courses.
    -- LISTAGG builds the list of failed course ids to use in the reason.
    FOR rec IN (
        SELECT student_id,
               COUNT(*) AS failed_count,
               LISTAGG(course_id, ', ') WITHIN GROUP (ORDER BY course_id) AS course_list
        FROM (
            SELECT DISTINCT r.student_id, r.course_id
            FROM Register r
            JOIN ExamResults er ON er.registration_id = r.id
            WHERE er.status = 'Fail'
        )
        GROUP BY student_id
        HAVING COUNT(*) >= 2
    ) LOOP

        -- The reason text contains the failed course ids, so it describes
        -- the exact condition. Same student + same failed courses = same text.
        v_reason := 'Failed ' || rec.failed_count || ' distinct courses (IDs: '
                    || rec.course_list || ')';

        -- Duplicate guard: look for an existing warning with the same
        -- student and the same reason before inserting a new one.
        SELECT COUNT(*)
        INTO   v_exists
        FROM   Warnings
        WHERE  student_id = rec.student_id
        AND    warning_reason = v_reason;

        IF v_exists = 0 THEN
            INSERT INTO Warnings (student_id, warning_reason, warning_date)
            VALUES (rec.student_id, v_reason, SYSDATE);
            v_issued := v_issued + 1;
            DBMS_OUTPUT.PUT_LINE('Warning issued to student ' || rec.student_id
                                 || ': ' || v_reason);
        ELSE
            DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id
                                 || ' already has this warning, skipped.');
        END IF;
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Total new warnings issued: ' || v_issued);
END issue_warnings;
/


-- =====================================================================
-- FEATURE 9: Student Suspension Based on Warnings
-- A student with 3 or more warnings becomes 'Suspended'.
-- The change is logged directly in AuditTrail inside this procedure
-- (no trigger, as decided by the team).
-- =====================================================================
CREATE OR REPLACE PROCEDURE suspend_students AS
    v_suspended NUMBER := 0;
BEGIN
    -- Students already 'Suspended' are filtered out in the WHERE clause,
    -- so running the procedure again does not log them a second time.
    -- rec.academic_status holds the OLD status, read before the update.
    FOR rec IN (
        SELECT s.id, s.academic_status, COUNT(w.id) AS warning_count
        FROM Students s
        JOIN Warnings w ON w.student_id = s.id
        WHERE s.academic_status <> 'Suspended'
        GROUP BY s.id, s.academic_status
        HAVING COUNT(w.id) >= 3
    ) LOOP

        UPDATE Students
        SET    academic_status = 'Suspended'
        WHERE  id = rec.id;

        -- old_data = status before, new_data = status after
        INSERT INTO AuditTrail (table_name, operation, old_data, new_data, timestamp)
        VALUES ('Students', 'UPDATE',
                'student_id=' || rec.id || ', academic_status=' || rec.academic_status,
                'student_id=' || rec.id || ', academic_status=Suspended',
                SYSTIMESTAMP);

        v_suspended := v_suspended + 1;
        DBMS_OUTPUT.PUT_LINE('Student ' || rec.id || ' suspended ('
                             || rec.warning_count || ' warnings).');
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Total students suspended: ' || v_suspended);
END suspend_students;
/


-- =====================================================================
-- TEST CASES (based on seed data from module 02)
-- Student 1002: failed 101 and 102        -> must get 1 warning
-- Student 1003: failed 101 twice only     -> must get NO new warning
-- Student 1004: 3 warnings in seed        -> must be suspended
-- Student 1003: 2 warnings in seed        -> must NOT be suspended
-- =====================================================================

-- Run Feature 4 the first time
EXEC issue_warnings;

-- Test F4 positive: student 1002 has exactly one automatic warning
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM Warnings
    WHERE student_id = 1002 AND warning_reason LIKE 'Failed%distinct courses%';

    IF v_count = 1 THEN
        DBMS_OUTPUT.PUT_LINE('F4 positive test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F4 positive test: FAIL (count = ' || v_count || ')');
    END IF;
END;
/

-- Test F4 negative: student 1003 failed only one distinct course (101 twice)
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM Warnings
    WHERE student_id = 1003 AND warning_reason LIKE 'Failed%distinct courses%';

    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('F4 one-distinct-course test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F4 one-distinct-course test: FAIL (count = ' || v_count || ')');
    END IF;
END;
/

-- Test F4 duplicate guard: run again, student 1002 must still have one warning
EXEC issue_warnings;

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM Warnings
    WHERE student_id = 1002 AND warning_reason LIKE 'Failed%distinct courses%';

    IF v_count = 1 THEN
        DBMS_OUTPUT.PUT_LINE('F4 duplicate guard test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F4 duplicate guard test: FAIL (count = ' || v_count || ')');
    END IF;
END;
/

-- Run Feature 9
EXEC suspend_students;

-- Test F9 positive: student 1004 is suspended and logged in AuditTrail
DECLARE
    v_status NUMBER;
    v_log    NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_status
    FROM Students WHERE id = 1004 AND academic_status = 'Suspended';

    SELECT COUNT(*) INTO v_log
    FROM AuditTrail
    WHERE table_name = 'Students' AND operation = 'UPDATE'
    AND old_data LIKE 'student_id=1004%';

    IF v_status = 1 AND v_log = 1 THEN
        DBMS_OUTPUT.PUT_LINE('F9 positive test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F9 positive test: FAIL');
    END IF;
END;
/

-- Test F9 negative: student 1003 has only 2 warnings and stays Active
DECLARE
    v_status Students.academic_status%TYPE;
BEGIN
    SELECT academic_status INTO v_status FROM Students WHERE id = 1003;

    IF v_status = 'Active' THEN
        DBMS_OUTPUT.PUT_LINE('F9 two-warnings test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F9 two-warnings test: FAIL (status = ' || v_status || ')');
    END IF;
END;
/

-- Test F9 re-run: student 1004 must not be logged a second time
EXEC suspend_students;

DECLARE
    v_log NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_log
    FROM AuditTrail
    WHERE table_name = 'Students' AND operation = 'UPDATE'
    AND old_data LIKE 'student_id=1004%';

    IF v_log = 1 THEN
        DBMS_OUTPUT.PUT_LINE('F9 re-run test: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('F9 re-run test: FAIL (log rows = ' || v_log || ')');
    END IF;
END;
/

-- Quick look at the results
SELECT student_id, warning_reason, warning_date FROM Warnings ORDER BY student_id, id;
SELECT id, name, academic_status FROM Students ORDER BY id;
SELECT table_name, operation, old_data, new_data, timestamp FROM AuditTrail;
