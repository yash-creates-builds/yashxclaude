// Become's own database (Supabase project "Become"). This key is meant to be public: on its own it can only
// knock on the door. What gets through is decided in supabase/migrations.
export const DB_URL = globalThis.process?.env?.BECOME_DB_URL || 'https://stdoaevsmhshpeszbigr.supabase.co';
export const DB_KEY = 'sb_publishable_J4tixulbhcclHyTvntkYVw_el4hteaP';
