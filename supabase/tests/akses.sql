-- Tes hak akses. Jalankan seluruh file sebagai satu perintah dengan role postgres.
-- Selalu berakhir dengan error supaya semua yang dibuatnya dibatalkan:
-- `LULUS: …` kalau semua benar, `GAGAL: …` atau error lain kalau tidak.
do $$
declare
  -- Urutannya mengikuti foreign key. `?` berarti kolomnya boleh kosong. `user_id` dan `deleted_at`
  -- ada di semua tabel, jadi ditambahkan di bawah. `<job>` dan `<project>` diganti per pengguna.
  v_daftar constant jsonb := $j$[
    {"nama": "projects", "kunci": ["id"],
     "kolom": {"id": "uuid", "name": "text", "position": "integer"},
     "contoh": {"id": "<project>", "name": "Nail", "position": 0}},
    {"nama": "workflows", "kunci": ["id"],
     "kolom": {"id": "text", "name": "text", "purpose": "text", "position": "integer", "stages": "jsonb"},
     "contoh": {"id": "fitur", "name": "Fitur", "purpose": "Tes", "position": 0, "stages": []}},
    {"nama": "jobs", "kunci": ["id"],
     "kolom": {"id": "uuid", "project_id": "uuid?", "title": "text", "request": "text",
               "workflow_name": "text", "phase": "text", "stages": "jsonb", "tickets": "jsonb",
               "tickets_version": "text", "created_at": "timestamp with time zone"},
     "contoh": {"id": "<job>", "project_id": "<project>", "title": "Tes", "request": "Tes",
                "workflow_name": "Fitur", "phase": "running", "stages": [], "tickets": [],
                "tickets_version": "v1", "created_at": "2026-12-27T00:00:00.000Z"}},
    {"nama": "messages", "kunci": ["job_id", "id"],
     "kolom": {"job_id": "uuid", "id": "uuid", "stage_id": "text", "position": "integer",
               "from_owner": "boolean", "text": "text"},
     "contoh": {"job_id": "<job>", "id": "00000000-0000-4000-8000-000000000001", "stage_id": "s1",
                "position": 0, "from_owner": true, "text": "Halo"}},
    {"nama": "questions", "kunci": ["job_id", "stage_id"],
     "kolom": {"job_id": "uuid", "stage_id": "text", "items": "jsonb"},
     "contoh": {"job_id": "<job>", "stage_id": "s1", "items": [{"text": "Apa?", "options": ["Ya"]}]}},
    {"nama": "documents", "kunci": ["job_id", "stage_id", "kind"],
     "kolom": {"job_id": "uuid", "stage_id": "text", "kind": "text", "text": "text", "version": "text"},
     "contoh": {"job_id": "<job>", "stage_id": "s1", "kind": "final", "text": "Isi", "version": "v1"}},
    {"nama": "comments", "kunci": ["job_id", "id"],
     "kolom": {"job_id": "uuid", "id": "uuid", "kind": "text", "stage_id": "text?", "ticket_id": "text?",
               "section": "text", "position": "integer", "text": "text", "resolved": "boolean"},
     "contoh": {"job_id": "<job>", "id": "00000000-0000-4000-8000-000000000001", "kind": "document",
                "stage_id": "s1", "ticket_id": null, "section": "Tujuan", "position": 0,
                "text": "Tes", "resolved": false}},
    {"nama": "runs", "kunci": ["job_id", "id"],
     "kolom": {"job_id": "uuid", "id": "uuid", "stage_id": "text", "stage_name": "text",
               "ticket_id": "text?", "agent": "text", "started_at": "timestamp with time zone",
               "ended_at": "timestamp with time zone?", "outcome": "text?"},
     "contoh": {"job_id": "<job>", "id": "00000000-0000-4000-8000-000000000001", "stage_id": "s1",
                "stage_name": "Spec", "ticket_id": null, "agent": "claude",
                "started_at": "2026-12-27T00:00:00.000Z", "ended_at": null, "outcome": null}},
    {"nama": "attention", "kunci": ["id"],
     "kolom": {"id": "text", "job_id": "uuid", "stage_id": "text?", "ticket_id": "text?",
               "title": "text", "detail": "text"},
     "contoh": {"id": "<job>:s1", "job_id": "<job>", "stage_id": "s1", "ticket_id": null,
                "title": "Tes", "detail": "Tes"}}
  ]$j$;

  v_asal constant text := current_user;
  v_a constant uuid := gen_random_uuid();
  v_b constant uuid := gen_random_uuid();
  v_job_a constant text := gen_random_uuid();
  v_job_b constant text := gen_random_uuid();
  v_project_a constant text := gen_random_uuid();
  v_project_b constant text := gen_random_uuid();
  v_klaim_a constant text := jsonb_build_object('sub', v_a, 'role', 'authenticated');
  v_klaim_b constant text := jsonb_build_object('sub', v_b, 'role', 'authenticated');
  v_klaim_tanpa_sub constant text := '{"role": "authenticated"}';
  v_klaim_anon constant text := '{"role": "anon"}';

  v_tabel jsonb;
  v_nama text;
  v_role text;
  v_hak text;
  v_harapan jsonb;
  v_terlihat jsonb;
  v_isi_a jsonb;
  v_isi_b jsonb;
  v_kolom text;
  v_sisip text;
  v_sisip_pemilik text;
  v_upsert text;
  v_langkah record;
  v_baris bigint;
  v_hasil text;
  v_jumlah int := 0;
