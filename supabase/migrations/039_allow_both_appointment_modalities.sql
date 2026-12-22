-- Permite que um tipo de consulta aceite atendimento presencial e online.
-- O agendamento individual continua registrando uma modalidade específica.
alter table public.appointment_types
  drop constraint if exists appointment_types_modality_check;

alter table public.appointment_types
  add constraint appointment_types_modality_check
  check (modality in ('presencial', 'online', 'ambos'));
