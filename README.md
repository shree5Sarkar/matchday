# Matchday

Football and futsal competitions for players, clubs and organisers: profiles with photos, clubs with logos, tournaments and leagues, team registration and free agents, automatic tie sheets, groups, brackets and schedules, results, tables, player stats, and QR codes to share anything.

It's a static website (plain HTML and JavaScript, no build step) that runs on **GitHub Pages**, with **Supabase** for Google sign-in, the database, live updates and photo storage. Both are free for a club-sized app.

Live site once set up: **https://shree5sarkar.github.io/matchday/**

## Set it up (about 20 minutes)

### 1. Create the Supabase project
1. Sign up at [supabase.com](https://supabase.com) and create a new project (free plan). Choose the Sydney region.
2. Open **SQL Editor → New query**, paste everything from [`supabase/schema.sql`](supabase/schema.sql) and press **Run**. It creates the tables, the security rules, live updates and the `media` bucket for photos.

### 2. Turn on Google sign-in
1. In the [Google Cloud console](https://console.cloud.google.com/), create a project, then go to **APIs & Services → OAuth consent screen**. Choose *External*, fill in the app name (Matchday) and your email, and publish it.
2. Go to **Credentials → Create credentials → OAuth client ID → Web application**.
3. Under **Authorised redirect URIs** add your Supabase callback:
   `https://YOUR-PROJECT.supabase.co/auth/v1/callback`
   (In Supabase, **Authentication → Sign In / Providers → Google** shows this exact address.)
4. Copy the **Client ID** and **Client secret** into Supabase under **Authentication → Sign In / Providers → Google**, and switch Google on.
5. In Supabase **Authentication → URL Configuration**, set **Site URL** to `https://shree5sarkar.github.io/matchday/` and add the same address under **Redirect URLs**.

### 3. Connect the website to Supabase
Edit [`config.js`](config.js) and paste your project's **URL** and **anon public key** from Supabase **Project Settings → API**. The anon key is meant to be public: the database rules decide what each person can change.

### 4. Publish the website
In this GitHub repository open **Settings → Pages**, set **Source** to *Deploy from a branch*, choose **main** and **/ (root)**, and save. After a minute the site is live at the address above.

## Try it locally
```
npx serve .
```
Then add `http://localhost:3000` to Supabase **Redirect URLs** so Google sign-in returns to your computer.

## Who can do what
The rules live in the database (`supabase/schema.sql`), not just the website:
- Anyone, even without an account, can view competitions, clubs, players, fixtures, tables and stats. That's what makes the QR codes work for spectators.
- Signed-in people can edit their own profile, create clubs and competitions, register teams and join free-agent lists.
- Only an organiser can approve teams, mark fees paid, generate fixtures and enter results for their competition.
- Only club admins can edit their club. Anyone can join or leave a club.
- Email addresses and mobile numbers are private: only their owner can read them.
- Photos and logos go in the `media` bucket: JPEG, PNG or WebP, up to 5 MB, each person only into their own folder.

## Files
- `index.html`: the whole app (layout, styles and code)
- `config.js`: your Supabase settings
- `supabase/schema.sql`: database tables and security rules
- `vendor/`: Supabase client 2.120.1 and qrcode-generator 1.4.4, kept here so the site doesn't depend on other websites

## Coming next
- Sign in with mobile number (SMS code) and Apple ID
- Entry fee payments with Stripe
- iOS and Android apps
