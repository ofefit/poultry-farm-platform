# Poultry Farm Platform

Phase 1: daily operations (temperature, feed, water, mortality, eggs, medicines).
Works in a laptop browser and a phone browser.

## Files

- `index.html`: the application (single page).
- `config.js`: Supabase address and publishable key.
- `manifest.json`: lets phones add the app to the home screen.
- `sql/farm_phase1_schema.sql`: database setup. Already run in the Supabase project.

## Setting up a user

Accounts are created by the administrator, not by sign-up.

1. In Supabase, go to **Authentication → Users → Add user** and create the login with an email and password.
2. Go to **SQL Editor** and link the login to a role, replacing the email:

```sql
insert into profiles (id, full_name, role)
select id, 'Full Name', 'handler'   -- or: admin, director, manager, accountant, auditor
from auth.users where email = 'person@example.com';
```

## Hosting on GitHub Pages

1. In this repository, go to **Settings → Pages**.
2. Under **Build and deployment**, choose **Deploy from a branch**, branch `main`, folder `/ (root)`.
3. Save. The app will be at `https://ofefit.github.io/poultry-farm-platform/`.

## Security notes

- Only the publishable key is in this repository. It is safe to be public.
- Data access is controlled by row-level security rules in the database, not by the web page.
- Rows are never deleted through the app.
