# Khazzan

Water tank care for homes in the Eastern Province. This is the foundation: sign-in,
properties, tanks, cleaning requests and problem reports, in Arabic and English. On a phone it can
be added to the home screen. **Use sample data only** until hosting and
the privacy notice are settled (see "Before real customers").

| Folder | What it is |
| --- | --- |
| `supabase/` | Database tables, access rules and local sample data |
| `apps/api/` | FastAPI service, every path under `/api/v1` |
| `apps/web/` | React + TypeScript web app for customers, made for phones, and the team's page at `/team` |
| `apps/mobile/` | Flutter phone app for customers (Android). See its own README |

## Run it on your computer

You need Docker, Node.js 22 or later, and [uv](https://docs.astral.sh/uv/).

```bash
npm install && npm run db:start          # local Supabase with sample zones
cd apps/api && cp .env.example .env      # paste the publishable key printed above
uv sync && uv run --env-file .env uvicorn main:app --reload
cd apps/web && npm install && npm run dev   # in a second terminal
```

Open http://127.0.0.1:5173. Sample sign-ins: `0500000001` with code `111111`, and
`0500000002` with `222222`. No text message is sent. The API is described at
http://127.0.0.1:8000/api/v1/docs.

Tests: `uv run pytest` in `apps/api` (it **empties the local database**), and
`npm test` in `apps/web`.

## How it fits together

- The apps talk only to the API. The API asks Supabase Auth to send and check codes.
- For each request the API acts in the database *as the signed-in person*. PostgreSQL's
  row rules decide what they can see, so a mistake in the API cannot show one customer
  another's tanks.
- Admin access needs the admin role **and** a second sign-in factor. Team accounts are not admins:
  they read requests and change their status, and nothing else.
- Removing a property or tank archives it. Changes are recorded in `audit_log`.
- The tables use standard PostgreSQL and Supabase sign-in functions, and Supabase can be
  self-hosted, so the system can move to a server in Saudi Arabia.

## Put it online

There are two ways. Both keep Khazzan in its own schemas (`khazzan` and
`khazzan_private`) with its own database login (`khazzan_api`).

**Test version.** Two sample numbers with published codes, no text messages, sample data
only. Everyone who opens it shares the same two accounts. It can share a Supabase project
with another app.

1. Run `supabase/migrations/20261229150000_foundation.sql`,
   `20261229150200_test_sign_in.sql`, `20261230130000_service_requests.sql`,
   `20261230150000_team_access.sql`, `20261230160000_report_details.sql`,
   `20261230180000_open_reports.sql`,
   `20261230200000_open_cleanings.sql` and
   `supabase/sample_zones.sql` in the project.
   Skip `20261229150100_phone_sign_in.sql`: it links to the project's shared sign-in.
2. Set a password: `alter role khazzan_api login password '…'` in the SQL editor.
3. Import the repository in Vercel and set `DATABASE_URL` (the transaction pooler address,
   as `khazzan_api.<project ref>`), `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`,
   `TEST_SIGN_IN=true` and `TEST_SIGN_IN_SECRET` (a random text of 32 characters or more).

**Real sign-in.** Use a Supabase project of its own.

1. Run `npx supabase link`, then `npx supabase db push`. Do not push `seed.sql` or the test
   numbers in `config.jsonc`. Set the password as above.
2. In Supabase Auth, turn on phone sign-in, add an SMS provider and set the code to expire
   after 300 seconds. Turn off the Data API, which the apps do not use.
3. Add the service zones with real boundaries. With none, no property can be added.
4. Set the same Vercel values, but leave out both `TEST_SIGN_IN` ones.

`vercel.json` uses Vercel Services, which is in beta.

### Remove it from a shared database

This deletes all Khazzan data and touches nothing else in the project:

```sql
drop schema khazzan, khazzan_private cascade;
revoke authenticated from khazzan_api;
drop role khazzan_api;
```

Then delete the Khazzan project in Vercel.

## Before real customers

- Saudi hosting: neither Supabase's cloud nor this setup stores data in the Kingdom.
- A lawyer-reviewed privacy notice. The current text is `draft-1`.
- An SMS sender approved for Saudi numbers.
- Supabase limits sign-ins by network address, and the API makes them all look like one.
  Raise those limits, or forward the customer's address, before opening sign-up.
- A second sign-in step for the team's page. A password alone is enough only while the data is sample data.
- A paid map service. The property map uses OpenStreetMap's free public tiles, which come with no
  guarantee and may be withdrawn from commercial services. A customer's browser asks that service for
  the map area on screen, so name it in the privacy notice too.

- The privacy notice must also name the contact person's details, the address and the photos in a report.
- Open reports carry a mobile number nobody has checked. Confirm it with a code, or block robots, before
  announcing the page.
- Photos sit in the database, at most 3 per report, 60 per customer and 200 from people not signed in. Move them to file storage before
  real use, and decide how long to keep them.

## The company's website

The front page and `/services`, `/how-we-work`, `/about`, `/contact` and `/privacy` are open to everyone and
work even when the API is down. Customers find their tanks at `/my-tanks`; `/sign-in` is the sign-in
page. The words are in `apps/web/src/site/words.ts`. The phone, WhatsApp, email, address and commercial
registration are in `apps/web/src/site/company.ts`: a line left `null` shows as "Coming soon".

Before launch, remove `noindex` from `apps/web/index.html`, the test banner, and the first question on the
contact page, and replace the draft on `/privacy`.

## Requests

Anyone can report a problem at `/report`, without signing in: tank type, size and mobile number, then
personal details, the problem, and up to 3 photos. The browser makes each photo smaller first, which also
removes the location saved in it. `POST /reports` accepts 10 reports an hour from one network address, and
300 a day in all from people who are not signed in. Signed-in customers find the report in their own list.
Problem reports through `POST /requests` still work, for older versions of the phone app.

Anyone can also ask for a cleaning at `/book`: one or both tanks, a day and part of the day, then personal
details. `POST /cleanings` shares the limits above with reports. Customers with saved tanks can still use
`/requests/new`.

A request is not a booking: no price, company or arrival window is attached. Nobody is told when one
arrives, so the team has to look.

The team works at `/team`: new requests, confirmed ones and closed ones, with the customer's number,
the location and the tanks. A new request can be confirmed (after a call) and moved back. Done and
cancelled are final. `audit_log` records who changed what.

### Give someone access to the team's page

Team accounts have nothing to do with customer sign-in. In the SQL editor, run:

```sql
select khazzan_private.team_invite('sara');
```

Send that person `https://<address>/team/sign-in#invite=<the text it returns>`. The link works once,
for 7 days, and lets them choose a password. Run it again for a forgotten password. To take access away:

```sql
update khazzan_private.team_accounts set active = false where name = 'sara';
```

## Not built yet

Prices, bookings, payments, technician app, reports, the rest of the admin dashboard, reminder messages.
