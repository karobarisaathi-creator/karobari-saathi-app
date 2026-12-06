const test = require("node:test");
const assert = require("node:assert/strict");
const {resolvePlaySubscription} = require("./subscription_utils");

const now = new Date("2026-12-04T00:00:00Z");

function subscription({
  state = "SUBSCRIPTION_STATE_ACTIVE",
  basePlanId = "monthly",
  productId = "karobari_pro",
  expiryTime = "2027-01-04T00:00:00Z",
} = {}) {
  return {
    subscriptionState: state,
    lineItems: [{
      productId,
      expiryTime,
      offerDetails: {basePlanId},
    }],
  };
}

test("active monthly and yearly plans grant premium until expiry", () => {
  for (const basePlanId of ["monthly", "yearly"]) {
    const result = resolvePlaySubscription(
      subscription({basePlanId}),
      now,
    );
    assert.equal(result.isPremium, true);
    assert.equal(result.basePlanId, basePlanId);
  }
});

test("canceled subscription remains premium until paid expiry", () => {
  const result = resolvePlaySubscription(
    subscription({state: "SUBSCRIPTION_STATE_CANCELED"}),
    now,
  );
  assert.equal(result.isPremium, true);
});

test("expired, unsupported, or non-active subscriptions do not grant premium", () => {
  const cases = [
    subscription({expiryTime: "2026-12-03T00:00:00Z"}),
    subscription({productId: "other_product"}),
    subscription({basePlanId: "lifetime"}),
    subscription({state: "SUBSCRIPTION_STATE_ON_HOLD"}),
  ];

  for (const value of cases) {
    assert.equal(resolvePlaySubscription(value, now).isPremium, false);
  }
});
