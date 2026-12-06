const {
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onMessagePublished} = require("firebase-functions/v2/pubsub");
const {defineSecret, defineString} = require("firebase-functions/params");
const admin = require("firebase-admin");
const crypto = require("node:crypto");
const {google} = require("googleapis");
const {
  productId: playSubscriptionProductId,
  resolvePlaySubscription,
} = require("./subscription_utils");

admin.initializeApp();

const workerWageAccrualPrefix = "WORKER_PAYROLL:ACCRUAL:";
const workerWagePaymentPrefix = "WORKER_PAYROLL:PAYMENT:";
const deletionGracePeriodMs = 30 * 24 * 60 * 60 * 1000;
const resendApiKey = defineSecret("RESEND_API_KEY");
const resendFromEmail = defineString("RESEND_FROM_EMAIL", {default: ""});
const playPackageName = defineString(
  "PLAY_PACKAGE_NAME",
  {default: "com.zalooq.account_app"},
);
const androidPublisher = google.androidpublisher({
  version: "v3",
  auth: new google.auth.GoogleAuth({
    scopes: ["https://www.googleapis.com/auth/androidpublisher"],
  }),
});

function requireAuthenticatedUid(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in to continue.");
  }
  return request.auth.uid;
}

function subscriptionTokenHash(token) {
  return crypto.createHash("sha256").update(token).digest("hex");
}

async function fetchPlaySubscription(token) {
  const {data} = await androidPublisher.purchases.subscriptionsv2.get({
    packageName: playPackageName.value(),
    token,
  });
  return data;
}

