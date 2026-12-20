-- Module 06: Warnings and Suspension (Feature 4 + Feature 9)
-- Owner: Marwan Alaa SSadek mohamed
--- i tried to type the comments by myself ----
CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;

-- FEeature 4: Automated Warning Issuance
-- A student gets a warning when he failed in 2 or more DIFFERENT courses.

CREATE OR REPLACE PROCEDURE issue_warnings AS
    v_reason  Warnings.warning_reason%TYPE;
    v_exists  NUMBER;
    v_issued  NUMBER := 0;
BEGIN
    -- Find every student who failed in 2 or more DIFFERENT courses
    -- The inner query takes distinct (student, course) pairs first, so if a
    -- student failed course 101 twice (re-registered) the pair appears only
    -- once and he counts as ONE failed course, not two. COUNT(*) on the raw
    -- rows would give a wrong number hereee
    -- After that we group by student and keep only the ones with 2 or more
    -- courses (HAVING). LISTAGG puts the failed course ids in one texxt.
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
 
        -- The reason text includes the failed course ids, so it describes the
        -- exact condition. Same student + same failed courses = same text.
        -- If he fails a new course later, the text changes and a new warning
        -- is allowed.
        v_reason := 'Failed ' || rec.failed_count || ' distinct courses (IDs: '
                    || rec.course_list || ')';

        -- Duplicate guard: before inserting, count the warnings this student
        -- already has with the same reason. If it is 0 we insert, otherwise
        -- we skip, so running the procedure again adds nothing.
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

--feature 9: Student Suspension Based on Warnings
-- A student with 3 or more warnings Become 'Ssuspended'.

CREATE OR REPLACE PROCEDURE suspend_students AS
    v_suspended NUMBER := 0;
BEGIN
    -- Find students with 3 or more warnings. Students who are already
    -- 'Suspended' are filtered out at the WHERE cond, so running the procedure
    -- again doesnot log the same student ttwice.
    -- rec.academic_status is the OLDd status, we read it here before the update.
    FOR rec IN (
        SELECT s.id, s.academic_status, COUNT(w.id) AS warning_count
        FROM Students s
        JOIN Warnings w ON w.student_id = s.id
        WHERE s.academic_status <> 'Suspended'
        GROUP BY s.id, s.academic_status
        HAVING COUNT(w.id) >= 3
    ) LOOP

        -- Change the status of the student
        UPDATE Students
        SET    academic_status = 'Suspended'
        WHERE  id = rec.id;

        -- Log the change directly here, no trigger (team decision).
        -- old_data = status before the change, new_data = status after it.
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


-- TEST CASES (based on seed data from module 02)
-- ((studenT 1002): failed 101 and 102 ,,,,,,,, single warning only      
-- (student 1003)): failed 101 twice only ,,,,, no neew warnings 
-- (student 1004) :  3 warrnings in seed ,,,,,,, suspended  :(
-- (studentt 1003)))): 2 warnings in seed  ,,,,,, must not be suspended

--  Feature 4 
EXEC issue_warnings;

-- Test F4 positive: student 1002 has exactly one 1 automatic warning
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

-- Test F4 duplicate guard: student 1002 must still have one warninggg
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

-- Feature 9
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

-- the resultss
SELECT student_id, warning_reason, warning_date FROM Warnings ORDER BY student_id, id;
SELECT id, name, academic_status FROM Students ORDER BY id;
SELECT table_name, operation, old_data, new_data, timestamp FROM AuditTrail;
