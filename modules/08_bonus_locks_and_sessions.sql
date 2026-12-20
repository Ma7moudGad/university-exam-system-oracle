-- Module 08: Bonus Features 11 & 12 (Table Locks & Blocking Sessions)
-- Run these blocks across 3 separate sessions in SQL Developer or SQL*Plus

-- SESSION 1 (user1): lock Students exclusively and update a row without committing
/*
CONNECT user1/user123@localhost:1521/XEPDB1;

LOCK TABLE exam_manager.Students IN EXCLUSIVE MODE;

UPDATE exam_manager.Students
SET academic_status = 'Active'
WHERE id = 1005;

-- Keep transaction open (no COMMIT or ROLLBACK yet) and switch to Session 2
*/


-- SESSION 2 (user2): insert into Register for the same student (will wait on FK check)
/*
CONNECT user2/user234@localhost:1521/XEPDB1;

INSERT INTO exam_manager.Register (id, student_id, course_id)
VALUES (99, 1005, 105);

-- Statement stays blocked until Session 1 finishes
*/


-- DBA MONITORING QUERY (exam_manager or SYS in a 3rd session)
-- Shows SID and SERIAL# for both the blocking session and the waiting session
/*
CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

SELECT
    b.sid       AS blocker_sid,
    b.serial#   AS blocker_serial,
    b.username  AS blocker_user,
    w.sid       AS waiter_sid,
    w.serial#   AS waiter_serial,
    w.username  AS waiter_user,
    l1.type     AS lock_type
FROM v$lock l1
JOIN v$lock l2
  ON l1.id1 = l2.id1
 AND l1.id2 = l2.id2
JOIN v$session b
  ON l1.sid = b.sid
JOIN v$session w
  ON l2.sid = w.sid
WHERE l1.block = 1
  AND l2.request > 0;
*/


-- RESOLUTION: commit in Session 1, then Session 2 finishes automatically
/*
-- In Session 1 (user1):
COMMIT;

-- In Session 2 (user2): row inserts immediately; rollback to keep seed data clean for re-runs:
ROLLBACK;
*/