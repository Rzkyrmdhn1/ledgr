/// Alamat project Supabase dan publishable key.
///
/// Publishable key (dulu "anon key") memang dirancang untuk ada di aplikasi
/// dan boleh terlihat publik: kunci ini hanya memberi akses yang diizinkan
/// Row Level Security, jadi setiap pengguna hanya bisa membaca datanya sendiri
/// (lihat `supabase/schema.sql`). Kunci rahasia (`service_role`/secret key)
/// TIDAK pernah disimpan di aplikasi.
///
/// Bisa diganti tanpa mengubah kode:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...
library;

const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://jfezjdkkammdmvhhvslf.supabase.co',
);

const String kSupabasePublishableKey = String.fromEnvironment(
  'SUPABASE_KEY',
  defaultValue: 'sb_publishable_QOKEWYo6usCN5Rx64GhBuA_NfCQ9_qk',
);
