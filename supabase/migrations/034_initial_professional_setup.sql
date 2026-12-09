-- OrientaDor | Assistente de configuração inicial pós-aprovação
-- Registra se o profissional já concluiu ou dispensou o assistente inicial.
alter table public.professional_profiles
  add column if not exists initial_setup_completed boolean not null default false;

comment on column public.professional_profiles.initial_setup_completed is
  'Indica se o profissional concluiu ou dispensou o assistente de configuração inicial do painel.';
