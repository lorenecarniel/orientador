-- OrientaDor | Revisão editorial e publicação versionada de perfis profissionais
-- O profissional pode acessar o painel após o pagamento. A listagem pública usa somente
-- o snapshot aprovado, preservando a versão publicada enquanto novas alterações aguardam revisão.

alter table public.professional_profiles
  add column if not exists profile_review_status text not null default 'draft',
  add column if not exists profile_submitted_at timestamptz,
  add column if not exists profile_review_note text;

alter table public.professional_profiles
  drop constraint if exists professional_profiles_profile_review_status_check;
alter table public.professional_profiles
  add constraint professional_profiles_profile_review_status_check
  check (profile_review_status in ('draft','pending','changes_requested','approved'));

update public.professional_profiles
set profile_review_status = case when is_public then 'approved' else 'draft' end
where profile_review_status = 'draft';

create table if not exists public.professional_profile_publications (
  professional_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  professional_type text not null,
  specialty text not null,
  city text,
  address text,
  location_url text,
  registration_number text,
  public_bio text,
  education text,
  experience text,
  public_email text,
  website_url text,
  instagram_url text,
  linkedin_url text,
  avatar_url text,
  accepted_insurances text[] not null default '{}',
  published_at timestamptz not null default now()
);

-- Mantém os profissionais que já estavam publicados antes desta migração.
insert into public.professional_profile_publications (
  professional_id, full_name, professional_type, specialty, city, address,
  location_url, registration_number, public_bio, education, experience,
  public_email, website_url, instagram_url, linkedin_url, avatar_url,
  accepted_insurances, published_at
)
select id, full_name, coalesce(professional_type,'Profissional da saúde'),
  coalesce(specialty,'Atuação profissional'), city, address, location_url,
  registration_number, public_bio, education, experience, public_email,
  website_url, instagram_url, linkedin_url, avatar_url,
  coalesce(accepted_insurances,'{}'::text[]), now()
from public.professional_profiles
where is_public=true
on conflict (professional_id) do nothing;

alter table public.professional_profile_publications enable row level security;
drop policy if exists "Public can read published professional profiles" on public.professional_profile_publications;
create policy "Public can read published professional profiles"
  on public.professional_profile_publications for select to anon, authenticated using (true);
grant select on public.professional_profile_publications to anon, authenticated;
revoke insert, update, delete on public.professional_profile_publications from anon, authenticated;

create or replace view public.professional_public_profiles
with (security_barrier = true, security_invoker = true) as
select professional_id as id, full_name, professional_type, specialty, city, address,
       location_url, registration_number, public_bio, education, experience,
       public_email, website_url, instagram_url, linkedin_url, avatar_url,
       accepted_insurances
from public.professional_profile_publications;

grant select on public.professional_public_profiles to anon, authenticated;

create or replace function public.admin_list_professional_profiles()
returns table (
  id uuid, full_name text, email text, professional_type text, specialty text,
  phone text, city text, address text, location_url text, registration_number text,
  public_bio text, education text, experience text, public_email text,
  website_url text, instagram_url text, linkedin_url text, avatar_url text,
  accepted_insurances text[], is_public boolean, approval_status text,
  onboarding_step text, profile_review_status text, profile_submitted_at timestamptz,
  profile_review_note text, created_at timestamptz
)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_platform_role('admin') then
    raise exception 'Acesso restrito a administradores.';
  end if;
  return query
  select p.id, coalesce(nullif(trim(p.full_name),''), nullif(trim(u.raw_user_meta_data->>'full_name'),''), 'Cadastro sem nome'),
    u.email::text, p.professional_type, p.specialty, p.phone, p.city, p.address, p.location_url,
    p.registration_number, p.public_bio, p.education, p.experience, p.public_email, p.website_url,
    p.instagram_url, p.linkedin_url, p.avatar_url, p.accepted_insurances, p.is_public,
    p.approval_status, p.onboarding_step, p.profile_review_status, p.profile_submitted_at,
    p.profile_review_note, coalesce(p.created_at,u.created_at)
  from public.professional_profiles p join auth.users u on u.id=p.id
  order by case p.profile_review_status when 'pending' then 0 when 'changes_requested' then 1 else 2 end,
    coalesce(p.profile_submitted_at,p.created_at,u.created_at) desc;
end;
$$;
revoke all on function public.admin_list_professional_profiles() from public, anon;
grant execute on function public.admin_list_professional_profiles() to authenticated;

