# RoadGH (`roadgh.com`) — Starter Package & Go-Live Guide

**Turn your car into side income. Free pricing set by owners.**

This starter package is a zero-build static web app designed to run immediately in Demo Mode and switch cleanly to live **Supabase** + **Vercel** + **Cloudflare** hosting for `roadgh.com`.

## Included Files

- `index.html` — Responsive single-page marketplace (`Rent a Car`, `List Your Car`, `Fuel Sharing` waitlist, `My Bookings`), booking modal with safe hubs & interactive pickup pin map, and owner-set 4-tier pricing.
- `config.js` — Public Supabase configuration (`SUPABASE_URL` and `SUPABASE_ANON_KEY`). **Never place a `service_role` key here.**
- `schema.sql` — Ready-to-run SQL script creating `profiles`, `cars` (2015+ & Working AC constraints), `bookings`, and `fuel_share_waitlist` with Row Level Security (RLS) policies.
- `vercel.json` — Clean static deployment settings and security headers for Vercel.

---

## 4-Step Deployment Guide (Beginner-Friendly)

### Step 1: Set up Supabase (Database & Storage)

1. Go to [supabase.com](https://supabase.com), create a free account, and start a new project (choose a nearby region such as **West Europe / London** or **Frankfurt** for low latency to Ghana).
2. In the left sidebar, open **SQL Editor → New Query**.
3. Copy and paste the entire contents of `schema.sql` and click **Run**.
4. Open **Storage → New bucket** and create two buckets:
   - `car-photos` — set **Public bucket = ON** (for car photos displayed on the marketplace).
   - `verification-docs` — set **Public bucket = OFF (Private)** (for owner Ghana Card and DVLA roadworthy documents).
5. Uncomment and run the four storage RLS policies at the bottom of `schema.sql` in **SQL Editor**.

### Step 2: Add Your Public Supabase Keys to `config.js`

1. In Supabase, go to **Project Settings → API**.
2. Copy only these two values:
   - **Project URL** → paste into `SUPABASE_URL` in `config.js`
   - **anon / public key** → paste into `SUPABASE_ANON_KEY` in `config.js`
3. Leave `service_role` untouched — never put it in `config.js`, GitHub, or any frontend file.

> While `SUPABASE_URL` and `SUPABASE_ANON_KEY` are blank, RoadGH automatically runs in **Demo Mode** using pre-loaded sample Ghana cars.

### Step 3: Push to GitHub & Deploy Free on Vercel

1. Create a new repository on [github.com](https://github.com) named `roadgh` (Public or Private).
2. Upload all 5 files (`index.html`, `config.js`, `schema.sql`, `vercel.json`, `README.md`) to the root of the repo.
   - Or via Git CLI:
     ```bash
     git init
     git add .
     git commit -m "Initial RoadGH starter"
     git branch -M main
     git remote add origin https://github.com/<your-username>/roadgh.git
     git push -u origin main
     ```
3. Go to [vercel.com](https://vercel.com), sign in with GitHub, and click **Add New → Project**.
4. Import your `roadgh` repository. Leave **Framework Preset** as **Other** and **Build Command** empty.
5. Click **Deploy**. Your live preview URL (`*.vercel.app`) goes live in under 30 seconds.

### Step 4: Point `roadgh.com` DNS in Cloudflare to Vercel

1. In your Vercel project, go to **Settings → Domains** and add `roadgh.com` and `www.roadgh.com`.
2. Vercel will show the exact DNS records to add (typically an `A` record for `@` pointing to `76.76.21.21` and a `CNAME` record for `www` pointing to `cname.vercel-dns.com`).
3. Log into [dash.cloudflare.com](https://dash.cloudflare.com), select `roadgh.com`, and open **DNS → Records**.
4. Add/update those two records with **Proxy status: DNS only (grey cloud)** initially so Vercel issues your free SSL certificate automatically.
5. Once Vercel shows **Valid Configuration**, your live site is up at `https://roadgh.com`.

---

## Approving Verified Cars (Admin Workflow)

New owner listings are saved with `is_verified = FALSE` by default so unreviewed cars never go public. After inspecting the owner's Ghana Card and DVLA document inside Supabase **Storage → `verification-docs`**, approve them in **SQL Editor**:

```sql
UPDATE public.profiles SET ghana_card_verified = TRUE WHERE id = '<OWNER_USER_UUID>';
UPDATE public.cars SET is_verified = TRUE WHERE plate_number = 'GR-1234-22';
```

## Phase 2 Notes

- **Payments:** Checkout currently records `Direct Cash` or `MTN MoMo` (`payment_status = 'pay_on_handover'`), structured so you can later connect **Paystack** or **Hubtel** escrow webhooks without changing the booking flow.
- **Fuel Sharing:** Waitlist submissions are already stored privately in `public.fuel_share_waitlist` with no public read access.

