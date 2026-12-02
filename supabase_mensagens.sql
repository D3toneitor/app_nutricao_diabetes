-- supabase_mensagens.sql
-- Rode DEPOIS do supabase_convites_dieta.sql. Pode rodar mais de uma vez.
-- Cole tudo em: Supabase > SQL Editor > New query > Run.

-- 1) "Quem e a minha nutricionista?" (para o paciente)
create or replace function public.minha_nutricionista()
returns uuid
language sql stable security definer set search_path = ''
as $$
  select nutricionista_id from public.perfil where id = auth.uid();
$$;
revoke all on function public.minha_nutricionista() from public, anon;
grant execute on function public.minha_nutricionista() to authenticated;

-- O paciente enxerga o perfil (nome) da SUA nutricionista, e de mais ninguem
drop policy if exists "paciente ve sua nutricionista" on public.perfil;
create policy "paciente ve sua nutricionista" on public.perfil
  for select to authenticated using (id = public.minha_nutricionista());

-- 2) Mensagens entre a nutricionista e os pacientes dela
create table if not exists public.mensagem (
  id         bigint generated always as identity primary key,
  de_id      uuid not null default auth.uid() references public.perfil(id) on delete cascade,
  para_id    uuid not null references public.perfil(id) on delete cascade,
  texto      text not null check (char_length(texto) between 1 and 2000),
  criado_em  timestamptz not null default now(),
  lida_em    timestamptz
);
create index if not exists mensagem_conversa_idx on public.mensagem (de_id, para_id, criado_em);
create index if not exists mensagem_destino_idx  on public.mensagem (para_id, lida_em);

alter table public.mensagem enable row level security;
revoke all on public.mensagem from anon, authenticated;
grant select on public.mensagem to authenticated;
grant insert (para_id, texto) on public.mensagem to authenticated;  -- remetente e data sao automaticos
grant update (lida_em) on public.mensagem to authenticated;         -- so marcar como lida

-- Le: so quem enviou ou quem recebeu
drop policy if exists "ver minhas mensagens" on public.mensagem;
create policy "ver minhas mensagens" on public.mensagem
  for select to authenticated
  using (de_id = auth.uid() or para_id = auth.uid());

-- Envia: como si mesmo, e SO entre nutricionista e paciente dela
drop policy if exists "enviar mensagem" on public.mensagem;
create policy "enviar mensagem" on public.mensagem
  for insert to authenticated
  with check (
    de_id = auth.uid()
    and (public.sou_nutricionista_de(para_id) or para_id = public.minha_nutricionista())
  );

-- Marca como lida: so quem recebeu
drop policy if exists "marcar como lida" on public.mensagem;
create policy "marcar como lida" on public.mensagem
  for update to authenticated
  using (para_id = auth.uid())
  with check (para_id = auth.uid());

notify pgrst, 'reload schema';
