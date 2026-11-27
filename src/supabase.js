import { createClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY;
// Do not silently connect to a placeholder or a privileged key.
export const supabase = url && key && !url.includes('YOUR_PROJECT') && !key.includes('YOUR_PUBLISHABLE')
  ? createClient(url, key)
  : null;
