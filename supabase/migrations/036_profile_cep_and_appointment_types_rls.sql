-- Migration 036: CEP no perfil e acesso por proprietário aos tipos de consulta.
-- Agenda e tipos de consulta fazem parte da organização básica do profissional.
-- A política garante isolamento por profissional sem depender do plano contratado.

alter table if exists public.professional_profiles
  add column if not exists postal_code text;

alter table public.appointment_types enable row level security;

drop policy if exists "plan access: appointment types" on public.appointment_types;
drop policy if exists "professionals manage own appointment types" on public.appointment_types;

create policy "professionals manage own appointment types"
on public.appointment_types
for all
to authenticated
using (professional_id = auth.uid())
with check (professional_id = auth.uid());

comment on column public.professional_profiles.postal_code
is 'CEP do endereço profissional, armazenado somente com dígitos.';

-- A disponibilidade também faz parte da agenda disponível em todos os planos.
alter table public.professional_availability enable row level security;

drop policy if exists "plan access: professional availability" on public.professional_availability;
drop policy if exists "professionals manage own availability" on public.professional_availability;

create policy "professionals manage own availability"
on public.professional_availability
for all
to authenticated
using (professional_id = auth.uid())
with check (professional_id = auth.uid());