async function writePlaySubscription(uid, token, subscription) {
  const entitlement = resolvePlaySubscription(subscription);
  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const tokenRef = db.collection("play_subscription_tokens")
    .doc(subscriptionTokenHash(token));

  await db.runTransaction(async (transaction) => {
    const [userSnapshot, tokenSnapshot] = await Promise.all([
      transaction.get(userRef),
      transaction.get(tokenRef),
    ]);
    if (!userSnapshot.exists || userSnapshot.data().isDeactivated === true) {
      throw new HttpsError(
        "failed-precondition",
        "An active account is required for a subscription.",
      );
    }
    if (tokenSnapshot.exists && tokenSnapshot.data().uid !== uid) {
      throw new HttpsError(
        "permission-denied",
        "This purchase is already associated with another account.",
      );
    }

    transaction.set(tokenRef, {
      uid,
      productId: entitlement.productId,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    transaction.set(userRef, {
      isPremium: entitlement.isPremium,
      subscription: {
        platform: "google_play",
        productId: entitlement.productId,
        basePlanId: entitlement.basePlanId,
        state: entitlement.state,
        expiresAt: entitlement.expiryTime
          ? admin.firestore.Timestamp.fromDate(entitlement.expiryTime)
          : null,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
    }, {merge: true});
  });

  return entitlement;
}

exports.verifyGooglePlaySubscription = onCall(async (request) => {
  const uid = requireAuthenticatedUid(request);
  const token = typeof request.data?.purchaseToken === "string"
    ? request.data.purchaseToken.trim()
    : "";
  const requestedProductId = request.data?.productId;
  if (
    token.length < 20 ||
    token.length > 4096 ||
    requestedProductId !== playSubscriptionProductId
  ) {
    throw new HttpsError(
      "invalid-argument",
      "A valid Google Play subscription purchase is required.",
    );
  }

  const userSnapshot = await admin.firestore()
    .collection("users")
    .doc(uid)
    .get();
  if (!userSnapshot.exists || userSnapshot.data().isDeactivated === true) {
    throw new HttpsError(
      "failed-precondition",
      "An active account is required for a subscription.",
    );
  }

  let playSubscription;
  try {
    playSubscription = await fetchPlaySubscription(token);
  } catch (error) {
    console.error("Google Play subscription verification failed.", error);
    throw new HttpsError(
      "failed-precondition",
      "Google Play could not verify this subscription.",
    );
  }
  const expectedAccountId = crypto
    .createHash("sha256")
    .update(uid)
    .digest("hex");
  if (
    playSubscription.externalAccountIdentifiers
      ?.obfuscatedExternalAccountId !== expectedAccountId
  ) {
    throw new HttpsError(
      "permission-denied",
      "This purchase is not linked to the signed-in account.",
    );
  }

  const entitlement = resolvePlaySubscription(playSubscription);
  if (!entitlement.productId) {
    throw new HttpsError(
      "permission-denied",
      "The Google Play purchase is not a supported subscription.",
    );
  }

  const savedEntitlement = await writePlaySubscription(
    uid,
    token,
    playSubscription,
  );
  return {
    isPremium: savedEntitlement.isPremium,
    productId: savedEntitlement.productId,
    basePlanId: savedEntitlement.basePlanId,
    expiresAt: savedEntitlement.expiryTime?.toISOString() || null,
    state: savedEntitlement.state,
  };
});

exports.syncGooglePlaySubscriptionNotifications = onMessagePublished(
  {topic: "play-subscription-notifications", retry: true},
  async (event) => {
    const encodedData = event.data.message.data;
    if (!encodedData) return;

    let notification;
    try {
      notification = JSON.parse(
        Buffer.from(encodedData, "base64").toString("utf8"),
      );
    } catch (error) {
      console.error("Invalid Google Play notification payload.", error);
      return;
    }

    const subscriptionNotification =
      notification.developerNotification?.subscriptionNotification;
    const token = subscriptionNotification?.purchaseToken;
    if (
      notification.packageName !== playPackageName.value() ||
      typeof token !== "string" ||
      token.length === 0
    ) {
      return;
    }

    const db = admin.firestore();
    const tokenRef = db.collection("play_subscription_tokens")
      .doc(subscriptionTokenHash(token));
    const tokenSnapshot = await tokenRef.get();
    if (!tokenSnapshot.exists) return;

    const uid = tokenSnapshot.data().uid;
    const userSnapshot = await db.collection("users").doc(uid).get();
    if (!userSnapshot.exists || userSnapshot.data().isDeactivated === true) {
      return;
    }

    const playSubscription = await fetchPlaySubscription(token);
    const entitlement = resolvePlaySubscription(playSubscription);
    if (!entitlement.productId) {
      console.error("Google Play notification did not match a supported plan.");
      return;
    }
    await writePlaySubscription(uid, token, playSubscription);
  },
);

function normalizeEmail(value) {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}

function isValidEmail(value) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
}

function maskEmail(email) {
  const [localPart, domain] = email.split("@");
  return `${localPart[0]}***@${domain}`;
}

exports.requestPinRecoveryCode = onCall(
  {secrets: [resendApiKey]},
  async (request) => {
    const uid = requireAuthenticatedUid(request);
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);
    const challengeRef = db.collection("pin_recovery_challenges").doc(uid);
    const userSnapshot = await userRef.get();
    if (!userSnapshot.exists) {
      throw new HttpsError(
        "failed-precondition",
        "Account data was not found.",
      );
    }

    const userData = userSnapshot.data();
    const requestedEmail = normalizeEmail(request.data?.email);
    const email = normalizeEmail(
      userData.pinRecoveryEmail || userData.email || requestedEmail,
    );
    if (!isValidEmail(email)) {
      throw new HttpsError(
        "invalid-argument",
        "Add a valid email address before recovering your PIN.",
      );
    }
    const apiKey = resendApiKey.value();
    const fromEmail = resendFromEmail.value().trim();
    if (!apiKey || !fromEmail) {
      throw new HttpsError(
        "failed-precondition",
        "PIN recovery email is not configured.",
      );
    }

    const code = crypto.randomInt(100000, 1000000).toString();
    const salt = crypto.randomBytes(16).toString("hex");
    const codeHash = crypto
      .createHash("sha256")
      .update(`${uid}:${salt}:${code}`)
      .digest("hex");
    const now = admin.firestore.Timestamp.now();
    const requestId = crypto.randomUUID();

    await db.runTransaction(async (transaction) => {
      const [challengeSnapshot, currentUserSnapshot] = await Promise.all([
        transaction.get(challengeRef),
        transaction.get(userRef),
      ]);
      if (!currentUserSnapshot.exists) {
        throw new HttpsError(
          "failed-precondition",
          "Account data was not found.",
        );
      }

      const currentUserData = currentUserSnapshot.data();
      const currentEmail = normalizeEmail(
        currentUserData.pinRecoveryEmail ||
          currentUserData.email ||
          requestedEmail,
      );
      if (currentEmail !== email) {
        throw new HttpsError(
          "failed-precondition",
          "The profile email changed. Request a new recovery code.",
        );
      }

      const lastSentAt = challengeSnapshot.data()?.lastSentAt;
      if (
        lastSentAt &&
        now.toMillis() - lastSentAt.toMillis() < 60 * 1000
      ) {
        throw new HttpsError(
          "resource-exhausted",
          "Wait before requesting another recovery code.",
        );
      }

      transaction.set(challengeRef, {
        uid,
        email,
        codeHash,
        salt,
        requestId,
        attempts: 0,
        createdAt: now,
        lastSentAt: now,
        expiresAt: admin.firestore.Timestamp.fromMillis(
          now.toMillis() + 10 * 60 * 1000,
        ),
      });
    });

    let response;
    try {
      response = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${apiKey}`,
          "Content-Type": "application/json",
        },
        signal: AbortSignal.timeout(10_000),
        body: JSON.stringify({
          from: fromEmail,
          to: [email],
          subject: "Your Karobari Sathi PIN recovery code",
          text: `Your PIN recovery code is ${code}. It expires in 10 minutes. If you did not request this, ignore this email.`,
          html: `<p>Your PIN recovery code is <strong>${code}</strong>.</p><p>It expires in 10 minutes. If you did not request this, ignore this email.</p>`,
        }),
      });
    } catch (error) {
      console.error("PIN recovery email request failed.", error);
      response = null;
    }

    if (!response || !response.ok) {
      const challengeSnapshot = await challengeRef.get();
      if (challengeSnapshot.data()?.requestId === requestId) {
        await challengeRef.delete();
      }
      if (response) {
        console.error(
          `PIN recovery email provider returned HTTP ${response.status}.`,
        );
      }
      throw new HttpsError(
        "unavailable",
        "Could not send the PIN recovery email. Try again later.",
      );
    }

    return {maskedEmail: maskEmail(email)};
  },
);

exports.verifyPinRecoveryCode = onCall(async (request) => {
  const uid = requireAuthenticatedUid(request);
  const code = typeof request.data?.code === "string"
    ? request.data.code.trim()
    : "";
  if (!/^\d{6}$/.test(code)) {
    throw new HttpsError("invalid-argument", "Enter the 6-digit code.");
  }

  const db = admin.firestore();
  const challengeRef = db.collection("pin_recovery_challenges").doc(uid);
  const userRef = db.collection("users").doc(uid);
  const now = admin.firestore.Timestamp.now();
  const verified = await db.runTransaction(async (transaction) => {
    const [challengeSnapshot, userSnapshot] = await Promise.all([
      transaction.get(challengeRef),
      transaction.get(userRef),
    ]);
    if (!challengeSnapshot.exists || !userSnapshot.exists) {
      throw new HttpsError(
        "failed-precondition",
        "Request a new PIN recovery code.",
      );
    }

    const challenge = challengeSnapshot.data();
    if (challenge.expiresAt.toMillis() <= now.toMillis()) {
      transaction.delete(challengeRef);
      return false;
    }
    if (challenge.attempts >= 5) {
      throw new HttpsError(
        "resource-exhausted",
        "Too many incorrect codes. Request a new code later.",
      );
    }

    const codeHash = crypto
      .createHash("sha256")
      .update(`${uid}:${challenge.salt}:${code}`)
      .digest("hex");
    const expected = Buffer.from(challenge.codeHash, "hex");
    const actual = Buffer.from(codeHash, "hex");
    const matches =
      expected.length === actual.length &&
      crypto.timingSafeEqual(expected, actual);
    if (!matches) {
      transaction.update(challengeRef, {
        attempts: admin.firestore.FieldValue.increment(1),
      });
      return false;
    }

    transaction.update(userRef, {
      pinRecoveryEmail: challenge.email,
      pinRecoveryEmailVerifiedAt: now,
    });
    transaction.delete(challengeRef);
    return true;
  });

  if (!verified) {
    throw new HttpsError(
      "permission-denied",
      "The recovery code is incorrect or expired.",
    );
  }
  return {verified: true};
});

function accountDeletionDate(value) {
  if (value && typeof value.toDate === "function") return value.toDate();
  if (value instanceof Date) return value;
  return null;
}

function getPublicProfileData(uid, userData, authUser) {
  const profile = {
    uid,
    phoneNumber: authUser.phoneNumber || userData.phoneNumber || null,
    displayName:
      userData.displayName || userData.name || authUser.displayName || null,
    photoURL:
      userData.photoURL ||
      userData.photoUrl ||
      userData.profileImage ||
      authUser.photoURL ||
      null,
    profession: userData.profession || null,
    businessAddress:
      userData.businessAddress ||
      userData.address ||
      userData.shopAddress ||
      userData.storeAddress ||
      userData.location ||
      null,
    shopName: userData.shopName || userData.storeName || null,
  };
  return Object.fromEntries(
    Object.entries(profile).filter(([, value]) => value != null),
  );
}

exports.requestAccountDeletion = onCall(async (request) => {
  const uid = requireAuthenticatedUid(request);
  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const deletionRef = db.collection("account_deletion_requests").doc(uid);
  const profileRef = db.collection("public_profiles").doc(uid);
  const authUser = await admin.auth().getUser(uid);
  const now = admin.firestore.Timestamp.now();

  const deleteAfter = await db.runTransaction(async (transaction) => {
    const [userSnapshot, deletionSnapshot] = await Promise.all([
      transaction.get(userRef),
      transaction.get(deletionRef),
    ]);
    if (!userSnapshot.exists) {
      throw new HttpsError("failed-precondition", "Account data was not found.");
    }

    const userData = userSnapshot.data();
    const existingDeadline = accountDeletionDate(userData.restoreDeadline);
    let deadline;
    if (userData.isDeactivated === true) {
      if (deletionSnapshot.exists) {
        deadline = accountDeletionDate(deletionSnapshot.data().deleteAfter);
      } else {
        deadline = existingDeadline;
      }
      if (!deadline || deadline.getTime() <= now.toMillis()) {
        throw new HttpsError(
          "failed-precondition",
          "The account recovery period has ended.",
        );
      }
    } else {
      deadline = new Date(now.toMillis() + deletionGracePeriodMs);
    }

    const deadlineTimestamp =
      admin.firestore.Timestamp.fromDate(deadline);
    if (userData.isDeactivated !== true || !deletionSnapshot.exists) {
      transaction.set(deletionRef, {
        uid,
        phoneNumber: authUser.phoneNumber || userData.phoneNumber || null,
        email: authUser.email || userData.email || null,
        requestedAt: now,
        deleteAfter: deadlineTimestamp,
        status: "pending",
      });
    }
    if (userData.isDeactivated !== true) {
      transaction.update(userRef, {
        isDeactivated: true,
        deactivatedAt: now,
        restoreDeadline: deadlineTimestamp,
      });
    }
    transaction.delete(profileRef);
    return deadline.getTime();
  });

  return {deleteAfter};
});

exports.restoreAccountDeletion = onCall(async (request) => {
  const uid = requireAuthenticatedUid(request);
  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const deletionRef = db.collection("account_deletion_requests").doc(uid);
  const profileRef = db.collection("public_profiles").doc(uid);
  const authUser = await admin.auth().getUser(uid);
  const now = admin.firestore.Timestamp.now();

  await db.runTransaction(async (transaction) => {
    const [userSnapshot, deletionSnapshot] = await Promise.all([
      transaction.get(userRef),
      transaction.get(deletionRef),
    ]);
    if (!userSnapshot.exists || userSnapshot.data().isDeactivated !== true) {
      throw new HttpsError(
        "failed-precondition",
        "There is no pending account deletion to restore.",
      );
    }

    const userData = userSnapshot.data();
    const deadline = deletionSnapshot.exists
      ? accountDeletionDate(deletionSnapshot.data().deleteAfter)
      : accountDeletionDate(userData.restoreDeadline);
    if (
      !deadline ||
      deadline.getTime() <= now.toMillis() ||
      deletionSnapshot.data()?.status === "purging"
    ) {
      throw new HttpsError(
        "failed-precondition",
        "The account recovery period has ended.",
      );
    }

    transaction.update(userRef, {
      isDeactivated: false,
      deactivatedAt: admin.firestore.FieldValue.delete(),
      restoreDeadline: admin.firestore.FieldValue.delete(),
    });
    if (deletionSnapshot.exists) transaction.delete(deletionRef);
    transaction.set(
      profileRef,
      getPublicProfileData(uid, userData, authUser),
    );
  });

  return {restored: true};
});

async function deleteQueryResults(query, pageSize = 200) {
  while (true) {
    const snapshot = await query.limit(pageSize).get();
    if (snapshot.empty) return;
    for (let index = 0; index < snapshot.docs.length; index += 400) {
      const batch = admin.firestore().batch();
      snapshot.docs.slice(index, index + 400).forEach((document) => {
        batch.delete(document.ref);
      });
      await batch.commit();
    }
  }
}

async function deleteUserData(uid, deletionRequest) {
  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const identity = {
    phoneNumber: deletionRequest.phoneNumber || null,
    email: deletionRequest.email || null,
  };
  try {
    const authUser = await admin.auth().getUser(uid);
    identity.phoneNumber = identity.phoneNumber || authUser.phoneNumber || null;
    identity.email = identity.email || authUser.email || null;
  } catch (error) {
    if (error.code !== "auth/user-not-found") throw error;
  }

  const ownMappings = await userRef.collection("workerWageMirrors").get();
  for (let index = 0; index < ownMappings.docs.length; index += 150) {
    const batch = db.batch();
    ownMappings.docs.slice(index, index + 150).forEach((mappingDocument) => {
      const mapping = mappingDocument.data();
      if (mapping.recipientUid && mapping.mirrorTransactionId) {
        const recipientRef = db.collection("users").doc(mapping.recipientUid);
        batch.delete(
          recipientRef
            .collection("transactions")
            .doc(mapping.mirrorTransactionId),
        );
        if (mapping.notificationId) {
          batch.delete(
            recipientRef
              .collection("notifications")
              .doc(mapping.notificationId),
          );
        }
      }
      batch.delete(mappingDocument.ref);
    });
    await batch.commit();
  }

  await deleteQueryResults(
    db.collection("play_subscription_tokens").where("uid", "==", uid),
  );

  await deleteQueryResults(
    db.collectionGroup("workerWageMirrors")
      .where("recipientUid", "==", uid),
  );
  await deleteQueryResults(
    db.collectionGroup("notifications")
      .where("data.senderUid", "==", uid),
  );
  await deleteQueryResults(
    db.collectionGroup("reports")
      .where("reporterId", "==", uid),
  );

  await deleteQueryResults(
    db.collectionGroup("reviews").where("userId", "==", uid),
  );

  const listingsQuery = db.collection("marketplace_listings")
    .where("ownerId", "==", uid);
  while (true) {
    const listings = await listingsQuery.limit(10).get();
    if (listings.empty) break;
    await Promise.all(
      listings.docs.map((listing) =>
        db.recursiveDelete(listing.ref),
      ),
    );
  }

  const publicShopRef = db.collection("public_shops").doc(uid);
  await db.recursiveDelete(publicShopRef);

  const userDataIds = new Set([uid]);
  if (identity.phoneNumber) {
    phoneLookupCandidates(identity.phoneNumber).forEach((candidate) => {
      userDataIds.add(candidate);
    });
  }
  if (identity.email) userDataIds.add(identity.email.toLowerCase());
  for (const identifier of userDataIds) {
    const legacyDataRef = db.collection("userData").doc(identifier);
    const legacyDataSnapshot = await legacyDataRef.get();
    if (legacyDataSnapshot.exists) await db.recursiveDelete(legacyDataRef);
  }

  const backupRef = db.collection("backups").doc(uid);
  await db.recursiveDelete(backupRef);

  const bucket = admin.storage().bucket();
  await bucket.deleteFiles({prefix: `users/${uid}/`});
  await bucket.deleteFiles({prefix: `marketplace/${uid}/`});

  try {
    await admin.auth().deleteUser(uid);
  } catch (error) {
    if (error.code !== "auth/user-not-found") throw error;
  }

  await db.recursiveDelete(userRef);
}

async function enqueueLegacyDeletionRequests() {
  const db = admin.firestore();
  const now = admin.firestore.Timestamp.now();
  const activeDeactivations = await db.collection("users")
    .where("isDeactivated", "==", true)
    .where("restoreDeadline", "<=", now)
    .limit(200)
    .get();
  for (const userDocument of activeDeactivations.docs) {
    const deletionRef = db.collection("account_deletion_requests")
      .doc(userDocument.id);
    const deletionSnapshot = await deletionRef.get();
    if (deletionSnapshot.exists) continue;

    const userData = userDocument.data();
    const deadline = accountDeletionDate(userData.restoreDeadline);
    if (!deadline) {
      console.error(
        `Cannot schedule legacy deactivated account ${userDocument.id}: missing recovery deadline`,
      );
      continue;
    }
    let authUser = null;
    try {
      authUser = await admin.auth().getUser(userDocument.id);
    } catch (error) {
      if (error.code !== "auth/user-not-found") throw error;
    }
    await db.runTransaction(async (transaction) => {
      const [currentUserSnapshot, currentDeletionSnapshot] = await Promise.all([
        transaction.get(userDocument.ref),
        transaction.get(deletionRef),
      ]);
      if (
        !currentUserSnapshot.exists ||
        currentUserSnapshot.data().isDeactivated !== true ||
        currentDeletionSnapshot.exists
      ) {
        return;
      }

      transaction.create(deletionRef, {
        uid: userDocument.id,
        phoneNumber:
          authUser?.phoneNumber || userData.phoneNumber || null,
        email: authUser?.email || userData.email || null,
        requestedAt: accountDeletionDate(userData.deactivatedAt) || new Date(),
        deleteAfter: admin.firestore.Timestamp.fromDate(deadline),
        status: "pending",
      });
    });
  }
}

exports.purgeExpiredAccountDeletions = onSchedule(
  {
    schedule: "every 6 hours",
    timeZone: "UTC",
    timeoutSeconds: 540,
    memory: "512MiB",
  },
  async () => {
    const db = admin.firestore();
    await enqueueLegacyDeletionRequests();
    const expiredRequests = await db.collection("account_deletion_requests")
      .where("deleteAfter", "<=", admin.firestore.Timestamp.now())
      .limit(20)
      .get();

    for (const deletionDocument of expiredRequests.docs) {
      const deletionRef = deletionDocument.ref;
      const shouldPurge = await db.runTransaction(async (transaction) => {
        const latest = await transaction.get(deletionRef);
        if (!latest.exists) return false;
        const data = latest.data();
        const deadline = accountDeletionDate(data.deleteAfter);
        const now = admin.firestore.Timestamp.now();
        const leaseUntil = accountDeletionDate(data.purgingUntil);
        if (
          !deadline ||
          deadline.getTime() > now.toMillis() ||
          leaseUntil?.getTime() > now.toMillis()
        ) {
          return false;
        }
        transaction.set(
          deletionRef,
          {
            status: "purging",
            lastAttemptAt: now,
            purgingUntil: admin.firestore.Timestamp.fromMillis(
              now.toMillis() + 12 * 60 * 1000,
            ),
          },
          {merge: true},
        );
        return true;
      });
      if (!shouldPurge) continue;

      try {
        await deleteUserData(deletionDocument.id, deletionDocument.data());
        await deletionRef.delete();
      } catch (error) {
        console.error(
          `Failed to purge account ${deletionDocument.id}:`,
          error,
        );
        await deletionRef.set(
          {
            status: "pending",
            lastAttemptAt: admin.firestore.Timestamp.now(),
            purgingUntil: admin.firestore.FieldValue.delete(),
          },
          {merge: true},
        );
      }
    }
  },
);

function phoneLookupCandidates(phone) {
  const trimmed = typeof phone === "string" ? phone.trim() : "";
  const digits = trimmed.replace(/\D/g, "");
  if (!digits) return [];

  const candidates = new Set([trimmed, digits]);
  if (trimmed.startsWith("+")) candidates.add(`00${digits}`);
  if (digits.startsWith("00") && digits.length > 4) {
    candidates.add(`+${digits.slice(2)}`);
  }
  if (digits.startsWith("92") && digits.length >= 12) {
    candidates.add(`+${digits}`);
    candidates.add(`0${digits.slice(2)}`);
    candidates.add(digits.slice(2));
  } else if (digits.startsWith("0") && digits.length === 11) {
    candidates.add(`+92${digits.slice(1)}`);
    candidates.add(`92${digits.slice(1)}`);
    candidates.add(digits.slice(1));
  } else if (digits.startsWith("3") && digits.length === 10) {
    candidates.add(`+92${digits}`);
    candidates.add(`92${digits}`);
    candidates.add(`0${digits}`);
  }
  return [...candidates].filter(Boolean).slice(0, 30);
}

async function findUserByPhone(db, phone) {
  const candidates = phoneLookupCandidates(phone);
  if (candidates.length === 0) return null;

  const snapshot = await db
    .collection("users")
    .where("phoneNumber", "in", candidates)
    .limit(2)
    .get();
  if (snapshot.size > 1) {
    console.error(`Multiple app users match phone number ${phone}`);
    return null;
  }
  return snapshot.empty ? null : snapshot.docs[0];
}

async function findAccountByPhone(accountsRef, phone) {
  const candidates = phoneLookupCandidates(phone);
  if (candidates.length === 0) return null;

  const snapshot = await accountsRef
    .where("phone", "in", candidates)
    .get();
  if (snapshot.empty) return null;

  return snapshot.docs.sort((first, second) =>
    first.id.localeCompare(second.id),
  )[0];
}

async function removeWorkerWageMirror(db, senderUid, transactionId, mapping) {
  const batch = db.batch();
  if (mapping?.recipientUid && mapping?.mirrorTransactionId) {
    const recipientRef = db.collection("users").doc(mapping.recipientUid);
    batch.delete(
      recipientRef.collection("transactions").doc(mapping.mirrorTransactionId),
    );
    if (mapping.notificationId) {
      batch.delete(
        recipientRef.collection("notifications").doc(mapping.notificationId),
      );
    }
  }
  batch.delete(
    db.collection("users")
      .doc(senderUid)
      .collection("workerWageMirrors")
      .doc(transactionId),
  );
  await batch.commit();
}

exports.syncWorkerAttendanceWage = onDocumentWritten(
  {
    document: "users/{senderUid}/transactions/{transactionId}",
    retry: false,
  },
  async (event) => {
    const db = admin.firestore();
    const {senderUid, transactionId} = event.params;
    const transactionRef = db
      .collection("users")
      .doc(senderUid)
      .collection("transactions")
      .doc(transactionId);
    const mappingRef = db
      .collection("users")
      .doc(senderUid)
      .collection("workerWageMirrors")
      .doc(transactionId);
    const [transactionSnapshot, mappingSnapshot] = await Promise.all([
      transactionRef.get(),
      mappingRef.get(),
    ]);
    const mapping = mappingSnapshot.exists ? mappingSnapshot.data() : null;
    const source = transactionSnapshot.exists
      ? transactionSnapshot.data()
      : null;

    if (source?.receiptFromCounterparty === true) return null;

    const referenceNumber = String(source?.referenceNumber || "");
    const isWorkerWageAccrual =
      source?.id === transactionId &&
      source.type === "income" &&
      source.category === "حاضری کی واجب اجرت" &&
      referenceNumber.startsWith(workerWageAccrualPrefix);
    const isWorkerWagePayment =
      source?.id === transactionId &&
      source.type === "expense" &&
      source.category === "اجرت کی ادائیگی" &&
      referenceNumber.startsWith(workerWagePaymentPrefix);
    const amount = Number(source?.amount);
    if (
      (!isWorkerWageAccrual && !isWorkerWagePayment) ||
      !Number.isFinite(amount) ||
      amount <= 0
    ) {
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }

    const senderRef = db.collection("users").doc(senderUid);
    const workerAccountId = String(source.accountId || "");
    if (!workerAccountId) {
      console.error(
        `Worker account ID missing for wage transaction ${transactionId}`,
      );
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }
    const workerAccountRef = senderRef
      .collection("accounts")
      .doc(workerAccountId);
    const [senderSnapshot, workerAccountSnapshot] = await Promise.all([
      senderRef.get(),
      workerAccountRef.get(),
    ]);
    if (!workerAccountSnapshot.exists) {
      console.error(
        `Worker account missing for wage transaction ${transactionId}`,
      );
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }

    const workerAccount = workerAccountSnapshot.data();
    const workerCategory = String(workerAccount.category || "").toLowerCase();
    if (
      !["worker", "technician", "employee", "مزدور"].includes(workerCategory)
    ) {
      console.log(`Skipping non-worker wage transaction ${transactionId}`);
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }

    const recipientSnapshot = await findUserByPhone(db, workerAccount.phone);
    if (!recipientSnapshot) {
      console.log(
        `No app account found for worker in transaction ${transactionId}`,
      );
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }

    const senderData = senderSnapshot.data() || {};
    const [senderAuthUser, senderProfileSnapshot] = await Promise.all([
      admin.auth().getUser(senderUid),
      db.collection("public_profiles").doc(senderUid).get(),
    ]);
    const senderProfile = senderProfileSnapshot.data() || {};
    const senderPhone = String(
      senderAuthUser.phoneNumber ||
        senderData.phoneNumber ||
        senderProfile.phoneNumber ||
        "",
    );
    if (!senderPhone) {
      console.error(
        `Sender phone missing for wage transaction ${transactionId}`,
      );
      if (mapping) {
        await removeWorkerWageMirror(db, senderUid, transactionId, mapping);
      }
      return null;
    }

    const recipientRef = recipientSnapshot.ref;
    const recipientAccountsRef = recipientRef.collection("accounts");
    let counterpartyAccount = await findAccountByPhone(
      recipientAccountsRef,
      senderPhone,
    );
    const now = admin.firestore.Timestamp.now();
    const senderName = String(
      senderProfile.displayName ||
        senderProfile.shopName ||
        senderAuthUser.displayName ||
        senderPhone,
    );
    const batch = db.batch();

    if (!counterpartyAccount) {
      const accountId = `employer_${senderUid}`;
      const accountRef = recipientAccountsRef.doc(accountId);
      const account = {
        id: accountId,
        name: senderName,
        phone: senderPhone,
        address: "",
        category: "Customer",
        initialBalance: 0,
        balanceType: "none",
        balance: 0,
        settlementNotes: {},
        profileImage: senderData.photoURL || senderAuthUser?.photoURL || null,
        createdAt: now,
        updatedAt: now,
        isActive: true,
      };
      batch.set(accountRef, account, {merge: true});
      counterpartyAccount = {id: accountId, ref: accountRef};
    }

    const mirrorTransactionId = `worker_wage_${senderUid}_${transactionId}`;
    const notificationId = isWorkerWageAccrual
      ? `worker_wage_${senderUid}_${transactionId}`
      : `transaction_${senderUid}_${transactionId}`;
    const hasExistingMapping =
      mapping?.recipientUid && mapping.recipientUid !== recipientRef.id;
    const mirrorTransaction = {
      ...source,
      id: mirrorTransactionId,
      accountId: counterpartyAccount.id,
      amount,
      type: isWorkerWageAccrual ? "expense" : "income",
      receivedAmount: 0,
      pendingAmount: isWorkerWageAccrual ? amount : 0,
      paymentMethod: isWorkerWageAccrual
        ? "credit"
        : String(source.paymentMethod || "cash"),
      isPending: isWorkerWageAccrual,
      receiptFromCounterparty: true,
      updatedAt: now,
    };
    if (hasExistingMapping) {
      const previousRecipientRef = db
        .collection("users")
        .doc(mapping.recipientUid);
      batch.delete(
        previousRecipientRef
          .collection("transactions")
          .doc(mapping.mirrorTransactionId),
      );
      if (mapping.notificationId) {
        batch.delete(
          previousRecipientRef
            .collection("notifications")
            .doc(mapping.notificationId),
        );
      }
    }
    batch.set(
      recipientRef.collection("transactions").doc(mirrorTransactionId),
      mirrorTransaction,
    );
    if (!mapping || hasExistingMapping) {
      const sourceDate = source.date instanceof admin.firestore.Timestamp
        ? source.date.toDate().toISOString()
        : String(source.date || now.toDate().toISOString());
      const notification = {
        id: notificationId,
        title: isWorkerWageAccrual
          ? "حاضری کی اجرت درج ہوئی"
          : "مزدوری کی ادائیگی درج ہوئی",
        message: isWorkerWageAccrual
          ? `${senderName} نے حاضری کی واجب اجرت Rs. ${amount.toFixed(0)} درج کی`
          : `${senderName} نے مزدوری کی ادائیگی Rs. ${amount.toFixed(0)} درج کی`,
        type: "transaction",
        timestamp: now,
        data: {
          amount: String(amount),
          transactionType: String(source.type),
          category: String(source.category),
          paymentMethod: mirrorTransaction.paymentMethod,
          senderName,
          senderPhone,
          senderUid,
          senderPhotoUrl:
            senderData.photoURL || senderAuthUser?.photoURL || null,
          description: String(source.description || "حاضری کی واجب اجرت"),
          items: [],
          receivedAmount: isWorkerWageAccrual ? "0" : String(amount),
          pendingAmount: String(mirrorTransaction.pendingAmount),
          transactionId: mirrorTransactionId,
          transactionDate: sourceDate,
          referenceNumber: source.referenceNumber,
          subtotal: String(amount),
          discountAmount: "0",
          discountPercent: null,
          discountReason: null,
          isAdded: true,
        },
        relatedAccountId: counterpartyAccount.id,
        relatedTransactionId: mirrorTransactionId,
      };
      batch.set(
        recipientRef.collection("notifications").doc(notificationId),
        {
          ...notification,
          isRead: false,
        },
        {merge: true},
      );
    }
    batch.set(mappingRef, {
      recipientUid: recipientRef.id,
      accountId: counterpartyAccount.id,
      mirrorTransactionId,
      notificationId,
      updatedAt: now,
    });
    await batch.commit();
    return null;
  },
);
