-- 2026-12-04: coded student identity.
-- Students now sign in with their student ID number, and only a keyed hash of
-- it (login_code, made with the STUDENT_ID_KEY secret) is stored. New students
-- have no display_name at all. Additive and backward compatible: rows created
-- by the old typed-name sign-in keep their display_name and get no login_code.
--
-- Optional, NOT run here: to remove the typed names left over from earlier
-- pilots, run   update students set display_name = null;
-- (The dashboard no longer reads display_name either way.)

alter table students add column if not exists login_code text unique;
alter table students alter column display_name drop not null;
