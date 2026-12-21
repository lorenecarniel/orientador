-- OrientaDor | Migration 038
-- Libera os recursos contratados assim que o pagamento estiver ativo,
-- sem exigir que o profissional conclua o perfil/onboarding primeiro.
-- A aprovação administrativa continua controlando somente a publicação da vitrine.
-- O isolamento por profissional permanece nas políticas próprias de cada tabela.

create or replace function public.has_active_professional_plan(required_plan text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and required_plan in ('basic','complete')
    and exists (
      select 1
      from public.professional_subscriptions s
      where s.professional_id = (select auth.uid())
        and s.status = 'active'
        and s.payment_enabled = true
        and s.payment_status = 'approved'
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
is 'Valida a assinatura mais recente, ativa, paga e compatível com o plano; não exige conclusão do perfil nem aprovação da vitrine pública.';
