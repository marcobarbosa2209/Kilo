-- Kilo: some row ids are derived from content (the primary profile, one
-- weight and one day row per profile and date), so two accounts produce the
-- same uuid. Key every synced table by (user_id, id) so they never collide;
-- RLS already limits each user to their own rows.
do $$
declare t text;
begin
  foreach t in array array['profiles','intakes','days','weights','cardio',
                           'routines','workouts','clips','progress_photos']
  loop
    execute format('alter table kilo.%I drop constraint %I', t, t || '_pkey');
    execute format('alter table kilo.%I add primary key (user_id, id)', t);
  end loop;
end $$;

-- The same goes for the one-row-per-day rule.
alter table kilo.days drop constraint days_profile_id_day_key;
alter table kilo.days add constraint days_user_profile_day_key unique (user_id, profile_id, day);
