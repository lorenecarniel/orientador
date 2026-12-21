-- Migration 037: separar acesso ao plano da aprovação da vitrine pública.
-- O pagamento ativo libera os recursos contratados do painel.
-- A aprovação administrativa continua controlando somente a publicação do perfil no site.
-- Mantém a exigência de onboarding concluído e validação da assinatura mais recente.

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

comment on function public.has_active_professional_plan(text)
is 'Valida onboarding concluído e assinatura ativa do plano; não exige aprovação da vitrine pública.';
