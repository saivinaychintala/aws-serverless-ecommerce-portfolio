import test from "node:test";
import assert from "node:assert/strict";
import {
  createOrderRecords,
  nextFulfillmentStatus,
  priceCart,
  validateCartItems,
} from "../src/domain.js";

test("cart items require distinct product IDs and bounded integer quantities", () => {
  assert.deepEqual(validateCartItems([{ productId: "mug-01", quantity: 2 }]), [
    { productId: "mug-01", quantity: 2 },
  ]);
  assert.throws(() => validateCartItems([{ productId: "mug-01", quantity: 0 }]), /Quantity/);
  assert.throws(() => validateCartItems([
    { productId: "mug-01", quantity: 1 },
    { productId: "mug-01", quantity: 2 },
  ]), /unique/);
});

test("prices are calculated from catalog records in integer cents", () => {
  const items = priceCart(
    [{ productId: "mug-01", quantity: 2 }],
    new Map([["mug-01", { name: "Cloud Brew Mug", priceCents: 1299 }]]),
  );
  assert.equal(items[0].lineTotalCents, 2598);
  assert.throws(() => priceCart([{ productId: "missing", quantity: 1 }], new Map()), /unavailable/);
});

test("order, idempotency, and outbox records share stable identifiers", () => {
  const records = createOrderRecords({
    orderId: "order-123",
    userId: "user-456",
    idempotencyKey: "request-abc123",
    items: [{ productId: "mug-01", quantity: 2, unitPriceCents: 1299, lineTotalCents: 2598 }],
    now: "2026-11-29T00:00:00.000Z",
  });
  assert.equal(records.order.totalCents, 2598);
  assert.equal(records.idempotency.targetOrderId, records.order.orderId);
  assert.equal(records.outbox.detail.orderId, records.order.orderId);
  assert.equal(records.outbox.eventType, "OrderPlaced");
});

test("fulfillment is repeatable for duplicate delivery and rejects invalid states", () => {
  assert.equal(nextFulfillmentStatus("PENDING_FULFILLMENT"), "FULFILLED");
  assert.equal(nextFulfillmentStatus("FULFILLED"), "FULFILLED");
  assert.throws(() => nextFulfillmentStatus("CANCELLED"), /cannot be fulfilled/);
});
