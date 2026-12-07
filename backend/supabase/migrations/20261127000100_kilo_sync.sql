-- Kilo: optional backup + sync (docs/06-data-model.md, section 2b).
-- The phone is the source of truth; every row carries id/updated_at/
-- deleted_at; last write wins on updated_at.
create schema if not exists kilo;
grant usage on schema kilo to authenticated;

create table kilo.profiles (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade,
  name text not null, data jsonb not null,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);

create table kilo.meal_slots (
  id text not null, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  name text not null, sort int not null, share_pct numeric, carbs_g numeric, protein_g numeric, fat_g numeric,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz,
  primary key (user_id, profile_id, id));

create table kilo.intakes (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  day date not null, meal_slot_id text not null, amount numeric not null, unit text not null,
  food jsonb not null,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);

create table kilo.custom_foods (
  id text not null, user_id uuid not null references auth.users on delete cascade,
  data jsonb not null, photo_path text,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz,
  primary key (user_id, id));
create table kilo.saved_meals (like kilo.custom_foods including all);
create table kilo.recipes (like kilo.custom_foods including all);
alter table kilo.saved_meals add foreign key (user_id) references auth.users on delete cascade;
alter table kilo.recipes add foreign key (user_id) references auth.users on delete cascade;

create table kilo.days (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  day date not null, calorie_goal numeric, water_ml int, note text,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz,
  unique (profile_id, day));
create table kilo.weights (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  day date not null, weight_kg numeric not null,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);
create table kilo.cardio (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  day date not null, activity_code text not null, duration_min numeric not null, distance_km numeric, kcal numeric,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);

create table kilo.custom_exercises (
  id text not null, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  name text not null, body_part text, equipment text, main_muscle text, notes text, photo_path text,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz,
  primary key (user_id, id));
create table kilo.routines (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  name text not null, sort int not null, exercises jsonb not null default '[]',
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);
-- A workout with its exercises and sets as one document: sets are edited
-- together during a session, and last write wins per workout.
create table kilo.workouts (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  routine_id uuid, name text not null, started_at timestamptz not null, finished_at timestamptz,
  exercises jsonb not null default '[]',
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);
create table kilo.clips (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade,
  set_id text not null, workout_id uuid, exercise_id text,
  duration_ms int not null, bytes int not null, height int not null, storage_path text,
  recorded_at timestamptz not null,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);
create table kilo.progress_photos (
  id uuid primary key, user_id uuid not null references auth.users on delete cascade, profile_id uuid not null,
  taken_on date not null, weight_kg numeric, storage_path text,
  created_at timestamptz not null, updated_at timestamptz not null, deleted_at timestamptz);

-- Row-level security: a user reads and writes only their own rows; a pull
-- index on (user_id, updated_at) for every table.
do $$
declare t text;
begin
  foreach t in array array['profiles','meal_slots','intakes','custom_foods','saved_meals','recipes',
    'days','weights','cardio','custom_exercises','routines','workouts','clips','progress_photos'] loop
    execute format('alter table kilo.%I enable row level security', t);
    execute format('create policy own_rows on kilo.%I for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))', t);
    execute format('create index on kilo.%I (user_id, updated_at)', t);
    execute format('grant select, insert, update, delete on kilo.%I to authenticated', t);
  end loop;
end $$;

-- Private buckets; the first path segment is the user's id.
insert into storage.buckets (id, name, public) values ('clips', 'clips', false) on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('photos', 'photos', false) on conflict (id) do nothing;
create policy "own clips and photos" on storage.objects for all to authenticated
  using (bucket_id in ('clips','photos') and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id in ('clips','photos') and (storage.foldername(name))[1] = (select auth.uid())::text);
