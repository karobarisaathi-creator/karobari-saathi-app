# PIN recovery email setup

PIN recovery sends a short-lived verification code through Resend. Before
deploying the recovery functions:

1. Verify the sender domain/address in Resend.
2. Store the API key as a Firebase Functions secret:
   `firebase functions:secrets:set RESEND_API_KEY`
3. Set `RESEND_FROM_EMAIL` in `functions/.env.account-fec31` to the verified
   sender address. This local environment file is git-ignored.
4. Deploy the functions and Firestore rules:
   `firebase deploy --only functions:requestPinRecoveryCode,functions:verifyPinRecoveryCode,firestore:rules`

The app only accepts a recovery code for 10 minutes, limits verification to five
attempts, and restricts code requests to one per minute. If the account has no
profile email, the address entered during recovery is saved as the recovery
email only after its code is verified.

# Google Play subscriptions

The app expects one Google Play subscription product, `karobari_pro`, with
auto-renewing base plans named `monthly` and `yearly`. Create both plans in
Play Console and use the exact package name `com.zalooq.account_app`.

Before deploying subscription functions:

1. Enable the Google Play Android Developer API and grant the Firebase
   Functions runtime service account access to the app in Play Console.
2. Create a Pub/Sub topic named `play-subscription-notifications`, then
   configure Google Play Real-time developer notifications to publish to it.
   Grant the Play notifications service account permission to publish.
3. Configure the `play-subscription-notifications` topic in Firebase and deploy:
   `firebase deploy --only functions:verifyGooglePlaySubscription,functions:syncGooglePlaySubscriptionNotifications,firestore:rules`
4. Upload the app to a Play testing track, add license testers, and test
   purchases, restore, renewal, cancellation, and expiration before production.

The callable verifies purchase tokens through the Android Publisher API and
stores the entitlement using Admin SDK. Firestore rules prevent clients from
writing subscription entitlement fields. The app package and base plan IDs
must match the Play Console configuration exactly.
