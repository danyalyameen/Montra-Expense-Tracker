-- A synced record is one small JSON object (a transaction, a budget...).
-- Cap it so nobody can store arbitrary large blobs at the project's cost.
alter table public.sync_records
  add constraint sync_records_data_size
  check (data is null or octet_length(data::text) <= 65536);
