-- Löschbezirk Verwaltung: Schema, Rechte, Dateispeicher
create extension if not exists pgcrypto;

-- Benutzer & Rollen ---------------------------------------------------------
create table public.app_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  rolle text not null default 'wartend' check (rolle in ('admin','schreiben','lesen','wartend')),
  created_at timestamptz not null default now()
);

create or replace function public.meine_rolle() returns text
language sql stable security definer set search_path = public as $$
  select rolle from public.app_users where user_id = auth.uid()
$$;
create or replace function public.darf_lesen() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.meine_rolle() in ('admin','schreiben','lesen'), false)
$$;
create or replace function public.darf_schreiben() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.meine_rolle() in ('admin','schreiben'), false)
$$;
create or replace function public.ist_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.meine_rolle() = 'admin', false)
$$;

-- Erstes Konto wird Admin, alle weiteren warten auf Freigabe
create or replace function public.neuer_benutzer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.app_users (user_id, email, rolle)
  values (new.id, new.email,
          case when exists (select 1 from public.app_users where rolle = 'admin') then 'wartend' else 'admin' end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.neuer_benutzer();

alter table public.app_users enable row level security;
create policy "eigener Eintrag oder Admin" on public.app_users for select to authenticated
  using (user_id = auth.uid() or public.ist_admin());
create policy "Admin ändert Rollen" on public.app_users for update to authenticated
  using (public.ist_admin()) with check (public.ist_admin());
create policy "Admin löscht" on public.app_users for delete to authenticated
  using (public.ist_admin() and user_id <> auth.uid());

-- Fachtabellen ---------------------------------------------------------------
create table public.members (
  id uuid primary key default gen_random_uuid(),
  vorname text not null, nachname text not null,
  rang text, abteilung text, funktionen text[] not null default '{}',
  eintritt date, nr text, tel text, mail text, lehrgaenge text, notiz text,
  aktiv boolean not null default true,
  geaendert timestamptz not null default now()
);
create table public.termine (
  id uuid primary key default gen_random_uuid(),
  datum date not null, zeit text, titel text not null, art text,
  verantw text, ort text, notiz text,
  geaendert timestamptz not null default now()
);
create table public.uebungen (
  id uuid primary key default gen_random_uuid(),
  datum date not null, zeit text, dauer numeric default 0,
  titel text not null, art text, leitung text, ort text,
  teilnehmer uuid[] not null default '{}', notiz text,
  plan_id uuid references public.termine(id) on delete set null,
  geaendert timestamptz not null default now()
);
create table public.einsaetze (
  id uuid primary key default gen_random_uuid(),
  nr text, datum date not null, alarm text, ende text,
  stichwort text not null, kat text, ort text, fahrzeuge text, leitung text,
  kraefte uuid[] not null default '{}', bericht text,
  geaendert timestamptz not null default now()
);
create table public.plan_dateien (
  id uuid primary key default gen_random_uuid(),
  jahr text not null, name text, titel text, pfad text not null,
  size bigint, type text,
  geaendert timestamptz not null default now()
);
create table public.dokumente (
  id uuid primary key default gen_random_uuid(),
  name text, pfad text not null, size bigint, type text,
  titel text, nummer text, kategorie text, stand text, beschreibung text,
  geaendert timestamptz not null default now()
);
create table public.settings (
  id int primary key default 1 check (id = 1),
  data jsonb not null default '{}'
);
insert into public.settings (id, data) values (1, '{}');

do $$
declare t text;
begin
  foreach t in array array['members','termine','uebungen','einsaetze','plan_dateien','dokumente'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "lesen" on public.%I for select to authenticated using (public.darf_lesen())', t);
    execute format('create policy "anlegen" on public.%I for insert to authenticated with check (public.darf_schreiben())', t);
    execute format('create policy "ändern" on public.%I for update to authenticated using (public.darf_schreiben()) with check (public.darf_schreiben())', t);
    execute format('create policy "löschen" on public.%I for delete to authenticated using (public.darf_schreiben())', t);
    execute format('alter publication supabase_realtime add table public.%I', t);
  end loop;
end $$;

alter table public.settings enable row level security;
create policy "lesen" on public.settings for select to authenticated using (public.darf_lesen());
create policy "Admin ändert" on public.settings for update to authenticated using (public.ist_admin()) with check (public.ist_admin());
alter publication supabase_realtime add table public.settings;

-- Dateispeicher (privat, 20 MB je Datei) ------------------------------------
insert into storage.buckets (id, name, public, file_size_limit)
values ('dateien', 'dateien', false, 20971520)
on conflict (id) do nothing;

create policy "dateien lesen" on storage.objects for select to authenticated
  using (bucket_id = 'dateien' and public.darf_lesen());
create policy "dateien hochladen" on storage.objects for insert to authenticated
  with check (bucket_id = 'dateien' and public.darf_schreiben());
create policy "dateien löschen" on storage.objects for delete to authenticated
  using (bucket_id = 'dateien' and public.darf_schreiben());

-- Hilfsfunktionen nicht öffentlich aufrufbar machen
revoke execute on function public.meine_rolle(), public.darf_lesen(), public.darf_schreiben(), public.ist_admin(), public.neuer_benutzer() from public, anon;
revoke execute on function public.neuer_benutzer() from authenticated;

-- Neue Supabase-Projekte geben Tabellen nicht mehr automatisch für die API frei
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.members, public.termine, public.uebungen,
  public.einsaetze, public.plan_dateien, public.dokumente to authenticated;
grant select, update on public.settings to authenticated;
grant select, update, delete on public.app_users to authenticated;
grant execute on function public.meine_rolle(), public.darf_lesen(), public.darf_schreiben(), public.ist_admin() to authenticated;

-- PDF-Anhang an Übungen
alter table public.uebungen add column if not exists anhang text, add column if not exists anhang_name text;

-- Events mit Einnahmen und Ausgaben
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  titel text not null, datum date not null, zeit text, ort text, verantw text,
  beschreibung text, notiz text, buchungen jsonb not null default '[]',
  geaendert timestamptz not null default now()
);
alter table public.events enable row level security;
create policy "lesen" on public.events for select to authenticated using (public.darf_lesen());
create policy "anlegen" on public.events for insert to authenticated with check (public.darf_schreiben());
create policy "ändern" on public.events for update to authenticated using (public.darf_schreiben()) with check (public.darf_schreiben());
create policy "löschen" on public.events for delete to authenticated using (public.darf_schreiben());
grant select, insert, update, delete on public.events to authenticated;
alter publication supabase_realtime add table public.events;

-- Dienstliste pro Event
alter table public.events add column if not exists dienste jsonb not null default '[]';

-- Lehrgänge
create table if not exists public.lehrgaenge (
  id uuid primary key default gen_random_uuid(),
  titel text not null, status text, von date not null, bis date, ort text, nr text,
  teilnehmer uuid[] not null default '{}', notiz text,
  geaendert timestamptz not null default now()
);
alter table public.lehrgaenge enable row level security;
drop policy if exists "lesen" on public.lehrgaenge;
drop policy if exists "anlegen" on public.lehrgaenge;
drop policy if exists "ändern" on public.lehrgaenge;
drop policy if exists "löschen" on public.lehrgaenge;
create policy "lesen" on public.lehrgaenge for select to authenticated using (public.darf_lesen());
create policy "anlegen" on public.lehrgaenge for insert to authenticated with check (public.darf_schreiben());
create policy "ändern" on public.lehrgaenge for update to authenticated using (public.darf_schreiben()) with check (public.darf_schreiben());
create policy "löschen" on public.lehrgaenge for delete to authenticated using (public.darf_schreiben());
grant select, insert, update, delete on public.lehrgaenge to authenticated;
do $$ begin
  alter publication supabase_realtime add table public.lehrgaenge;
exception when duplicate_object then null;
end $$;
