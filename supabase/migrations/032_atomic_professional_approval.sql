-- OrientaDor | Aprovação administrativa atômica após pagamento confirmado
create or replace function public.admin_approve_professional(target_professional_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  latest_subscription_id uuid;
begin
  if auth.uid() is null or not public.has_platform_role('admin') then
    raise exception 'Acesso restrito a administradores.';
  end if;

  perform 1
  from public.professional_profiles
  where id = target_professional_id
  for update;

  if not found then
    raise exception 'Profissional não encontrado.';
  end if;

  select s.id
    into latest_subscription_id
  from public.professional_subscriptions s
  where s.professional_id = target_professional_id
  order by s.created_at desc
  limit 1
  for update;

  if latest_subscription_id is null then
    raise exception 'O profissional não possui uma assinatura.';
  end if;

  if not exists (
    select 1
    from public.professional_subscriptions s
    where s.id = latest_subscription_id
      and s.payment_status = 'approved'
      and nullif(trim(s.payment_id), '') is not null
  ) then
    raise exception 'A aprovação exige pagamento confirmado pelo Mercado Pago.';
  end if;

  update public.professional_profiles
  set approval_status = 'approved',
      is_public = true,
      onboarding_step = 'completed',
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = target_professional_id;

  update public.professional_subscriptions
  set status = 'active',
      payment_enabled = true,
      starts_at = coalesce(starts_at, now()),
      updated_at = now()
  where id = latest_subscription_id;
end;
$$;

revoke all on function public.admin_approve_professional(uuid) from public, anon;
grant execute on function public.admin_approve_professional(uuid) to authenticated;
