# SS Aquatic

Premium fish shop website for SS Aquatic, connected to Supabase.

## Website
Upload the supplied `index.html` to the repository root. It is a single-page static site and uses the Supabase project API URL and publishable key in the browser. No service-role key is included.

## Deploy
This repository is ready to import into Vercel as a static site:
- Framework preset: Other
- Build command: leave blank
- Output directory: leave blank (repository root)
- Install command: leave blank

After the first deployment, every commit to `main` will trigger a new deployment.

## Admin
The admin account must have the `admin` value in Supabase `app_metadata.role`. Sign in through the Admin portal using the Supabase Auth account. Never put a Supabase service-role key in this repository.

## Notes
Orders and stock are managed through Supabase. Customer payments are manual: administrators must verify funds before confirming payment.
