-- OrientaDor | Controle de acesso por aprovação e plano ativo
-- Regras restritivas: complementam as políticas de propriedade já existentes.

create or replace function public.has_active_professional_plan(required_plan text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    auth.uid() is not null
    and required_plan in ('basic','complete')
    and exists (
      select 1
      from public.professional_profiles p
      where p.id = (select auth.uid())
        and p.approval_status = 'approved'
        and p.onboarding_step = 'completed'
    )
    and exists (
      select 1
      from public.professional_subscriptions s
      where s.professional_id = (select auth.uid())
        and s.status = 'active'
        and s.payment_enabled = true
        and (s.starts_at is null or s.starts_at <= now())
        and (s.ends_at is null or s.ends_at > now())
        and (
          required_plan = 'basic'
          or s.plan_key = 'complete'
        )
        and s.id = (
          select s2.id
          from public.professional_subscriptions s2
          where s2.professional_id = (select auth.uid())
          order by s2.created_at desc
          limit 1
        )
    );
$$;

revoke all on function public.has_active_professional_plan(text) from public, anon;
grant execute on function public.has_active_professional_plan(text) to authenticated;

-- Recursos disponíveis nos dois planos: agenda, pacientes e prontuários.
drop policy if exists "plan access: appointment types" on public.appointment_types;
create policy "plan access: appointment types" on public.appointment_types
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: availability" on public.professional_availability;
create policy "plan access: availability" on public.professional_availability
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: calendar blocks" on public.professional_calendar_blocks;
create policy "plan access: calendar blocks" on public.professional_calendar_blocks
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: appointments" on public.appointments;
create policy "plan access: appointments" on public.appointments
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: patients" on public.patients;
create policy "plan access: patients" on public.patients
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: consultation records" on public.consultation_records;
create policy "plan access: consultation records" on public.consultation_records
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: consultation attachments" on public.consultation_attachments;
create policy "plan access: consultation attachments" on public.consultation_attachments
as restrictive for all to authenticated
using (public.has_active_professional_plan('basic'))
with check (public.has_active_professional_plan('basic'));

drop policy if exists "plan access: consultation attachment files" on storage.objects;
create policy "plan access: consultation attachment files" on storage.objects
as restrictive for all to authenticated
using (
  bucket_id <> 'consultation-attachments'
  or (
    (storage.foldername(name))[1] = (select auth.uid())::text
    and public.has_active_professional_plan('basic')
  )
)
with check (
  bucket_id <> 'consultation-attachments'
  or (
    (storage.foldername(name))[1] = (select auth.uid())::text
    and public.has_active_professional_plan('basic')
  )
);

-- Recursos exclusivos do plano Completo: chatbot, fluxos, canais e conversas.
drop policy if exists "plan access: chatbots" on public.chatbots;
create policy "plan access: chatbots" on public.chatbots
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));

drop policy if exists "plan access: chatbot flows" on public.chatbot_flows;
create policy "plan access: chatbot flows" on public.chatbot_flows
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));

drop policy if exists "plan access: chatbot channels" on public.chatbot_channels;
create policy "plan access: chatbot channels" on public.chatbot_channels
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));

drop policy if exists "plan access: chatbot conversations" on public.chatbot_conversations;
create policy "plan access: chatbot conversations" on public.chatbot_conversations
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));

drop policy if exists "plan access: chatbot messages" on public.chatbot_messages;
create policy "plan access: chatbot messages" on public.chatbot_messages
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));

-- Pré-consultas inteligentes também são exclusivas do plano Completo.
drop policy if exists "plan access: pre-consultations" on public.pre_consultations;
create policy "plan access: pre-consultations" on public.pre_consultations
as restrictive for all to authenticated
using (public.has_active_professional_plan('complete'))
with check (public.has_active_professional_plan('complete'));
