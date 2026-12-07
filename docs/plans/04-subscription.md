# 4. Premium / subscription (idea — not started)

## First: legal advice
Janala shows videos from ISPs' BDIX FTP servers; the copyrights belong to others. Today's
defence is "free, no ads, we store no videos". **Charging money for access to that content raises
the legal risk a lot.** Talk to a Bangladeshi lawyer before building any paid feature. If paid
features come, charge for **Janala's own features**, never for movies.

## Safer steps, in order
1. **Support / donation** (no obligations): a "Support Janala" card in Settings and on the website
   with the owner's bKash/Nagad number + QR. Can also be an announcement (plan 1, e.g. Eid salami).
2. **Premium features** (only after legal advice), for example:
   - sync of lists / Continue watching across devices (needs login),
   - multiple profiles, kids profile,
   - download to watch later,
   - early access to new features,
   - no announcements popups.
3. **Payments:** bKash / Nagad merchant (or SSLCommerz / aamarPay). The payment provider calls a
   worker webhook; the worker stores `subscriptions(user_id, plan, until)`.
4. **Login:** phone number + OTP (SMS provider) or Google sign-in; one account, up to N devices.
5. **Checks on the server, never only in the app**: premium endpoints verify the subscription in
   the worker, so a copied or modified app can't unlock them.

## Data and privacy
Store the minimum (account id, phone or email, plan, expiry). Update the website's privacy
statement before collecting anything; keep "no IPs, no viewing history on the server" true.
