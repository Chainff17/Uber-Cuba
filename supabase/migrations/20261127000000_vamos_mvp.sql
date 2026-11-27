-- Vamos Cuba MVP. Apply to a dedicated Supabase project, not an existing production database.
create table public.vamos_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('rider', 'driver')),
  display_name text not null check (char_length(display_name) between 2 and 80),
  phone text not null check (char_length(phone) between 6 and 30),
  created_at timestamptz not null default now()
);
create table public.vamos_trips (
  id uuid primary key default gen_random_uuid(),
  rider_id uuid not null references public.vamos_profiles(id),
  driver_id uuid references public.vamos_profiles(id),
  origin text not null check (char_length(origin) between 3 and 200),
  destination text not null check (char_length(destination) between 3 and 200),
  ride_type text not null check (ride_type in ('clasico', 'confort', 'colectivo')),
  status text not null default 'requested' check (status in ('requested','accepted','in_progress','completed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((status in ('accepted','in_progress','completed') and driver_id is not null) or status in ('requested','cancelled'))
);
create unique index vamos_one_active_rider on public.vamos_trips (rider_id) where status in ('requested','accepted','in_progress');
create unique index vamos_one_active_driver on public.vamos_trips (driver_id) where status in ('accepted','in_progress');
create index vamos_trips_pending on public.vamos_trips (created_at desc) where status = 'requested';

alter table public.vamos_profiles enable row level security;
alter table public.vamos_trips enable row level security;
create policy "Users can see their own Vamos profile" on public.vamos_profiles for select to authenticated using (id = auth.uid());
create policy "Participants and drivers see relevant trips" on public.vamos_trips for select to authenticated using (
  rider_id = auth.uid() or driver_id = auth.uid() or
  (status = 'requested' and exists (select 1 from public.vamos_profiles p where p.id = auth.uid() and p.role = 'driver'))
);
-- No client write policies: all writes go through the checked functions below.
revoke all on public.vamos_profiles, public.vamos_trips from anon, authenticated;
grant select on public.vamos_profiles, public.vamos_trips to authenticated;

create function public.vamos_on_signup() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.vamos_profiles (id, role, display_name, phone) values (new.id,
    case when new.raw_user_meta_data->>'vamos_role' = 'driver' then 'driver' else 'rider' end,
    trim(coalesce(new.raw_user_meta_data->>'vamos_name', '')), trim(coalesce(new.raw_user_meta_data->>'vamos_phone', '')));
  return new;
end;
$$;
create trigger vamos_auth_signup after insert on auth.users for each row execute function public.vamos_on_signup();

create function public.vamos_create_trip(p_origin text, p_destination text, p_ride_type text)
returns public.vamos_trips language plpgsql security definer set search_path = '' as $$
declare result public.vamos_trips;
begin
  if auth.uid() is null or not exists (select 1 from public.vamos_profiles where id = auth.uid() and role = 'rider') then
    raise exception 'Solo una cuenta de pasajero puede solicitar viajes';
  end if;
  if p_origin is null or p_destination is null or char_length(trim(p_origin)) not between 3 and 200 or char_length(trim(p_destination)) not between 3 and 200 then
    raise exception 'Escribe direcciones de entre 3 y 200 caracteres';
  end if;
  if p_ride_type is null or p_ride_type not in ('clasico','confort','colectivo') then raise exception 'Tipo de viaje inválido'; end if;
  insert into public.vamos_trips (rider_id, origin, destination, ride_type)
    values (auth.uid(), trim(p_origin), trim(p_destination), p_ride_type) returning * into result;
  return result;
exception when unique_violation then raise exception 'Ya tienes un viaje activo';
end;
$$;

create function public.vamos_accept_trip(p_trip_id uuid)
returns public.vamos_trips language plpgsql security definer set search_path = '' as $$
declare result public.vamos_trips;
begin
  if auth.uid() is null or not exists (select 1 from public.vamos_profiles where id = auth.uid() and role = 'driver') then
    raise exception 'Solo una cuenta de conductor puede aceptar viajes';
  end if;
  update public.vamos_trips set driver_id = auth.uid(), status = 'accepted', updated_at = now()
    where id = p_trip_id and status = 'requested' and rider_id <> auth.uid() returning * into result;
  if not found then raise exception 'Esta solicitud ya no está disponible'; end if;
  return result;
exception when unique_violation then raise exception 'Ya tienes un viaje activo';
end;
$$;

create function public.vamos_transition_trip(p_trip_id uuid, p_status text)
returns public.vamos_trips language plpgsql security definer set search_path = '' as $$
declare trip public.vamos_trips; result public.vamos_trips;
begin
  if auth.uid() is null then raise exception 'Inicia sesión'; end if;
  select * into trip from public.vamos_trips where id = p_trip_id for update;
  if not found then raise exception 'Viaje no encontrado'; end if;
  if (
    (p_status = 'cancelled' and trip.status in ('requested','accepted') and (trip.rider_id = auth.uid() or trip.driver_id = auth.uid())) or
    (p_status = 'in_progress' and trip.status = 'accepted' and trip.driver_id = auth.uid()) or
    (p_status = 'completed' and trip.status = 'in_progress' and trip.driver_id = auth.uid())
  ) is not true then raise exception 'No puedes realizar esta acción en el estado actual'; end if;
  update public.vamos_trips set status = p_status, updated_at = now() where id = p_trip_id returning * into result;
  return result;
end;
$$;
revoke all on function public.vamos_on_signup() from public, anon, authenticated;
revoke all on function public.vamos_create_trip(text,text,text), public.vamos_accept_trip(uuid), public.vamos_transition_trip(uuid,text) from public, anon;
grant execute on function public.vamos_create_trip(text,text,text), public.vamos_accept_trip(uuid), public.vamos_transition_trip(uuid,text) to authenticated;

-- Contact details are only shared with the other participant after a match.
create function public.vamos_trip_contact(p_trip_id uuid)
returns table (display_name text, phone text) language sql stable security definer set search_path = '' as $$
  select p.display_name, p.phone from public.vamos_trips t
  join public.vamos_profiles p on p.id = case when t.rider_id = auth.uid() then t.driver_id else t.rider_id end
  where t.id = p_trip_id and auth.uid() is not null and t.status in ('accepted','in_progress')
    and (t.rider_id = auth.uid() or t.driver_id = auth.uid());
$$;
revoke all on function public.vamos_trip_contact(uuid) from public, anon;
grant execute on function public.vamos_trip_contact(uuid) to authenticated;
