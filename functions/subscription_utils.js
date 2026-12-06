const productId = "karobari_pro";
const basePlanIds = new Set(["monthly", "yearly"]);
const activeSubscriptionStates = new Set([
  "SUBSCRIPTION_STATE_ACTIVE",
  "SUBSCRIPTION_STATE_CANCELED",
  "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
]);

function resolvePlaySubscription(subscription, now = new Date()) {
  const lineItems = Array.isArray(subscription?.lineItems)
    ? subscription.lineItems
    : [];
  const supportedItems = lineItems
    .filter((item) =>
      item.productId === productId &&
      basePlanIds.has(item.offerDetails?.basePlanId),
    )
    .map((item) => ({
      basePlanId: item.offerDetails.basePlanId,
      expiryTime: item.expiryTime ? new Date(item.expiryTime) : null,
    }))
    .filter((item) =>
      item.expiryTime && Number.isFinite(item.expiryTime.getTime()),
    )
    .sort((a, b) => b.expiryTime.getTime() - a.expiryTime.getTime());

  const currentItem = supportedItems[0] || null;
  const state = subscription?.subscriptionState || "SUBSCRIPTION_STATE_UNSPECIFIED";
  const isPremium = Boolean(
    currentItem &&
    currentItem.expiryTime > now &&
    activeSubscriptionStates.has(state),
  );

  return {
    isPremium,
    productId: currentItem ? productId : null,
    basePlanId: currentItem?.basePlanId || null,
    expiryTime: currentItem?.expiryTime || null,
    state,
  };
}

module.exports = {
  basePlanIds,
  productId,
  resolvePlaySubscription,
};
