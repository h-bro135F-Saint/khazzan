"""Points the API at the local Supabase. These are its public default values."""
import os

os.environ.update(
    SUPABASE_URL="http://127.0.0.1:54321",
    SUPABASE_PUBLISHABLE_KEY="sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
    DATABASE_URL="postgresql://khazzan_api:local-only@127.0.0.1:54322/postgres",
)