begin
  -- Tanpa search_path, nama di definisi constraint selalu lengkap dengan skemanya.
  perform set_config('search_path', '', true);

  -- Bagian 1: katalog.

  select jsonb_object_agg(d.value ->> 'nama', true) into v_harapan
    from jsonb_array_elements(v_daftar) as d;
  select jsonb_object_agg(c.relname, true) into v_terlihat
    from pg_class as c
    where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f');
  if v_terlihat is distinct from v_harapan then
    raise exception 'GAGAL: daftar tabel di public, harapan %, terlihat %', v_harapan, v_terlihat;
  end if;
  v_jumlah := v_jumlah + 1;

  for v_tabel in select d.value from jsonb_array_elements(v_daftar) as d loop
    v_nama := v_tabel ->> 'nama';

    v_harapan := (v_tabel -> 'kolom') || '{"user_id": "uuid", "deleted_at": "timestamp with time zone?"}';
    select jsonb_object_agg(a.attname,
                            format_type(a.atttypid, a.atttypmod) || case when a.attnotnull then '' else '?' end)
      into v_terlihat
      from pg_attribute as a
      where a.attrelid = format('public.%I', v_nama)::regclass and a.attnum > 0 and not a.attisdropped;
    if v_terlihat is distinct from v_harapan then
      raise exception 'GAGAL: kolom, tabel %, harapan %, terlihat %', v_nama, v_harapan, v_terlihat;
    end if;
    v_jumlah := v_jumlah + 1;

    v_harapan := jsonb_build_object(
      (select format('PRIMARY KEY (user_id, %s)', string_agg(k.value, ', ' order by k.ordinality))
         from jsonb_array_elements_text(v_tabel -> 'kunci') with ordinality as k), true,
      'FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE', true);
    if v_nama = 'jobs' then
      v_harapan := v_harapan
        || '{"FOREIGN KEY (user_id, project_id) REFERENCES public.projects(user_id, id)": true}';
    elsif v_tabel -> 'kolom' ? 'job_id' then
      v_harapan := v_harapan
        || '{"FOREIGN KEY (user_id, job_id) REFERENCES public.jobs(user_id, id) ON DELETE CASCADE": true}';
    end if;
    select jsonb_object_agg(pg_get_constraintdef(c.oid), true) into v_terlihat
      from pg_constraint as c
      where c.conrelid = format('public.%I', v_nama)::regclass and c.contype in ('p', 'f');
    if v_terlihat is distinct from v_harapan then
      raise exception 'GAGAL: kunci, tabel %, harapan %, terlihat %', v_nama, v_harapan, v_terlihat;
    end if;
    v_jumlah := v_jumlah + 1;

    if not (select c.relrowsecurity from pg_class as c where c.oid = format('public.%I', v_nama)::regclass) then
      raise exception 'GAGAL: RLS, tabel %, terlihat mati', v_nama;
    end if;
    v_jumlah := v_jumlah + 1;

    foreach v_role in array array['anon', 'public', 'authenticated'] loop
      foreach v_hak in array array['select', 'insert', 'update', 'delete', 'truncate', 'references',
                                   'trigger', 'maintain'] loop
        if has_table_privilege(v_role, format('public.%I', v_nama), v_hak)
           is distinct from (v_role = 'authenticated' and v_hak in ('select', 'insert', 'update')) then
          raise exception 'GAGAL: hak % untuk %, tabel %, terlihat %', v_hak, v_role, v_nama,
            has_table_privilege(v_role, format('public.%I', v_nama), v_hak);
        end if;
        v_jumlah := v_jumlah + 1;
      end loop;
    end loop;

    select jsonb_agg(jsonb_build_array(p.cmd, p.roles) order by p.cmd) into v_terlihat
      from pg_policies as p
      where p.schemaname = 'public' and p.tablename = v_nama;
    v_harapan := '[["INSERT", ["authenticated"]], ["SELECT", ["authenticated"]], ["UPDATE", ["authenticated"]]]';
    if v_terlihat is distinct from v_harapan then
      raise exception 'GAGAL: policy, tabel %, harapan %, terlihat %', v_nama, v_harapan, v_terlihat;
    end if;
    v_jumlah := v_jumlah + 1;
  end loop;

  -- Bagian 2: perilaku. Baris tabel sebelumnya dibiarkan, karena dirujuk tabel sesudahnya.

  insert into auth.users (id, email) values
    (v_a, v_a || '@example.invalid'),
    (v_b, v_b || '@example.invalid');

  for v_tabel in select d.value from jsonb_array_elements(v_daftar) as d loop
    v_nama := v_tabel ->> 'nama';
    v_isi_a := replace(replace(v_tabel ->> 'contoh', '<job>', v_job_a), '<project>', v_project_a);
    v_isi_b := replace(replace(v_tabel ->> 'contoh', '<job>', v_job_b), '<project>', v_project_b);

    select string_agg(quote_ident(k.key), ', ') into v_kolom
      from jsonb_object_keys(v_tabel -> 'contoh') as k (key);
    v_sisip := format(
      'insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)',
      v_nama, v_kolom);
    v_sisip_pemilik := format(
      'insert into public.%1$I (user_id, %2$s) select $2, %2$s from jsonb_populate_record(null::public.%1$I, $1)',
      v_nama, v_kolom);
    -- Bentuk yang dikirim PostgREST untuk `on_conflict` dan `merge-duplicates`.
    select format(
        'insert into public.%1$I (%2$s, deleted_at) select %2$s, deleted_at '
        'from jsonb_populate_record(null::public.%1$I, $1) '
        'on conflict (user_id, %3$s) do update set %4$s, deleted_at = excluded.deleted_at',
        v_nama, v_kolom,
        (select string_agg(quote_ident(u.value), ', ')
           from jsonb_array_elements_text(v_tabel -> 'kunci') as u),
        string_agg(format('%1$I = excluded.%1$I', k.key), ', '))
      into v_upsert
      from jsonb_object_keys(v_tabel -> 'contoh') as k (key);

    -- Harapan berupa jumlah baris atau kode error. Di perintahnya, $1 isi baris, $2 A, dan $3 B.
    for v_langkah in
      select * from (values
        (1, 'A menambah tanpa user_id', 'authenticated', v_klaim_a, v_sisip, v_isi_a, '1'),
        (2, 'baris baru menjadi milik A', v_asal, v_klaim_a,
            'select 1 from public.%I where user_id = $2', v_isi_a, '1'),
        (3, 'B menambah tanpa user_id', 'authenticated', v_klaim_b, v_sisip, v_isi_b, '1'),
        (4, 'A melihat hanya miliknya', 'authenticated', v_klaim_a, 'select 1 from public.%I', v_isi_a, '1'),
        (5, 'B melihat milik A', 'authenticated', v_klaim_b,
            'select 1 from public.%I where user_id = $2', v_isi_b, '0'),
        (6, 'B mengubah milik A', 'authenticated', v_klaim_b,
            'update public.%I set deleted_at = now() where user_id = $2', v_isi_b, '0'),
        (7, 'B menambah dengan user_id A', 'authenticated', v_klaim_b, v_sisip_pemilik, v_isi_b, '42501'),
        (8, 'B memberikan barisnya ke A', 'authenticated', v_klaim_b,
            'update public.%I set user_id = $2 where user_id = $3', v_isi_b, '42501'),
        (9, 'A menghapus', 'authenticated', v_klaim_a,
            'delete from public.%I where user_id = $2', v_isi_a, '42501'),
        (10, 'anon membaca', 'anon', v_klaim_anon, 'select 1 from public.%I', v_isi_a, '42501'),
        (11, 'anon menambah', 'anon', v_klaim_anon, v_sisip, v_isi_a, '42501'),
        (12, 'tanpa sub membaca', 'authenticated', v_klaim_tanpa_sub, 'select 1 from public.%I', v_isi_a, '0'),
        (13, 'tanpa sub menambah', 'authenticated', v_klaim_tanpa_sub, v_sisip, v_isi_a, '42501'),
        (14, 'tanpa sub menambah dengan user_id A', 'authenticated', v_klaim_tanpa_sub,
            v_sisip_pemilik, v_isi_a, '42501'),
        (15, 'A menandai terhapus', 'authenticated', v_klaim_a,
            'update public.%I set deleted_at = now() where user_id = $2 and deleted_at is null', v_isi_a, '1'),
        (16, 'A mengirim ulang baris terhapus', 'authenticated', v_klaim_a,
            v_upsert, v_isi_a || '{"deleted_at": null}', '1'),
        (17, 'baris terhapus aktif lagi', v_asal, v_klaim_a,
            'select 1 from public.%I where user_id = $2 and deleted_at is null', v_isi_a, '1'),
        -- Isi A dikirim oleh B: pekerjaan atau project-nya tidak ada di akun B.
        (18, 'B merujuk milik A', 'authenticated', v_klaim_b, v_sisip, v_isi_a,
            case when v_nama = 'jobs' or v_tabel -> 'kolom' ? 'job_id' then '23503' end),
        (19, 'kind di luar daftar', 'authenticated', v_klaim_a, v_sisip, v_isi_a || '{"kind": "lain"}',
            case when v_tabel -> 'kolom' ? 'kind' then '23514' end)
      ) as l (urutan, nama, peran, klaim, perintah, isi, harapan)
      where l.harapan is not null
      order by l.urutan
    loop
      perform set_config('request.jwt.claims', v_langkah.klaim, true);
      perform set_config('role', v_langkah.peran, true);
      begin
        execute replace(v_langkah.perintah, '%I', quote_ident(v_nama)) using v_langkah.isi, v_a, v_b;
        get diagnostics v_baris = row_count;
        v_hasil := v_baris;
      exception
        -- Hanya jenis yang diharapkan. Kodenya tetap dicocokkan di bawah; error lain menghentikan tes.
        when insufficient_privilege or foreign_key_violation or check_violation then
          v_hasil := sqlstate;
      end;
      -- Kembali ke role awal, bukan `reset role`, karena sambungannya bisa memakai role login lain.
      perform set_config('role', v_asal, true);
      if v_hasil is distinct from v_langkah.harapan then
        raise exception 'GAGAL: %, tabel %, harapan %, terlihat %',
          v_langkah.nama, v_nama, v_langkah.harapan, v_hasil;
      end if;
      v_jumlah := v_jumlah + 1;
    end loop;
  end loop;

  raise exception 'LULUS: % pemeriksaan', v_jumlah;
end
$$;
