-- Salinan pekerjaan dari Mac. SQLite di Mac tetap sumbernya, dan barisnya
-- tidak pernah dihapus lewat API: penghapusan ditandai di `deleted_at` supaya HP ikut mengetahuinya.

create table public.projects (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id uuid not null,
  name text not null,
  position int not null,
  deleted_at timestamptz,
  primary key (user_id, id)
);

create table public.workflows (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  name text not null,
  purpose text not null,
  position int not null,
  stages jsonb not null,
  deleted_at timestamptz,
  primary key (user_id, id)
);

create table public.jobs (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id uuid not null,
  project_id uuid,
  title text not null,
  request text not null,
  workflow_name text not null,
  phase text not null,
  stages jsonb not null,
  tickets jsonb not null,
  tickets_version text not null,
  created_at timestamptz not null,
  deleted_at timestamptz,
  primary key (user_id, id),
  -- `user_id` ikut dirujuk, supaya pekerjaan tidak bisa menunjuk project milik akun lain.
  foreign key (user_id, project_id) references public.projects (user_id, id)
);

create table public.messages (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  job_id uuid not null,
  id uuid not null,
  stage_id text not null,
  position int not null,
  from_owner bool not null,
  text text not null,
  deleted_at timestamptz,
  primary key (user_id, job_id, id),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

create table public.questions (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  job_id uuid not null,
  stage_id text not null,
  items jsonb not null,
  deleted_at timestamptz,
  primary key (user_id, job_id, stage_id),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

create table public.documents (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  job_id uuid not null,
  stage_id text not null,
  kind text not null check (kind in ('final', 'draft')),
  text text not null,
  version text not null,
  deleted_at timestamptz,
  primary key (user_id, job_id, stage_id, kind),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

create table public.comments (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  job_id uuid not null,
  id uuid not null,
  kind text not null check (kind in ('document', 'ticket')),
  stage_id text,
  ticket_id text,
  section text not null,
  position int not null,
  text text not null,
  resolved bool not null,
  deleted_at timestamptz,
  primary key (user_id, job_id, id),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

create table public.runs (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  job_id uuid not null,
  id uuid not null,
  stage_id text not null,
  stage_name text not null,
  ticket_id text,
  agent text not null,
  started_at timestamptz not null,
  ended_at timestamptz,
  outcome text,
  deleted_at timestamptz,
  primary key (user_id, job_id, id),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

create table public.attention (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  job_id uuid not null,
  stage_id text,
  ticket_id text,
  title text not null,
  detail text not null,
  deleted_at timestamptz,
  primary key (user_id, id),
  foreign key (user_id, job_id) references public.jobs (user_id, id) on delete cascade
);

-- Foreign key lain sudah tercakup oleh awal kunci utamanya.
create index jobs_user_id_project_id_idx on public.jobs (user_id, project_id);
create index attention_user_id_job_id_idx on public.attention (user_id, job_id);

alter table public.projects enable row level security;
alter table public.workflows enable row level security;
alter table public.jobs enable row level security;
alter table public.messages enable row level security;
alter table public.questions enable row level security;
alter table public.documents enable row level security;
alter table public.comments enable row level security;
alter table public.runs enable row level security;
alter table public.attention enable row level security;

-- Supabase bisa memberi hak bawaan ke tabel baru, jadi semuanya dicabut dulu.
revoke all on table
  public.projects,
  public.workflows,
  public.jobs,
  public.messages,
  public.questions,
  public.documents,
  public.comments,
  public.runs,
  public.attention
from public, anon, authenticated;

-- Tanpa `delete`.
grant select, insert, update on table
  public.projects,
  public.workflows,
  public.jobs,
  public.messages,
  public.questions,
  public.documents,
  public.comments,
  public.runs,
  public.attention
to authenticated;

-- `(select auth.uid())` dihitung sekali per perintah, bukan sekali per baris.
create policy "Pemilik membaca" on public.projects for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.projects for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.projects for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.workflows for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.workflows for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.workflows for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.jobs for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.jobs for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.jobs for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.messages for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.messages for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.messages for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.questions for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.questions for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.questions for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.documents for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.documents for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.documents for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.comments for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.comments for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.comments for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.runs for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.runs for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.runs for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Pemilik membaca" on public.attention for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Pemilik menambah" on public.attention for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Pemilik mengubah" on public.attention for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
