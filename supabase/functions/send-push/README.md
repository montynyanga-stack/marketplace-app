# send-push (Savanna push sender)

Sends queued notifications to Android phones through Firebase Cloud Messaging (HTTP v1).
Never put the Firebase key in the app. It only lives in Supabase secrets.

1. Firebase console > Project settings > Service accounts > Generate new private key (a JSON file).
2. Set secrets (terminal with the Supabase CLI):
   `supabase secrets set FIREBASE_SERVICE_ACCOUNT="$(cat firebase-key.json)" PUSH_FUNCTION_SECRET="a-long-random-string"`
3. Deploy: `supabase functions deploy send-push --no-verify-jwt`
   (`--no-verify-jwt` because the function checks its own secret header instead.)
4. Run the schedule snippet at the bottom of `supabase/push_foundation.sql`.
5. Delete `firebase-key.json` from your computer or keep it somewhere private. Never commit it.

How it works: a database trigger queues every new notification in `push_outbox`. Each minute the
function takes due rows, checks the user's preferences, finds their active devices, sends the push,
deactivates tokens Firebase says are dead, and retries temporary failures (up to 5 times, backing off).
The in-app notification is kept whether or not the push succeeds.