create or replace function public.admin_review_professional_profile(
  target_professional_id uuid,
  decision text,
  rejection_note text default null
)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  p public.professional_profiles%rowtype;
  latest_payment record;
begin
  if auth.uid() is null or not public.has_platform_role('admin') then
    raise exception 'Acesso restrito a administradores.';
  end if;
  if decision not in ('approve','request_changes') then
    raise exception 'Decisão inválida.';
  end if;
  select * into p from public.professional_profiles where id=target_professional_id for update;
  if not found then raise exception 'Profissional não encontrado.'; end if;
  if nullif(trim(p.full_name),'') is null or nullif(trim(p.professional_type),'') is null
     or nullif(trim(p.specialty),'') is null then
    raise exception 'O perfil precisa ter nome, profissão e especialidade preenchidos.';
  end if;
  select s.payment_status, s.payment_id into latest_payment
  from public.professional_subscriptions s where s.professional_id=target_professional_id
  order by s.created_at desc limit 1;
  if latest_payment.payment_status is distinct from 'approved'
     or nullif(trim(latest_payment.payment_id),'') is null then
    raise exception 'A revisão exige pagamento confirmado pelo Mercado Pago.';
  end if;

  if decision='approve' then
    insert into public.professional_profile_publications (
      professional_id, full_name, professional_type, specialty, city, address,
      location_url, registration_number, public_bio, education, experience,
      public_email, website_url, instagram_url, linkedin_url, avatar_url,
      accepted_insurances, published_at
    ) values (
      p.id, p.full_name, p.professional_type, p.specialty, p.city, p.address,
      p.location_url, p.registration_number, p.public_bio, p.education, p.experience,
      p.public_email, p.website_url, p.instagram_url, p.linkedin_url, p.avatar_url,
      coalesce(p.accepted_insurances,'{}'::text[]), now()
    )
    on conflict (professional_id) do update set
      full_name=excluded.full_name, professional_type=excluded.professional_type,
      specialty=excluded.specialty, city=excluded.city, address=excluded.address,
      location_url=excluded.location_url, registration_number=excluded.registration_number,
      public_bio=excluded.public_bio, education=excluded.education, experience=excluded.experience,
      public_email=excluded.public_email, website_url=excluded.website_url,
      instagram_url=excluded.instagram_url, linkedin_url=excluded.linkedin_url,
      avatar_url=excluded.avatar_url, accepted_insurances=excluded.accepted_insurances,
      published_at=now();

    update public.professional_profiles set
      profile_review_status='approved', profile_review_note=null,
      approval_status='approved', is_public=true,
      reviewed_at=now(), reviewed_by=auth.uid()
    where id=target_professional_id;
  else
    if nullif(trim(rejection_note),'') is null then
      raise exception 'Informe o que precisa ser ajustado no perfil.';
    end if;
    update public.professional_profiles set
      profile_review_status='changes_requested',
      profile_review_note=trim(rejection_note),
      is_public=exists(select 1 from public.professional_profile_publications pub where pub.professional_id=target_professional_id),
      reviewed_at=now(), reviewed_by=auth.uid()
    where id=target_professional_id;
  end if;
end;
$$;
revoke all on function public.admin_review_professional_profile(uuid,text,text) from public, anon;
grant execute on function public.admin_review_professional_profile(uuid,text,text) to authenticated;

comment on table public.professional_profile_publications is
  'Snapshot público aprovado. Alterações em professional_profiles não são publicadas até aprovação administrativa.';

-- Impede que o próprio profissional marque a conta como aprovada ou publique
-- diretamente o perfil. O envio para análise (pending) continua permitido.
create or replace function public.guard_professional_profile_review_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() = old.id and not public.has_platform_role('admin') then
    new.approval_status := old.approval_status;
    new.is_public := old.is_public;
    new.reviewed_at := old.reviewed_at;
    new.reviewed_by := old.reviewed_by;
    new.profile_review_note := old.profile_review_note;
    if new.profile_review_status = 'approved' then
      new.profile_review_status := old.profile_review_status;
    end if;
    if new.profile_review_status not in ('draft','pending','changes_requested') then
      new.profile_review_status := old.profile_review_status;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists guard_professional_profile_review_fields on public.professional_profiles;
create trigger guard_professional_profile_review_fields
before update on public.professional_profiles
for each row execute function public.guard_professional_profile_review_fields();
